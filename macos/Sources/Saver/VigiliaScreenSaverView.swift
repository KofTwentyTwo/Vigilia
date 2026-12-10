import AppKit
import Metal
import MetalKit
import os
import QuartzCore
import ScreenSaver
import VigiliaCore

/// Process-wide shared telemetry client hub so multi-monitor `VigiliaScreenSaverView` instances inside
/// `legacyScreenSaver` reuse one SSE connection instead of opening N duplicate streams.
@MainActor
private final class SharedTelemetryHub {
   /// Polling interval constants for synchronizing updates from the shared telemetry actor.
   private enum Constants {
      static let pollIntervalNanoseconds: UInt64 = 500_000_000
   }

   static let shared = SharedTelemetryHub()

   private let client = TelemetryClient()
   private var activeSubscribers: Int = 0
   private var pollTask: Task<Void, Never>?
   private(set) var latestUpdate = TelemetryUpdate(
      snapshot: nil,
      connectionState: .connecting,
      lastSuccessDate: nil
   )

   /// Increments the active view reference count and starts or updates the shared telemetry stream.
   func retain(settings: VigiliaSettings) {
      activeSubscribers += 1
      let activeSettings = settings
      if activeSubscribers == 1 {
         latestUpdate = TelemetryUpdate(
            snapshot: latestUpdate.snapshot,
            connectionState: settings.demoMode ? .demo : .connecting,
            lastSuccessDate: latestUpdate.lastSuccessDate
         )
         pollTask?.cancel()
         pollTask = Task { [weak self, client] in
            await client.start(settings: activeSettings)
            while !Task.isCancelled {
               let update = await client.latestUpdate()
               await MainActor.run { [weak self] in
                  self?.latestUpdate = update
               }
               try? await Task.sleep(nanoseconds: Constants.pollIntervalNanoseconds)
            }
         }
      } else {
         Task { [client] in
            await client.updateSettings(activeSettings)
         }
      }
   }

   /// Pushes updated user settings to the shared `TelemetryClient` when at least one subscriber is active.
   func updateSettings(_ settings: VigiliaSettings) {
      guard activeSubscribers > 0 else {
         return
      }
      Task { [client] in
         await client.updateSettings(settings)
      }
   }

   /// Decrements the active view reference count and stops the background stream when the last view detaches.
   func release() {
      activeSubscribers = max(0, activeSubscribers - 1)
      if activeSubscribers == 0 {
         pollTask?.cancel()
         pollTask = nil
         Task { [client] in
            await client.stop()
         }
      }
   }
}

/// Native macOS `ScreenSaverView` hosting the Metal 3 Grand Mainframe Metropolis renderer.
/// Drives `MTKView` cooperatively from `animateOneFrame()` (eliminating `CVDisplayLink` thread leaks),
/// shares one process-wide telemetry stream and animation clock, and spans one unified 3D panorama across all monitors.
@MainActor
@objc(VigiliaScreenSaverView)
public final class VigiliaScreenSaverView: ScreenSaverView {
   /// Metal clear-color, frame-rate safety floor, and minimum viewport geometry constants.
   private enum Constants {
      static let clearColorRed: Double = 0.012
      static let clearColorGreen: Double = 0.024
      static let clearColorBlue: Double = 0.047
      static let clearColorAlpha: Double = 1.0
      static let minEffectiveFps = 15
      static let minBoundsDimension: CGFloat = 16.0
   }

   private let logger = Logger(subsystem: "com.koftwentytwo.vigilia", category: "VigiliaScreenSaverView")
   private let settingsStore: VigiliaSettingsStore

   private var settings: VigiliaSettings
   private var metalView: MTKView?
   private var renderer: MetropolisRenderer?
   private var configureController: ConfigureSheetController?
   private var isRetainingTelemetry = false
   private var screenChangeObserver: NSObjectProtocol?
   private var lastResolvedWindowFrame: NSRect = .zero
   private var lastResolvedScreenCount: Int = 0

   /// Designated initializer invoked by `legacyScreenSaver` and System Settings preview.
   public override init?(frame: NSRect, isPreview: Bool) {
      let store = VigiliaSettingsStore(suiteName: VigiliaSettings.moduleIdentifier)
      let saverDefaults = ScreenSaverDefaults(forModuleWithName: VigiliaSettings.moduleIdentifier)
      self.settingsStore = store
      self.settings = store.load(from: saverDefaults)
      super.init(frame: frame, isPreview: isPreview)
      animationTimeInterval = resolveFrameInterval()
      setupMetalSurface()
   }

   /// Storyboard/XIB coder initializer.
   public required init?(coder: NSCoder) {
      let store = VigiliaSettingsStore(suiteName: VigiliaSettings.moduleIdentifier)
      let saverDefaults = ScreenSaverDefaults(forModuleWithName: VigiliaSettings.moduleIdentifier)
      self.settingsStore = store
      self.settings = store.load(from: saverDefaults)
      super.init(coder: coder)
      animationTimeInterval = resolveFrameInterval()
      setupMetalSurface()
   }

   /// Advertises that this screen saver exposes an interactive Configure Sheet in System Settings.
   public override var hasConfigureSheet: Bool {
      true
   }

   /// Lazily constructs and returns the dark-mode Configure Sheet window synchronized with current settings.
   public override var configureSheet: NSWindow? {
      if configureController == nil {
         configureController = ConfigureSheetController(
            initialSettings: settings,
            onSave: { [weak self] updated in
               self?.applyUpdatedSettings(updated)
            }
         )
      }
      configureController?.reload(with: settings)
      return configureController?.window
   }

   /// Synchronizes the embedded `MTKView` frame and panoramic display span when view bounds change.
   public override func layout() {
      super.layout()
      metalView?.frame = bounds
      updateDisplaySpan()
   }

   /// Tears down GPU and telemetry subscriptions when removed from a window, or refreshes display mapping when attached.
   public override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      if window == nil {
         teardownResources()
      } else {
         metalView?.frame = bounds
         updateDisplaySpan()
      }
   }

   /// Reloads persisted preferences, retains the shared telemetry stream, and observes display topology changes.
   public override func startAnimation() {
      super.startAnimation()
      let saverDefaults = ScreenSaverDefaults(forModuleWithName: VigiliaSettings.moduleIdentifier)
      settings = settingsStore.load(from: saverDefaults)
      animationTimeInterval = resolveFrameInterval()
      applySettingsToMetal()
      metalView?.frame = bounds
      updateDisplaySpan()

      if !isRetainingTelemetry {
         SharedTelemetryHub.shared.retain(settings: settings)
         isRetainingTelemetry = true
      } else {
         SharedTelemetryHub.shared.updateSettings(settings)
      }

      if screenChangeObserver == nil {
         screenChangeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
         ) { [weak self] _ in
            Task { @MainActor [weak self] in
               self?.lastResolvedScreenCount = 0
               self?.updateDisplaySpan()
            }
         }
      }
   }

   /// Halts animation and releases offscreen Metal render targets and telemetry subscriptions.
   public override func stopAnimation() {
      super.stopAnimation()
      teardownResources()
   }

   /// Drives one cooperative Metal render frame using the latest telemetry update and verified display span.
   public override func animateOneFrame() {
      guard let metalView, let renderer else {
         return
      }
      if metalView.frame.size != bounds.size {
         metalView.frame = bounds
      }

      let currentWindowFrame = window?.frame ?? .zero
      if currentWindowFrame != lastResolvedWindowFrame || NSScreen.screens.count != lastResolvedScreenCount {
         updateDisplaySpan()
      }

      renderer.applyTelemetry(SharedTelemetryHub.shared.latestUpdate)
      metalView.draw()
   }

   // MARK: - Private Setup & Lifecycle

   /// Creates and attaches the EDR-capable paused `MTKView` and `MetropolisRenderer` instance.
   private func setupMetalSurface() {
      wantsLayer = true
      guard let device = MTLCreateSystemDefaultDevice() else {
         logger.error("No Metal-capable GPU available for Vigilia screen saver")
         return
      }

      let mtkView = MTKView(frame: bounds, device: device)
      mtkView.autoresizingMask = [.width, .height]
      mtkView.colorPixelFormat = .rgba16Float
      mtkView.framebufferOnly = true
      mtkView.clearColor = MTLClearColorMake(
         Constants.clearColorRed,
         Constants.clearColorGreen,
         Constants.clearColorBlue,
         Constants.clearColorAlpha
      )
      mtkView.preferredFramesPerSecond = settings.targetFps
      // Cooperatively driven by ScreenSaverView.animateOneFrame() -> ZERO leaked CVDisplayLink threads across displays.
      mtkView.enableSetNeedsDisplay = false
      mtkView.isPaused = true

      if let metalLayer = mtkView.layer as? CAMetalLayer {
         metalLayer.wantsExtendedDynamicRangeContent = true
         metalLayer.colorspace = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)
            ?? CGColorSpace(name: CGColorSpace.extendedLinearSRGB)
      }

      guard let metropolisRenderer = MetropolisRenderer(view: mtkView, settings: settings) else {
         logger.error("Failed to initialize MetropolisRenderer inside VigiliaScreenSaverView")
         return
      }
      metropolisRenderer.useSharedClock = !isPreview
      metropolisRenderer.cameraMode = .flythrough

      mtkView.delegate = metropolisRenderer
      addSubview(mtkView)
      self.metalView = mtkView
      self.renderer = metropolisRenderer
   }

   /// Removes screen notification observers, releases shared telemetry ownership, and frees GPU render targets.
   private func teardownResources() {
      if let observer = screenChangeObserver {
         NotificationCenter.default.removeObserver(observer)
         screenChangeObserver = nil
      }
      if isRetainingTelemetry {
         SharedTelemetryHub.shared.release()
         isRetainingTelemetry = false
      }
      renderer?.releaseRenderTargets()
   }

   /// Computes the cooperative frame interval in seconds, capping multi-monitor walls at Eco FPS to preserve thermal headroom.
   private func resolveFrameInterval() -> TimeInterval {
      let isMultiMonitor = !isPreview && NSScreen.screens.count > 1
      let effectiveFps = isMultiMonitor ? min(settings.targetFps, VigiliaSettings.ecoFps) : settings.targetFps
      return 1.0 / Double(max(Constants.minEffectiveFps, effectiveFps))
   }

   /// Computes and assigns the single-screen or multi-monitor panoramic `DisplaySpanViewport` for the renderer.
   private func updateDisplaySpan() {
      guard let renderer else {
         return
      }

      let screens = NSScreen.screens
      lastResolvedScreenCount = screens.count
      lastResolvedWindowFrame = window?.frame ?? .zero

      renderer.cameraMode = .flythrough
      renderer.useSharedClock = !isPreview

      let boundsW = Float(max(Constants.minBoundsDimension, bounds.width))
      let boundsH = Float(max(Constants.minBoundsDimension, bounds.height))

      if isPreview || settings.multiMonitorMode == .mirror || screens.count <= 1 {
         renderer.displaySpan = DisplaySpanViewport.singleScreen(width: boundsW, height: boundsH)
         return
      }

      let primaryScreen = screens.first(where: { $0.frame.origin == .zero }) ?? screens.first
      let currentScreen = resolveCurrentScreen(in: screens) ?? primaryScreen
      guard let primaryFrame = primaryScreen?.frame, let currentFrame = currentScreen?.frame else {
         renderer.displaySpan = DisplaySpanViewport.singleScreen(width: boundsW, height: boundsH)
         return
      }

      let allFrames = screens.map(\.frame)
      renderer.displaySpan = DisplaySpanViewport.fromAppKitScreens(
         allFrames: allFrames,
         primaryFrame: primaryFrame,
         currentFrame: currentFrame
      )
   }

   /// Resolves the physical `NSScreen` hosting this view's window by direct screen reference or largest overlap area.
   private func resolveCurrentScreen(in screens: [NSScreen]) -> NSScreen? {
      if let screen = window?.screen {
         return screen
      }
      guard let winFrame = window?.frame, !winFrame.isEmpty else {
         return nil
      }
      var bestScreen: NSScreen?
      var bestArea: CGFloat = 0.0
      for screen in screens {
         let overlap = screen.frame.intersection(winFrame)
         let area = overlap.isNull ? 0.0 : overlap.width * overlap.height
         if area > bestArea {
            bestArea = area
            bestScreen = screen
         }
      }
      return bestScreen
   }

   /// Persists updated settings from the Configure Sheet and reapplies them to the renderer, display span, and telemetry hub.
   private func applyUpdatedSettings(_ updated: VigiliaSettings) {
      settings = updated
      let saverDefaults = ScreenSaverDefaults(forModuleWithName: VigiliaSettings.moduleIdentifier)
      settingsStore.save(updated, to: saverDefaults)
      animationTimeInterval = resolveFrameInterval()
      applySettingsToMetal()
      updateDisplaySpan()
      SharedTelemetryHub.shared.updateSettings(updated)
   }

   /// Propagates the active target FPS and settings snapshot to `metalView` and `renderer`.
   private func applySettingsToMetal() {
      metalView?.preferredFramesPerSecond = settings.targetFps
      renderer?.updateSettings(settings)
   }
}

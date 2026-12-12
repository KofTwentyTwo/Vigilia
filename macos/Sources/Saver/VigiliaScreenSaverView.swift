import AppKit
import Metal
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

/// Lightweight `CAMetalLayer`-backed host view avoiding `MTKView` main-thread VSync serialization across displays.
@MainActor
private final class MetalLayerSurfaceView: NSView {
   /// Metal layer triple-buffering and background clear constants.
   private enum Constants {
      static let maxDrawableCount = 3
   }

   let metalLayer: CAMetalLayer

   /// Creates a layer-hosting `NSView` backed by an EDR-enabled triple-buffered `CAMetalLayer`.
   override init(frame frameRect: NSRect) {
      let layer = CAMetalLayer()
      layer.device = MTLCreateSystemDefaultDevice()
      layer.pixelFormat = .rgba16Float
      layer.framebufferOnly = true
      layer.maximumDrawableCount = Constants.maxDrawableCount
      layer.displaySyncEnabled = true
      layer.allowsNextDrawableTimeout = true
      layer.wantsExtendedDynamicRangeContent = true
      layer.colorspace = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)
         ?? CGColorSpace(name: CGColorSpace.extendedLinearSRGB)
      self.metalLayer = layer
      super.init(frame: frameRect)
      wantsLayer = true
      self.layer = layer
   }

   /// Unavailable storyboard initializer.
   @available(*, unavailable)
   required init?(coder: NSCoder) {
      fatalError("init(coder:) is unsupported for MetalLayerSurfaceView")
   }
}

/// Thread-safe per-display geometry & EDR metadata shared between `@MainActor` layout callbacks and the background render queue.
private struct DisplaySurfaceSnapshot: Sendable {
   var logicalBounds: CGSize = .zero
   var backingScale: CGFloat = 1.0
   var edrHeadroom: Float = 1.0
}

/// Native macOS `ScreenSaverView` hosting the Metal 3 Grand Mainframe Metropolis renderer.
/// Each display runs on its own dedicated `.userInteractive` serial background `DispatchQueue` + `DispatchSourceTimer`
/// so multi-monitor 5K/6K arrays render and present in parallel at smooth 60 FPS without blocking `DispatchQueue.main`.
@MainActor
@objc(VigiliaScreenSaverView)
public final class VigiliaScreenSaverView: ScreenSaverView {
   /// Frame pacing, telemetry polling, Retina scale capping, and minimum viewport geometry constants.
   private enum Constants {
      static let minEffectiveFps = 15
      static let maxNativeRefreshFps = 120
      static let mainTelemetrySyncIntervalSeconds: TimeInterval = 0.25
      static let timerLeewayMilliseconds = 2
      static let nanosecondsPerSecond: Double = 1_000_000_000.0
      static let minBoundsDimension: CGFloat = 16.0
      static let multiMonitorContentsScale: CGFloat = 1.0
      static let singleMonitorMaxContentsScale: CGFloat = 2.0
      static let defaultBackingScale: CGFloat = 2.0
   }

   private let logger = Logger(subsystem: "com.koftwentytwo.vigilia", category: "VigiliaScreenSaverView")
   private let settingsStore: VigiliaSettingsStore
   private let renderQueue = DispatchQueue(
      label: "com.koftwentytwo.vigilia.display-render.\(UUID().uuidString)",
      qos: .userInteractive
   )
   private let surfaceSnapshot = OSAllocatedUnfairLock<DisplaySurfaceSnapshot>(initialState: DisplaySurfaceSnapshot())

   private var settings: VigiliaSettings
   private var metalView: MetalLayerSurfaceView?
   private var renderer: MetropolisRenderer?
   private var renderTimer: DispatchSourceTimer?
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
      animationTimeInterval = Constants.mainTelemetrySyncIntervalSeconds
      setupMetalSurface()
   }

   /// Storyboard/XIB coder initializer.
   public required init?(coder: NSCoder) {
      let store = VigiliaSettingsStore(suiteName: VigiliaSettings.moduleIdentifier)
      let saverDefaults = ScreenSaverDefaults(forModuleWithName: VigiliaSettings.moduleIdentifier)
      self.settingsStore = store
      self.settings = store.load(from: saverDefaults)
      super.init(coder: coder)
      animationTimeInterval = Constants.mainTelemetrySyncIntervalSeconds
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

   /// Synchronizes the embedded `CAMetalLayer` frame, drawable scale, and panoramic display span when view bounds change.
   public override func layout() {
      super.layout()
      syncMetalLayerMetrics()
      updateDisplaySpan()
   }

   /// Tears down GPU and background render timer when removed from a window, or refreshes display mapping when attached.
   public override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      if window == nil {
         teardownResources()
      } else {
         syncMetalLayerMetrics()
         updateDisplaySpan()
      }
   }

   /// Reloads persisted preferences, retains the shared telemetry stream, observes display topology, and starts the per-display render timer.
   public override func startAnimation() {
      super.startAnimation()
      let saverDefaults = ScreenSaverDefaults(forModuleWithName: VigiliaSettings.moduleIdentifier)
      settings = settingsStore.load(from: saverDefaults)
      animationTimeInterval = Constants.mainTelemetrySyncIntervalSeconds
      renderer?.updateSettings(settings)
      syncMetalLayerMetrics()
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
               self?.syncMetalLayerMetrics()
               self?.updateDisplaySpan()
            }
         }
      }

      startBackgroundRenderTimer()
   }

   /// Halts the per-display background render timer and releases GPU render targets and telemetry subscriptions.
   public override func stopAnimation() {
      super.stopAnimation()
      teardownResources()
   }

   /// Lightweight main-thread tick (4 Hz) synchronizing telemetry updates and display geometry without ever blocking on VSync.
   public override func animateOneFrame() {
      guard let renderer else {
         return
      }
      if metalView?.frame.size != bounds.size {
         syncMetalLayerMetrics()
      }

      let currentWindowFrame = window?.frame ?? .zero
      if currentWindowFrame != lastResolvedWindowFrame || NSScreen.screens.count != lastResolvedScreenCount {
         syncMetalLayerMetrics()
         updateDisplaySpan()
      } else {
         refreshSurfaceSnapshot()
      }

      renderer.applyTelemetry(SharedTelemetryHub.shared.latestUpdate)
   }

   // MARK: - Private Setup & Lifecycle

   /// Creates and attaches the EDR-capable `MetalLayerSurfaceView` and shared-context `MetropolisRenderer`.
   private func setupMetalSurface() {
      wantsLayer = true
      let surface = MetalLayerSurfaceView(frame: bounds)
      surface.autoresizingMask = [.width, .height]

      guard let metropolisRenderer = MetropolisRenderer(
         device: surface.metalLayer.device,
         drawablePixelFormat: surface.metalLayer.pixelFormat,
         settings: settings
      ) else {
         logger.error("Failed to initialize MetropolisRenderer inside VigiliaScreenSaverView")
         return
      }
      metropolisRenderer.useSharedClock = !isPreview
      metropolisRenderer.cameraMode = settings.cameraMode

      addSubview(surface)
      self.metalView = surface
      self.renderer = metropolisRenderer
      syncMetalLayerMetrics()
   }

   /// Starts or restarts the deterministic per-display `DispatchSourceTimer` on `renderQueue` at Eco 30 FPS or native display refresh (up to 120 Hz ProMotion).
   private func startBackgroundRenderTimer() {
      stopBackgroundRenderTimer()
      guard let metalView, let renderer else {
         return
      }

      let screen = window?.screen ?? resolveCurrentScreen(in: NSScreen.screens) ?? NSScreen.main
      let nativeScreenFps = screen?.maximumFramesPerSecond ?? VigiliaSettings.standardFps
      let targetFps: Int
      if settings.targetFps <= VigiliaSettings.ecoFps {
         targetFps = max(Constants.minEffectiveFps, settings.targetFps)
      } else {
         targetFps = min(Constants.maxNativeRefreshFps, max(VigiliaSettings.standardFps, nativeScreenFps))
      }
      let intervalNanos = Int((Constants.nanosecondsPerSecond / Double(targetFps)).rounded())
      let layer = metalView.metalLayer
      let snapshotLock = surfaceSnapshot

      let timer = DispatchSource.makeTimerSource(flags: .strict, queue: renderQueue)
      timer.schedule(
         deadline: .now(),
         repeating: .nanoseconds(intervalNanos),
         leeway: .milliseconds(Constants.timerLeewayMilliseconds)
      )
      timer.setEventHandler {
         let snapshot = snapshotLock.withLock { $0 }
         guard snapshot.logicalBounds.width >= Constants.minBoundsDimension,
            snapshot.logicalBounds.height >= Constants.minBoundsDimension
         else {
            return
         }
         renderer.renderFrame(
            to: layer,
            logicalBounds: snapshot.logicalBounds,
            backingScale: snapshot.backingScale,
            edrHeadroom: snapshot.edrHeadroom
         )
      }
      timer.resume()
      renderTimer = timer
   }

   /// Deterministically cancels and releases the background `DispatchSourceTimer` so zero threads or timers leak.
   private func stopBackgroundRenderTimer() {
      if let timer = renderTimer {
         timer.setEventHandler {}
         timer.cancel()
         renderTimer = nil
      }
   }

   /// Stops rendering, removes screen notification observers, releases shared telemetry ownership, and frees GPU targets.
   private func teardownResources() {
      stopBackgroundRenderTimer()
      if let observer = screenChangeObserver {
         NotificationCenter.default.removeObserver(observer)
         screenChangeObserver = nil
      }
      if isRetainingTelemetry {
         SharedTelemetryHub.shared.release()
         isRetainingTelemetry = false
      }
      if let renderer {
         renderQueue.async {
            renderer.releaseRenderTargets()
         }
      }
   }

   /// Updates `CAMetalLayer` frame, optimal native scale (`1.0` across multi-monitor 5K/6K walls for 4x faster fill + 1:1 sharpness), and drawable size.
   private func syncMetalLayerMetrics() {
      guard let metalView else {
         return
      }
      metalView.frame = bounds
      let isMultiMonitor = !isPreview && NSScreen.screens.count > 1
      let windowScale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? Constants.defaultBackingScale
      let effectiveScale: CGFloat = isMultiMonitor
         ? Constants.multiMonitorContentsScale
         : min(Constants.singleMonitorMaxContentsScale, max(1.0, windowScale))

      metalView.metalLayer.contentsScale = effectiveScale
      let drawableW = max(Constants.minBoundsDimension, (bounds.width * effectiveScale).rounded(.down))
      let drawableH = max(Constants.minBoundsDimension, (bounds.height * effectiveScale).rounded(.down))
      let nextDrawableSize = CGSize(width: drawableW, height: drawableH)
      if metalView.metalLayer.drawableSize != nextDrawableSize {
         metalView.metalLayer.drawableSize = nextDrawableSize
      }
      refreshSurfaceSnapshot(overrideScale: effectiveScale)
   }

   /// Copies current AppKit logical bounds, scale factor, and live EDR headroom into `surfaceSnapshot` for the render queue.
   private func refreshSurfaceSnapshot(overrideScale: CGFloat? = nil) {
      let scale = overrideScale ?? metalView?.metalLayer.contentsScale ?? 1.0
      let screen = window?.screen ?? resolveCurrentScreen(in: NSScreen.screens) ?? NSScreen.main
      let rawEdr = Float(screen?.maximumExtendedDynamicRangeColorComponentValue ?? 1.0)
      let boundsSize = bounds.size
      surfaceSnapshot.withLock {
         $0.logicalBounds = boundsSize
         $0.backingScale = scale
         $0.edrHeadroom = max(1.0, rawEdr)
      }
   }

   /// Computes and assigns the single-screen or multi-monitor panoramic `DisplaySpanViewport` for the renderer.
   private func updateDisplaySpan() {
      guard let renderer else {
         return
      }

      let screens = NSScreen.screens
      lastResolvedScreenCount = screens.count
      lastResolvedWindowFrame = window?.frame ?? .zero

      renderer.cameraMode = settings.cameraMode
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

   /// Persists updated settings from the Configure Sheet and reapplies them to the renderer, display span, timer, and telemetry hub.
   private func applyUpdatedSettings(_ updated: VigiliaSettings) {
      settings = updated
      let saverDefaults = ScreenSaverDefaults(forModuleWithName: VigiliaSettings.moduleIdentifier)
      settingsStore.save(updated, to: saverDefaults)
      renderer?.updateSettings(updated)
      syncMetalLayerMetrics()
      updateDisplaySpan()
      SharedTelemetryHub.shared.updateSettings(updated)
      if renderTimer != nil {
         startBackgroundRenderTimer()
      }
   }
}

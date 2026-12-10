import AppKit
import Metal
import MetalKit
import os
import QuartzCore
import VigiliaCore

/// Interactive keyboard-aware `MTKView` for the standalone `VigiliaPreview` harness.
@MainActor
final class PreviewMetalView: MTKView {
   var onKeyPress: (@MainActor (String) -> Void)?

   override var acceptsFirstResponder: Bool {
      true
   }

   override func keyDown(with event: NSEvent) {
      if let chars = event.charactersIgnoringModifiers?.lowercased(), !chars.isEmpty {
         onKeyPress?(chars)
      } else {
         super.keyDown(with: event)
      }
   }
}

/// Thin resizable macOS preview harness for testing the Metal 3 Grand Mainframe Metropolis
/// without installing into System Settings (`1/2/3` camera, `T` theme, `S` spike, `N` night watch, `R` redacted, `D` demo).
@MainActor
final class PreviewAppDelegate: NSObject, NSApplicationDelegate {
   private enum Constants {
      static let defaultWindowWidth: CGFloat = 1_440.0
      static let defaultWindowHeight: CGFloat = 810.0
      static let telemetryPollNanoseconds: UInt64 = 500_000_000
   }

   private let logger = Logger(subsystem: "com.koftwentytwo.vigilia", category: "VigiliaPreview")
   private let settingsStore: VigiliaSettingsStore
   private let telemetryClient = TelemetryClient()

   private var window: NSWindow?
   private var metalView: PreviewMetalView?
   private var renderer: MetropolisRenderer?
   private var settings: VigiliaSettings
   private var telemetryTask: Task<Void, Never>?

   override init() {
      let store = VigiliaSettingsStore(suiteName: VigiliaSettings.moduleIdentifier)
      var loaded = store.load()
      loaded.demoMode = true
      self.settingsStore = store
      self.settings = loaded
      super.init()
   }

   func applicationDidFinishLaunching(_ notification: Notification) {
      guard let device = MTLCreateSystemDefaultDevice() else {
         logger.error("Metal GPU device unavailable; exiting VigiliaPreview")
         NSApp.terminate(nil)
         return
      }

      let rect = NSRect(x: 0, y: 0, width: Constants.defaultWindowWidth, height: Constants.defaultWindowHeight)
      let win = NSWindow(
         contentRect: rect,
         styleMask: [.titled, .closable, .miniaturizable, .resizable],
         backing: .buffered,
         defer: false
      )
      win.center()
      win.appearance = NSAppearance(named: .darkAqua)
      win.backgroundColor = NSColor(red: 0.012, green: 0.024, blue: 0.047, alpha: 1.0)

      let mtkView = PreviewMetalView(frame: rect, device: device)
      mtkView.autoresizingMask = [.width, .height]
      mtkView.colorPixelFormat = .rgba16Float
      mtkView.framebufferOnly = true
      mtkView.preferredFramesPerSecond = settings.targetFps

      if let metalLayer = mtkView.layer as? CAMetalLayer {
         metalLayer.wantsExtendedDynamicRangeContent = true
         metalLayer.colorspace = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)
            ?? CGColorSpace(name: CGColorSpace.extendedLinearSRGB)
      }

      guard let metropolisRenderer = MetropolisRenderer(view: mtkView, settings: settings) else {
         logger.error("Failed to initialize MetropolisRenderer in VigiliaPreview")
         NSApp.terminate(nil)
         return
      }
      metropolisRenderer.isPreviewApp = true

      mtkView.delegate = metropolisRenderer
      mtkView.onKeyPress = { [weak self] key in
         self?.handleShortcut(key)
      }

      win.contentView = mtkView
      win.makeKeyAndOrderFront(nil)
      win.makeFirstResponder(mtkView)
      NSApp.activate(ignoringOtherApps: true)

      self.window = win
      self.metalView = mtkView
      self.renderer = metropolisRenderer
      refreshWindowTitle()
      startTelemetryPump()
   }

   func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
      true
   }

   func applicationWillTerminate(_ notification: Notification) {
      telemetryTask?.cancel()
      Task { [telemetryClient] in
         await telemetryClient.stop()
      }
   }

   private func handleShortcut(_ key: String) {
      guard let renderer else {
         return
      }
      switch key {
      case "1":
         renderer.cameraMode = .flythrough
      case "2":
         renderer.cameraMode = .aerial
      case "3":
         renderer.cameraMode = .canyon
      case "t":
         settings.paletteId = settings.paletteId.next
         renderer.updateSettings(settings)
      case "s":
         renderer.spikeOverride.toggle()
      case "n":
         renderer.nightWatchOverride.toggle()
      case "r":
         settings.redactedMode.toggle()
         renderer.updateSettings(settings)
         syncClientSettings()
      case "d":
         settings.demoMode.toggle()
         renderer.updateSettings(settings)
         syncClientSettings()
      case "f":
         settings.targetFps = settings.targetFps <= VigiliaSettings.ecoFps
            ? VigiliaSettings.standardFps
            : VigiliaSettings.ecoFps
         metalView?.preferredFramesPerSecond = settings.targetFps
         renderer.updateSettings(settings)
      default:
         return
      }
      settingsStore.save(settings)
      refreshWindowTitle()
   }

   private func syncClientSettings() {
      let updated = settings
      Task { [telemetryClient] in
         await telemetryClient.updateSettings(updated)
      }
   }

   private func startTelemetryPump() {
      telemetryTask?.cancel()
      let initial = settings
      telemetryTask = Task { [weak self, telemetryClient] in
         await telemetryClient.start(settings: initial)
         while !Task.isCancelled {
            let update = await telemetryClient.latestUpdate()
            await MainActor.run { [weak self] in
               self?.renderer?.applyTelemetry(update)
            }
            try? await Task.sleep(nanoseconds: Constants.telemetryPollNanoseconds)
         }
      }
   }

   private func refreshWindowTitle() {
      guard let renderer else {
         return
      }
      let modeTag = settings.demoMode ? "DEMO" : "LIVE"
      let nightTag = renderer.nightWatchOverride ? " · NIGHT" : ""
      let spikeTag = renderer.spikeOverride ? " · SPIKE" : ""
      let redactTag = settings.redactedMode ? " · REDACTED" : ""
      window?.title = "Vigilia Preview — \(settings.paletteId.displayName) · \(renderer.cameraMode.displayName) [\(modeTag)\(nightTag)\(spikeTag)\(redactTag)]  (1/2/3 Cam · T Theme · S Spike · N Night · R Redact · D Demo)"
   }
}

/// Application entry point for `VigiliaPreview`.
@main
@MainActor
enum VigiliaPreviewMain {
   static func main() {
      let app = NSApplication.shared
      app.setActivationPolicy(.regular)
      let delegate = PreviewAppDelegate()
      app.delegate = delegate
      app.run()
   }
}

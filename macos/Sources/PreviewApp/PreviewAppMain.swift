import AppKit
import Metal
import MetalKit
import os
import QuartzCore
import VigiliaCore

/// Interactive keyboard-aware `MTKView` for the standalone `VigiliaPreview` harness.
@MainActor
final class PreviewMetalView: MTKView {
   /// Callback invoked on the main actor with the lowercased key character when a key is pressed.
   var onKeyPress: (@MainActor (String) -> Void)?

   /// Allows the Metal preview surface to become first responder so keyboard shortcuts are delivered.
   override var acceptsFirstResponder: Bool {
      true
   }

   /// Routes lowercased key presses to `onKeyPress` and forwards unrecognized events to `super`.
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
   /// Window geometry, background color, and telemetry polling constants for the preview harness.
   private enum Constants {
      static let defaultWindowWidth: CGFloat = 1_440.0
      static let defaultWindowHeight: CGFloat = 810.0
      static let maxNativeRefreshFps = 120
      static let telemetryPollNanoseconds: UInt64 = 500_000_000
      static let windowBackgroundRed: CGFloat = 0.012
      static let windowBackgroundGreen: CGFloat = 0.024
      static let windowBackgroundBlue: CGFloat = 0.047
      static let windowBackgroundAlpha: CGFloat = 1.0
   }

   private let logger = Logger(subsystem: "com.koftwentytwo.vigilia", category: "VigiliaPreview")
   private let settingsStore: VigiliaSettingsStore
   private let telemetryClient = TelemetryClient()

   private var window: NSWindow?
   private var metalView: PreviewMetalView?
   private var renderer: MetropolisRenderer?
   private var configureController: ConfigureSheetController?
   private var settings: VigiliaSettings
   private var telemetryTask: Task<Void, Never>?

   /// Loads persisted Vigilia settings so the desktop monitoring app connects to live fleet telemetry by default.
   override init() {
      let store = VigiliaSettingsStore(suiteName: VigiliaSettings.moduleIdentifier)
      self.settingsStore = store
      self.settings = store.load()
      super.init()
   }

   /// Creates the dark-mode Metal window, installs the macOS menu bar, initializes `MetropolisRenderer`, and starts telemetry polling.
   func applicationDidFinishLaunching(_ notification: Notification) {
      setupMainMenu()

      guard let device = MTLCreateSystemDefaultDevice() else {
         logger.error("Metal GPU device unavailable; exiting Vigilia")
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
      win.collectionBehavior = [.fullScreenPrimary]
      win.appearance = NSAppearance(named: .darkAqua)
      win.backgroundColor = NSColor(
         red: Constants.windowBackgroundRed,
         green: Constants.windowBackgroundGreen,
         blue: Constants.windowBackgroundBlue,
         alpha: Constants.windowBackgroundAlpha
      )

      let mtkView = PreviewMetalView(frame: rect, device: device)
      mtkView.autoresizingMask = [.width, .height]
      mtkView.colorPixelFormat = .rgba16Float
      mtkView.framebufferOnly = true
      mtkView.preferredFramesPerSecond = resolvePreferredFramesPerSecond()

      if let metalLayer = mtkView.layer as? CAMetalLayer {
         metalLayer.wantsExtendedDynamicRangeContent = true
         metalLayer.colorspace = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)
            ?? CGColorSpace(name: CGColorSpace.extendedLinearSRGB)
      }

      guard let metropolisRenderer = MetropolisRenderer(view: mtkView, settings: settings) else {
         logger.error("Failed to initialize MetropolisRenderer in Vigilia")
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

   /// Builds the standard macOS application menu bar with About, Settings (⌘,), View camera/theme controls, and Full Screen (⌃⌘F).
   private func setupMainMenu() {
      let mainMenu = NSMenu()

      let appMenuItem = NSMenuItem()
      mainMenu.addItem(appMenuItem)
      let appMenu = NSMenu(title: "Vigilia")
      appMenu.addItem(withTitle: "About Vigilia", action: #selector(openAboutPanel), keyEquivalent: "")
      appMenu.addItem(NSMenuItem.separator())
      appMenu.addItem(withTitle: "Settings…", action: #selector(openSettingsSheet), keyEquivalent: ",")
      appMenu.addItem(NSMenuItem.separator())
      appMenu.addItem(withTitle: "Hide Vigilia", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
      appMenu.addItem(withTitle: "Quit Vigilia", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
      appMenuItem.submenu = appMenu

      let viewMenuItem = NSMenuItem()
      mainMenu.addItem(viewMenuItem)
      let viewMenu = NSMenu(title: "View")
      viewMenu.addItem(withTitle: "Flythrough Camera", action: #selector(selectFlythroughCamera), keyEquivalent: "1")
      viewMenu.addItem(withTitle: "Grand Aerial Camera", action: #selector(selectAerialCamera), keyEquivalent: "2")
      viewMenu.addItem(withTitle: "Canyon Dive Camera", action: #selector(selectCanyonCamera), keyEquivalent: "3")
      viewMenu.addItem(withTitle: "Apple TV Aerial Drift", action: #selector(selectAerialDriftCamera), keyEquivalent: "4")
      viewMenu.addItem(withTitle: "Apple TV Coastal Approach", action: #selector(selectCoastalApproachCamera), keyEquivalent: "5")
      viewMenu.addItem(withTitle: "Auto Showcase (All Styles)", action: #selector(selectAutoShowcaseCamera), keyEquivalent: "6")
      viewMenu.addItem(NSMenuItem.separator())
      viewMenu.addItem(withTitle: "Slower Camera Speed", action: #selector(decreaseCameraSpeed), keyEquivalent: "-")
      viewMenu.addItem(withTitle: "Faster Camera Speed", action: #selector(increaseCameraSpeed), keyEquivalent: "+")
      viewMenu.addItem(NSMenuItem.separator())
      viewMenu.addItem(withTitle: "Next Color Theme", action: #selector(cycleColorTheme), keyEquivalent: "t")
      viewMenu.addItem(withTitle: "Cycle HUD Density", action: #selector(cycleHudDensity), keyEquivalent: "h")
      viewMenu.addItem(withTitle: "Toggle Redacted Mode", action: #selector(toggleRedactedMode), keyEquivalent: "r")
      viewMenu.addItem(withTitle: "Toggle Demo Mode", action: #selector(toggleDemoMode), keyEquivalent: "d")
      viewMenu.addItem(NSMenuItem.separator())
      let fullScreenItem = NSMenuItem(
         title: "Enter Full Screen",
         action: #selector(NSWindow.toggleFullScreen(_:)),
         keyEquivalent: "f"
      )
      fullScreenItem.keyEquivalentModifierMask = [.command, .control]
      viewMenu.addItem(fullScreenItem)
      viewMenuItem.submenu = viewMenu

      let windowMenuItem = NSMenuItem()
      mainMenu.addItem(windowMenuItem)
      let windowMenu = NSMenu(title: "Window")
      windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
      windowMenu.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
      windowMenuItem.submenu = windowMenu

      NSApp.mainMenu = mainMenu
      NSApp.windowsMenu = windowMenu
   }

   /// Presents the standard macOS About Vigilia panel with James Maes / KofTwentyTwo attribution.
   @objc private func openAboutPanel() {
      let credits = NSAttributedString(
         string: "Created by James Maes · KofTwentyTwo\nhttps://git.kof22.com/KofTwentyTwo/Vigilia\n100% local HDR 3D Mainframe Metropolis monitor & screen saver."
      )
      NSApp.orderFrontStandardAboutPanel(options: [
         .credits: credits
      ])
   }

   /// Opens the native Vigilia Settings sheet and applies saved changes live to the desktop monitor window.
   @objc private func openSettingsSheet() {
      guard let window else {
         return
      }
      let controller = configureController ?? ConfigureSheetController(
         initialSettings: settings,
         onSave: { [weak self] updated in
            self?.applyUpdatedSettings(updated)
         }
      )
      configureController = controller
      controller.reload(with: settings)
      window.beginSheet(controller.window)
   }

   /// Persists updated settings and pushes them immediately to the Metal renderer, refresh rate, and telemetry client.
   private func applyUpdatedSettings(_ updated: VigiliaSettings) {
      settings = updated
      settingsStore.save(updated)
      metalView?.preferredFramesPerSecond = resolvePreferredFramesPerSecond()
      renderer?.updateSettings(updated)
      syncClientSettings()
      refreshWindowTitle()
   }

   /// Switches the desktop monitor camera to Flythrough mode.
   @objc private func selectFlythroughCamera() { handleShortcut("1") }

   /// Switches the desktop monitor camera to Grand Aerial mode.
   @objc private func selectAerialCamera() { handleShortcut("2") }

   /// Switches the desktop monitor camera to Canyon Dive mode.
   @objc private func selectCanyonCamera() { handleShortcut("3") }

   /// Switches the desktop monitor camera to Apple TV Aerial Drift mode.
   @objc private func selectAerialDriftCamera() { handleShortcut("4") }

   /// Switches the desktop monitor camera to Apple TV Coastal Approach mode.
   @objc private func selectCoastalApproachCamera() { handleShortcut("5") }

   /// Switches the desktop monitor camera to Auto Showcase mode.
   @objc private func selectAutoShowcaseCamera() { handleShortcut("6") }

   /// Decreases camera motion speed by 0.25×.
   @objc private func decreaseCameraSpeed() { handleShortcut("-") }

   /// Increases camera motion speed by 0.25×.
   @objc private func increaseCameraSpeed() { handleShortcut("+") }

   /// Cycles to the next hardware color theme.
   @objc private func cycleColorTheme() { handleShortcut("t") }

   /// Cycles to the next HUD density preset.
   @objc private func cycleHudDensity() { handleShortcut("h") }

   /// Toggles Public / Redacted privacy mode.
   @objc private func toggleRedactedMode() { handleShortcut("r") }

   /// Toggles between Live fleet telemetry and synthetic Demo mode.
   @objc private func toggleDemoMode() { handleShortcut("d") }

   /// Terminates the preview application immediately when its main window is closed.
   func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
      true
   }

   /// Cancels the telemetry polling task and stops the background `TelemetryClient` before exit.
   func applicationWillTerminate(_ notification: Notification) {
      telemetryTask?.cancel()
      Task { [telemetryClient] in
         await telemetryClient.stop()
      }
   }

   /// Applies interactive keyboard shortcuts (`1/2/3`, `T`, `H`, `S`, `N`, `R`, `D`, `F`) to the renderer and persists settings.
   private func handleShortcut(_ key: String) {
      guard let renderer else {
         return
      }
      switch key {
      case "1":
         settings.cameraMode = .flythrough
         renderer.updateSettings(settings)
      case "2":
         settings.cameraMode = .aerial
         renderer.updateSettings(settings)
      case "3":
         settings.cameraMode = .canyon
         renderer.updateSettings(settings)
      case "4":
         settings.cameraMode = .aerialDrift
         renderer.updateSettings(settings)
      case "5":
         settings.cameraMode = .coastalApproach
         renderer.updateSettings(settings)
      case "6":
         settings.cameraMode = .autoShowcase
         renderer.updateSettings(settings)
      case "-":
         settings.cameraSpeed = VigiliaSettings.sanitizedCameraSpeed(settings.cameraSpeed - 0.25)
         renderer.updateSettings(settings)
      case "+", "=":
         settings.cameraSpeed = VigiliaSettings.sanitizedCameraSpeed(settings.cameraSpeed + 0.25)
         renderer.updateSettings(settings)
      case "t":
         settings.paletteId = settings.paletteId.next
         renderer.updateSettings(settings)
      case "h":
         settings.hudDensity = settings.hudDensity.next
         renderer.updateSettings(settings)
      case "s":
         renderer.spikeOverride.toggle()
      case "n":
         renderer.nightWatchOverride.toggle()
      case "r":
         settings.redactedMode.toggle()
         renderer.updateSettings(settings)
         syncClientSettings()
      case "m":
         settings.showInternetMoon.toggle()
         renderer.updateSettings(settings)
      case "d":
         settings.demoMode.toggle()
         renderer.updateSettings(settings)
         syncClientSettings()
      case "f":
         settings.targetFps = settings.targetFps <= VigiliaSettings.ecoFps
            ? VigiliaSettings.standardFps
            : VigiliaSettings.ecoFps
         metalView?.preferredFramesPerSecond = resolvePreferredFramesPerSecond()
         renderer.updateSettings(settings)
      default:
         return
      }
      settingsStore.save(settings)
      refreshWindowTitle()
   }

   /// Resolves the target `MTKView` frame rate (30 FPS Eco or native ProMotion refresh up to 120 Hz).
   private func resolvePreferredFramesPerSecond() -> Int {
      if settings.targetFps <= VigiliaSettings.ecoFps {
         return VigiliaSettings.ecoFps
      }
      let screenMaxFps = window?.screen?.maximumFramesPerSecond ?? NSScreen.main?.maximumFramesPerSecond ?? VigiliaSettings.standardFps
      return min(Constants.maxNativeRefreshFps, max(VigiliaSettings.standardFps, screenMaxFps))
   }

   /// Pushes updated transport settings asynchronously to `telemetryClient`.
   private func syncClientSettings() {
      let updated = settings
      Task { [telemetryClient] in
         await telemetryClient.updateSettings(updated)
      }
   }

   /// Starts a background task that polls `telemetryClient` and forwards latest updates to `renderer` on the main actor.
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

   /// Updates the preview window title bar with the active palette, camera mode, and override flags.
   private func refreshWindowTitle() {
      guard let renderer else {
         return
      }
      let modeTag = settings.demoMode ? "DEMO" : "LIVE"
      let nightTag = renderer.nightWatchOverride ? " · NIGHT" : ""
      let spikeTag = renderer.spikeOverride ? " · SPIKE" : ""
      let redactTag = settings.redactedMode ? " · REDACTED" : ""
      let speedTag = String(format: "%.2gx", settings.cameraSpeed)
      window?.title = "Vigilia — \(settings.paletteId.displayName) · \(renderer.cameraMode.displayName) \(speedTag) · \(settings.hudDensity.shortTag) [\(modeTag)\(nightTag)\(spikeTag)\(redactTag)]  (⌘, Settings · 1-6 Cam · -/+ Spd · T Theme · H Hud · D Demo)"
   }
}

/// Parsed command-line arguments for headless offscreen Metal PNG capture mode.
private struct CaptureOptions {
   let outputPath: String
   let width: Int
   let height: Int
   let elapsedSeconds: Float
   let demoMode: Bool
   let spike: Bool
   let nightWatch: Bool

   /// Default capture dimensions and timestamp when optional CLI flags are omitted.
   private enum Defaults {
      static let width = 2_560
      static let height = 1_440
      static let elapsedSeconds: Float = 8.0
   }

   /// Parses `--capture <path>` and optional `--width`, `--height`, `--time`, `--demo`, `--spike`, and `--night` flags.
   static func parse(arguments: [String]) -> CaptureOptions? {
      var outputPath: String?
      var width = Defaults.width
      var height = Defaults.height
      var elapsedSeconds = Defaults.elapsedSeconds
      var demoMode = true
      var spike = false
      var nightWatch = false

      var idx = 1
      while idx < arguments.count {
         let arg = arguments[idx]
         switch arg {
         case "--capture":
            if idx + 1 < arguments.count {
               outputPath = arguments[idx + 1]
               idx += 1
            }
         case "--width":
            if idx + 1 < arguments.count, let parsed = Int(arguments[idx + 1]) {
               width = parsed
               idx += 1
            }
         case "--height":
            if idx + 1 < arguments.count, let parsed = Int(arguments[idx + 1]) {
               height = parsed
               idx += 1
            }
         case "--time":
            if idx + 1 < arguments.count, let parsed = Float(arguments[idx + 1]) {
               elapsedSeconds = parsed
               idx += 1
            }
         case "--demo":
            demoMode = true
         case "--live":
            demoMode = false
         case "--spike":
            spike = true
         case "--night":
            nightWatch = true
         default:
            break
         }
         idx += 1
      }

      guard let outputPath, !outputPath.isEmpty else {
         return nil
      }
      return CaptureOptions(
         outputPath: outputPath,
         width: width,
         height: height,
         elapsedSeconds: elapsedSeconds,
         demoMode: demoMode,
         spike: spike,
         nightWatch: nightWatch
      )
   }
}

/// Parsed command-line arguments for headless GPU benchmark mode.
private struct BenchmarkOptions {
   let width: Int
   let height: Int
   let frames: Int
   let demoMode: Bool
   let spike: Bool
   let nightWatch: Bool

   /// Default benchmark resolution and frame count when optional CLI flags are omitted.
   private enum Defaults {
      static let width = 2_560
      static let height = 1_440
      static let frames = 120
   }

   /// Parses `--benchmark` and optional `--width`, `--height`, `--frames`, `--demo`, `--live`, `--spike`, and `--night` flags.
   static func parse(arguments: [String]) -> BenchmarkOptions? {
      var enabled = false
      var width = Defaults.width
      var height = Defaults.height
      var frames = Defaults.frames
      var demoMode = true
      var spike = false
      var nightWatch = false

      var idx = 1
      while idx < arguments.count {
         let arg = arguments[idx]
         switch arg {
         case "--benchmark":
            enabled = true
         case "--width":
            if idx + 1 < arguments.count, let parsed = Int(arguments[idx + 1]) {
               width = parsed
               idx += 1
            }
         case "--height":
            if idx + 1 < arguments.count, let parsed = Int(arguments[idx + 1]) {
               height = parsed
               idx += 1
            }
         case "--frames":
            if idx + 1 < arguments.count, let parsed = Int(arguments[idx + 1]) {
               frames = parsed
               idx += 1
            }
         case "--demo":
            demoMode = true
         case "--live":
            demoMode = false
         case "--spike":
            spike = true
         case "--night":
            nightWatch = true
         default:
            break
         }
         idx += 1
      }

      guard enabled else {
         return nil
      }
      return BenchmarkOptions(
         width: width,
         height: height,
         frames: frames,
         demoMode: demoMode,
         spike: spike,
         nightWatch: nightWatch
      )
   }
}

/// Application entry point for `VigiliaPreview`, supporting interactive window mode, `--capture`, and `--benchmark`.
@main
@MainActor
enum VigiliaPreviewMain {
   /// Dispatches `--benchmark` or `--capture` headless modes, or opens the interactive Metal preview window.
   static func main() {
      if let bench = BenchmarkOptions.parse(arguments: CommandLine.arguments) {
         runHeadlessBenchmark(bench)
         return
      }

      if let capture = CaptureOptions.parse(arguments: CommandLine.arguments) {
         runHeadlessCapture(capture)
         return
      }

      let app = NSApplication.shared
      app.setActivationPolicy(.regular)
      let delegate = PreviewAppDelegate()
      app.delegate = delegate
      app.run()
   }

   /// Runs a headless Metal 3 GPU throughput benchmark and prints both pipelined and serial ms/frame & uncapped FPS.
   private static func runHeadlessBenchmark(_ options: BenchmarkOptions) {
      var settings = VigiliaSettings()
      settings.demoMode = options.demoMode
      guard let renderer = MetropolisRenderer(drawablePixelFormat: .rgba16Float, settings: settings) else {
         fputs("ERROR: Failed to initialize Metal MetropolisRenderer for benchmark\n", stderr)
         exit(EXIT_FAILURE)
      }
      renderer.isPreviewApp = true
      renderer.spikeOverride = options.spike
      renderer.nightWatchOverride = options.nightWatch
      renderer.displaySpan = DisplaySpanViewport.singleScreen(width: Float(options.width), height: Float(options.height))

      do {
         let result = try renderer.runBenchmark(width: options.width, height: options.height, frames: options.frames)
         let summary = String(
            format: "Vigilia GPU Benchmark [%@] %dx%d (internal %dx%d), %d frames: pipelined %.3f ms/frame | %.1f FPS uncapped (total %.3fs) | serial %.3f ms/frame | %.1f FPS\n",
            result.deviceName,
            result.drawableWidth,
            result.drawableHeight,
            result.internalWidth,
            result.internalHeight,
            result.frameCount,
            result.pipelinedAvgFrameMs,
            result.pipelinedFps,
            result.pipelinedTotalSeconds,
            result.serialAvgFrameMs,
            result.serialFps
         )
         fputs(summary, stdout)
      } catch {
         fputs("ERROR: Benchmark failed: \(error.localizedDescription)\n", stderr)
         exit(EXIT_FAILURE)
      }
   }

   /// Renders a single offscreen Metal 3 frame to a PNG file and exits with status 0 on success or 1 on failure.
   private static func runHeadlessCapture(_ options: CaptureOptions) {
      var settings = VigiliaSettings()
      settings.demoMode = options.demoMode
      guard let renderer = MetropolisRenderer(drawablePixelFormat: .bgra8Unorm, settings: settings) else {
         fputs("ERROR: Failed to initialize Metal MetropolisRenderer for capture\n", stderr)
         exit(EXIT_FAILURE)
      }
      renderer.isPreviewApp = true
      renderer.spikeOverride = options.spike
      renderer.nightWatchOverride = options.nightWatch
      renderer.displaySpan = DisplaySpanViewport.singleScreen(width: Float(options.width), height: Float(options.height))

      do {
         try renderer.renderAndSavePNG(
            to: URL(fileURLWithPath: options.outputPath),
            width: options.width,
            height: options.height,
            elapsedSeconds: options.elapsedSeconds
         )
         fputs("Captured Metal frame -> \(options.outputPath) (\(options.width)x\(options.height))\n", stdout)
      } catch {
         fputs("ERROR: Capture failed: \(error.localizedDescription)\n", stderr)
         exit(EXIT_FAILURE)
      }
   }
}

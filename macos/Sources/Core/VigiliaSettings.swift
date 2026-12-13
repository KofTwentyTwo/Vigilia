import Foundation

/// Multi-monitor behavior for the Vigilia macOS screen saver.
public enum MultiMonitorMode: String, CaseIterable, Codable, Sendable, Equatable {
   /// Primary display flies through the metropolis; secondary displays orbit from an aerial vista.
   case roleAware = "role_aware"
   /// All displays render the same primary flythrough camera choreography.
   case mirror

   /// Human-readable label for the Configure Sheet.
   public var displayName: String {
      switch self {
      case .roleAware:
         return "Unified Panoramic Span (Single Scene Across Displays)"
      case .mirror:
         return "Mirror All Displays (Repeat Scene)"
      }
   }
}

/// Selectable HUD telemetry density presets balancing ambient 3D skyline openness against Mission Control depth.
public enum HudDensityPreset: String, CaseIterable, Codable, Sendable, Equatable {
   /// Full ~56% x 60% roaming telemetry panel (Mission, Fleet, Agents, 16-20 Ops rows) plus spire callouts.
   case missionControl = "mission_control"
   /// Slim ~44% x 38% roaming telemetry panel (Mission, Fleet, up to 2 Agents, 6 Ops rows) plus spire callouts.
   case compact = "compact"
   /// Floating 3D hero spire callouts only, leaving 100% of the skyline open.
   case cinematic = "cinematic"
   /// Zero text or HUD chrome — pure 3D Grand Mainframe Metropolis only.
   case pure3D = "pure_3d"

   /// Human-readable label for the Configure Sheet dropdown.
   public var displayName: String {
      switch self {
      case .missionControl:
         return "Mission Control (Full Telemetry)"
      case .compact:
         return "Compact (Slim Telemetry)"
      case .cinematic:
         return "Cinematic (Spire Callouts Only)"
      case .pure3D:
         return "Pure 3D (No HUD)"
      }
   }

   /// Short uppercase tag shown in the interactive preview HUD bar and window title.
   public var shortTag: String {
      switch self {
      case .missionControl:
         return "MISSION"
      case .compact:
         return "COMPACT"
      case .cinematic:
         return "CINEMATIC"
      case .pure3D:
         return "PURE 3D"
      }
   }

   /// Advances to the next preset in the interactive `H` hotkey cycle.
   public var next: HudDensityPreset {
      switch self {
      case .missionControl:
         return .compact
      case .compact:
         return .cinematic
      case .cinematic:
         return .pure3D
      case .pure3D:
         return .missionControl
      }
   }
}

/// Persisted user configuration exposing all Vigilia screen saver controls.
public struct VigiliaSettings: Codable, Sendable, Equatable {
   /// Default local Vigilia daemon base URL.
   public static let defaultDaemonURL = "http://127.0.0.1:19773"
   /// Standard native VSync refresh marker (unlocks up to 120 Hz ProMotion on macOS).
   public static let standardFps = 60
   /// Eco / laptop battery-saving frame rate.
   public static let ecoFps = 30
   /// Minimum allowed camera speed multiplier.
   public static let minCameraSpeed: Float = 0.25
   /// Default camera speed multiplier.
   public static let defaultCameraSpeed: Float = 1.0
   /// Maximum allowed camera speed multiplier.
   public static let maxCameraSpeed: Float = 2.5
   /// Canonical bundle identifier used for `ScreenSaverDefaults`.
   public static let moduleIdentifier = "com.koftwentytwo.vigilia.saver"

   /// Selected hardware color theme.
   public var paletteId: MetropolisPaletteID
   /// Selected HUD telemetry density preset.
   public var hudDensity: HudDensityPreset
   /// Enables floating 3D hero building telemetry callouts.
   public var showBuildingCallouts: Bool
   /// Enables the per-display top-right live FPS and EDR/SDR counter.
   public var showFpsCounter: Bool
   /// Enables the bright cloud-veiled Internet Moon and skyward optical uplink wisps.
   public var showInternetMoon: Bool
   /// Enables Public/Redacted Mode (hides hostnames, project names, and code details).
   public var redactedMode: Bool
   /// Multi-monitor camera assignment policy.
   public var multiMonitorMode: MultiMonitorMode
   /// Base URL for the local Vigilia telemetry daemon.
   public var daemonUrl: String
   /// Target refresh rate (`60` for Native Refresh / VSync or `30` for Eco mode).
   public var targetFps: Int
   /// Enables synthetic fleet Demo Mode preview without requiring a live daemon.
   public var demoMode: Bool
   /// Selected camera fly-around trajectory style (including Apple TV Aerial flyover presets).
   public var cameraMode: MetropolisCameraMode
   /// Camera motion speed multiplier in `[0.25, 2.5]`.
   public var cameraSpeed: Float

   /// Creates a `VigiliaSettings` configuration with validated values.
   public init(
      paletteId: MetropolisPaletteID = .gibsonCobalt,
      hudDensity: HudDensityPreset = .missionControl,
      showBuildingCallouts: Bool = true,
      showFpsCounter: Bool = false,
      showInternetMoon: Bool = true,
      redactedMode: Bool = false,
      multiMonitorMode: MultiMonitorMode = .roleAware,
      daemonUrl: String = VigiliaSettings.defaultDaemonURL,
      targetFps: Int = VigiliaSettings.standardFps,
      demoMode: Bool = false,
      cameraMode: MetropolisCameraMode = .flythrough,
      cameraSpeed: Float = VigiliaSettings.defaultCameraSpeed
   ) {
      self.paletteId = paletteId
      self.hudDensity = hudDensity
      self.showBuildingCallouts = showBuildingCallouts
      self.showFpsCounter = showFpsCounter
      self.showInternetMoon = showInternetMoon
      self.redactedMode = redactedMode
      self.multiMonitorMode = multiMonitorMode
      self.daemonUrl = Self.sanitizedDaemonURL(daemonUrl)
      self.targetFps = Self.sanitizedTargetFps(targetFps)
      self.demoMode = demoMode
      self.cameraMode = cameraMode
      self.cameraSpeed = Self.sanitizedCameraSpeed(cameraSpeed)
   }

   /// Clamps a user-configured camera speed multiplier into `[0.25, 2.5]`.
   public static func sanitizedCameraSpeed(_ raw: Float) -> Float {
      guard raw.isFinite, raw > 0.0 else {
         return Self.defaultCameraSpeed
      }
      return min(Self.maxCameraSpeed, max(Self.minCameraSpeed, raw))
   }

   /// Normalizes and validates a user-entered daemon URL.
   public static func sanitizedDaemonURL(_ raw: String) -> String {
      let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !trimmed.isEmpty,
         let parsed = URL(string: trimmed),
         let scheme = parsed.scheme?.lowercased(),
         (scheme == "http" || scheme == "https"),
         parsed.host != nil
      else {
         return Self.defaultDaemonURL
      }
      if trimmed.hasSuffix("/") {
         return String(trimmed.dropLast())
      }
      return trimmed
   }

   /// Clamps target FPS to either Eco (30) or Standard (60).
   public static func sanitizedTargetFps(_ fps: Int) -> Int {
      fps <= Self.ecoFps ? Self.ecoFps : Self.standardFps
   }

   /// Resolves the SSE stream endpoint URL for this configuration.
   public func streamURL() -> URL? {
      let base = Self.sanitizedDaemonURL(daemonUrl)
      let suffix = redactedMode ? "/v1/stream?redacted=1" : "/v1/stream"
      return URL(string: base + suffix)
   }
}

/// Thread-safe persistence adapter backed by `UserDefaults` or `ScreenSaverDefaults`.
public struct VigiliaSettingsStore: Sendable {
   /// Storage keys used when serializing `VigiliaSettings` fields into `UserDefaults`.
   private enum Keys {
      static let paletteId = "vigilia.paletteId"
      static let hudDensity = "vigilia.hudDensity"
      static let showBuildingCallouts = "vigilia.showBuildingCallouts"
      static let showFpsCounter = "vigilia.showFpsCounter"
      static let showInternetMoon = "vigilia.showInternetMoon"
      static let redactedMode = "vigilia.redactedMode"
      static let multiMonitorMode = "vigilia.multiMonitorMode"
      static let daemonUrl = "vigilia.daemonUrl"
      static let targetFps = "vigilia.targetFps"
      static let demoMode = "vigilia.demoMode"
      static let cameraMode = "vigilia.cameraMode"
      static let cameraSpeed = "vigilia.cameraSpeed"
   }

   private let suiteName: String?

   /// Creates a store using an optional `UserDefaults` suite name.
   public init(suiteName: String? = nil) {
      self.suiteName = suiteName
   }

   /// Loads persisted `VigiliaSettings` from the provided `UserDefaults` instance (or the configured suite).
   public func load(from defaults: UserDefaults? = nil) -> VigiliaSettings {
      let store = defaults ?? resolvedDefaults()
      let paletteRaw = store.string(forKey: Keys.paletteId) ?? MetropolisPaletteID.gibsonCobalt.rawValue
      let palette = MetropolisPaletteID(rawValue: paletteRaw) ?? .gibsonCobalt
      let densityRaw = store.string(forKey: Keys.hudDensity) ?? HudDensityPreset.missionControl.rawValue
      let hudDensity = HudDensityPreset(rawValue: densityRaw) ?? .missionControl
      let showCallouts = store.object(forKey: Keys.showBuildingCallouts) as? Bool ?? true
      let showFps = store.object(forKey: Keys.showFpsCounter) as? Bool ?? false
      let showMoon = store.object(forKey: Keys.showInternetMoon) as? Bool ?? true
      let redacted = store.bool(forKey: Keys.redactedMode)
      let monitorRaw = store.string(forKey: Keys.multiMonitorMode) ?? MultiMonitorMode.roleAware.rawValue
      let monitorMode = MultiMonitorMode(rawValue: monitorRaw) ?? .roleAware
      let daemonUrl = store.string(forKey: Keys.daemonUrl) ?? VigiliaSettings.defaultDaemonURL
      let storedFps = store.object(forKey: Keys.targetFps) as? Int ?? VigiliaSettings.standardFps
      let demoMode = store.bool(forKey: Keys.demoMode)
      let cameraRaw = store.string(forKey: Keys.cameraMode) ?? MetropolisCameraMode.flythrough.rawValue
      let cameraMode = MetropolisCameraMode(rawValue: cameraRaw) ?? .flythrough
      let storedSpeed = (store.object(forKey: Keys.cameraSpeed) as? NSNumber)?.floatValue ?? VigiliaSettings.defaultCameraSpeed

      return VigiliaSettings(
         paletteId: palette,
         hudDensity: hudDensity,
         showBuildingCallouts: showCallouts,
         showFpsCounter: showFps,
         showInternetMoon: showMoon,
         redactedMode: redacted,
         multiMonitorMode: monitorMode,
         daemonUrl: daemonUrl,
         targetFps: storedFps,
         demoMode: demoMode,
         cameraMode: cameraMode,
         cameraSpeed: storedSpeed
      )
   }

   /// Persists `VigiliaSettings` to the provided `UserDefaults` instance (or the configured suite).
   public func save(_ settings: VigiliaSettings, to defaults: UserDefaults? = nil) {
      let store = defaults ?? resolvedDefaults()
      store.set(settings.paletteId.rawValue, forKey: Keys.paletteId)
      store.set(settings.hudDensity.rawValue, forKey: Keys.hudDensity)
      store.set(settings.showBuildingCallouts, forKey: Keys.showBuildingCallouts)
      store.set(settings.showFpsCounter, forKey: Keys.showFpsCounter)
      store.set(settings.showInternetMoon, forKey: Keys.showInternetMoon)
      store.set(settings.redactedMode, forKey: Keys.redactedMode)
      store.set(settings.multiMonitorMode.rawValue, forKey: Keys.multiMonitorMode)
      store.set(VigiliaSettings.sanitizedDaemonURL(settings.daemonUrl), forKey: Keys.daemonUrl)
      store.set(VigiliaSettings.sanitizedTargetFps(settings.targetFps), forKey: Keys.targetFps)
      store.set(settings.demoMode, forKey: Keys.demoMode)
      store.set(settings.cameraMode.rawValue, forKey: Keys.cameraMode)
      store.set(VigiliaSettings.sanitizedCameraSpeed(settings.cameraSpeed), forKey: Keys.cameraSpeed)
      store.synchronize()
   }

   /// Resolves the configured `UserDefaults` suite, falling back to `UserDefaults.standard` when unavailable.
   private func resolvedDefaults() -> UserDefaults {
      if let suiteName, let suite = UserDefaults(suiteName: suiteName) {
         return suite
      }
      return UserDefaults.standard
   }
}

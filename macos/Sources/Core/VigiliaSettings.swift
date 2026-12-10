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

/// Persisted user configuration exposing all 6 Vigilia screen saver controls.
public struct VigiliaSettings: Codable, Sendable, Equatable {
   /// Default local Vigilia daemon base URL.
   public static let defaultDaemonURL = "http://127.0.0.1:19773"
   /// Standard smooth frame rate.
   public static let standardFps = 60
   /// Eco / laptop battery-saving frame rate.
   public static let ecoFps = 30
   /// Canonical bundle identifier used for `ScreenSaverDefaults`.
   public static let moduleIdentifier = "com.koftwentytwo.vigilia.saver"

   /// Selected hardware color theme.
   public var paletteId: MetropolisPaletteID
   /// Enables Public/Redacted Mode (hides hostnames, project names, and code details).
   public var redactedMode: Bool
   /// Multi-monitor camera assignment policy.
   public var multiMonitorMode: MultiMonitorMode
   /// Base URL for the local Vigilia telemetry daemon.
   public var daemonUrl: String
   /// Target refresh rate (`60` for smooth or `30` for Eco mode).
   public var targetFps: Int
   /// Enables synthetic fleet Demo Mode preview without requiring a live daemon.
   public var demoMode: Bool

   /// Creates a `VigiliaSettings` configuration with validated values.
   public init(
      paletteId: MetropolisPaletteID = .gibsonCobalt,
      redactedMode: Bool = false,
      multiMonitorMode: MultiMonitorMode = .roleAware,
      daemonUrl: String = VigiliaSettings.defaultDaemonURL,
      targetFps: Int = VigiliaSettings.standardFps,
      demoMode: Bool = false
   ) {
      self.paletteId = paletteId
      self.redactedMode = redactedMode
      self.multiMonitorMode = multiMonitorMode
      self.daemonUrl = Self.sanitizedDaemonURL(daemonUrl)
      self.targetFps = Self.sanitizedTargetFps(targetFps)
      self.demoMode = demoMode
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
      static let redactedMode = "vigilia.redactedMode"
      static let multiMonitorMode = "vigilia.multiMonitorMode"
      static let daemonUrl = "vigilia.daemonUrl"
      static let targetFps = "vigilia.targetFps"
      static let demoMode = "vigilia.demoMode"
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
      let redacted = store.bool(forKey: Keys.redactedMode)
      let monitorRaw = store.string(forKey: Keys.multiMonitorMode) ?? MultiMonitorMode.roleAware.rawValue
      let monitorMode = MultiMonitorMode(rawValue: monitorRaw) ?? .roleAware
      let daemonUrl = store.string(forKey: Keys.daemonUrl) ?? VigiliaSettings.defaultDaemonURL
      let storedFps = store.object(forKey: Keys.targetFps) as? Int ?? VigiliaSettings.standardFps
      let demoMode = store.bool(forKey: Keys.demoMode)

      return VigiliaSettings(
         paletteId: palette,
         redactedMode: redacted,
         multiMonitorMode: monitorMode,
         daemonUrl: daemonUrl,
         targetFps: storedFps,
         demoMode: demoMode
      )
   }

   /// Persists `VigiliaSettings` to the provided `UserDefaults` instance (or the configured suite).
   public func save(_ settings: VigiliaSettings, to defaults: UserDefaults? = nil) {
      let store = defaults ?? resolvedDefaults()
      store.set(settings.paletteId.rawValue, forKey: Keys.paletteId)
      store.set(settings.redactedMode, forKey: Keys.redactedMode)
      store.set(settings.multiMonitorMode.rawValue, forKey: Keys.multiMonitorMode)
      store.set(VigiliaSettings.sanitizedDaemonURL(settings.daemonUrl), forKey: Keys.daemonUrl)
      store.set(VigiliaSettings.sanitizedTargetFps(settings.targetFps), forKey: Keys.targetFps)
      store.set(settings.demoMode, forKey: Keys.demoMode)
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

import Foundation
import simd

/// Canonical Vigilia hardware palette identifiers matching `/protocol/palettes.json`.
public enum MetropolisPaletteID: String, CaseIterable, Codable, Sendable, Equatable {
   /// Deep pitch-obsidian with electric cyan, emerald, and molten crimson.
   case gibsonCobalt = "gibson-cobalt"
   /// IBM System/360 dark emerald phosphor with cyan secondary accents.
   case s360Emerald = "s360-emerald"
   /// IBM 3279 amber CRT phosphor with warm gold and molten red alerts.
   case amberCRT = "amber-crt"

   /// Human-readable display title shown in the Configure Sheet and HUD.
   public var displayName: String {
      switch self {
      case .gibsonCobalt:
         return "IBM Cobalt"
      case .s360Emerald:
         return "S/360 Green"
      case .amberCRT:
         return "3279 Amber"
      }
   }

   /// Cycles to the next palette in canonical order.
   public var next: MetropolisPaletteID {
      let all = Self.allCases
      guard let currentIndex = all.firstIndex(of: self) else {
         return .gibsonCobalt
      }
      return all[(currentIndex + 1) % all.count]
   }
}

/// RGBA sRGB color tuple for CoreGraphics / AppKit HUD rendering and swatches.
public struct PaletteRGBA: Sendable, Equatable {
   /// Red channel in `[0, 1]`.
   public let red: Double
   /// Green channel in `[0, 1]`.
   public let green: Double
   /// Blue channel in `[0, 1]`.
   public let blue: Double
   /// Alpha channel in `[0, 1]`.
   public let alpha: Double

   /// Creates a `PaletteRGBA` value.
   public init(red: Double, green: Double, blue: Double, alpha: Double = 1.0) {
      self.red = red
      self.green = green
      self.blue = blue
      self.alpha = alpha
   }

   /// Returns a luminance-scaled copy while preserving alpha.
   public func scaledRGB(by factor: Double) -> PaletteRGBA {
      PaletteRGBA(
         red: min(1.0, max(0.0, red * factor)),
         green: min(1.0, max(0.0, green * factor)),
         blue: min(1.0, max(0.0, blue * factor)),
         alpha: alpha
      )
   }
}

/// Complete linear-HDR 3D palette and sRGB HUD color specification for the Metropolis renderer.
public struct MetropolisPalette: Sendable, Equatable {
   /// Shared HUD alpha channel presets applied consistently across all hardware palettes.
   private enum HudAlpha {
      static let primary: Double = 0.96
      static let accent: Double = 0.95
      static let crimson: Double = 0.98
      static let offline: Double = 0.85
      static let code: Double = 0.26
      static let line: Double = 0.46
   }

   /// Global luminance multiplier applied in Night Watch mode (matches `/protocol/palettes.json`).
   public static let nightWatchLuminanceMultiplier: Float = 0.55
   /// Interval in seconds between OLED pixel-drift phases.
   public static let oledShiftIntervalSeconds: Double = 60.0
   /// Maximum pixel offset applied by OLED pixel-drift protection.
   public static let oledShiftMaxPixels: Float = 6.0

   /// Palette identifier.
   public let id: MetropolisPaletteID
   /// Human-readable palette name.
   public let name: String
   /// Deep pitch-obsidian sky zenith color.
   public let skyZenith: SIMD3<Float>
   /// Moody horizon mist color.
   public let skyHorizon: SIMD3<Float>
   /// Atmospheric valley distance fog color.
   public let fogColor: SIMD3<Float>
   /// Volumetric diagonal god-ray tint.
   public let godRayColor: SIMD3<Float>
   /// Primary hardware accent (Workstation & primary lanes).
   public let primary: SIMD3<Float>
   /// Crisp ice/phosphor highlight white.
   public let bright: SIMD3<Float>
   /// Secondary active accent (Grogu & emerald/cyan lanes).
   public let secondary: SIMD3<Float>
   /// Warm amber gateway/traffic accent.
   public let amber: SIMD3<Float>
   /// Molten bottleneck crimson accent (Dark Horse shockwaves & congestion).
   public let crimson: SIMD3<Float>
   /// Dark brushed obsidian-gunmetal architecture albedo.
   public let metalBase: SIMD3<Float>
   /// Pitch wet-obsidian PCB floor base albedo.
   public let floorBase: SIMD3<Float>
   /// Primary HUD text color.
   public let hudPrimary: PaletteRGBA
   /// Accent HUD label color.
   public let hudAccent: PaletteRGBA
   /// Secondary HUD metric color.
   public let hudSecondary: PaletteRGBA
   /// Amber HUD warning/gateway color.
   public let hudAmber: PaletteRGBA
   /// Crimson HUD bottleneck color.
   public let hudCrimson: PaletteRGBA
   /// Offline ghost beacon label color.
   public let hudOffline: PaletteRGBA
   /// Ethereal floating T3 Code sky text color.
   public let hudCode: PaletteRGBA
   /// Hairline leader stroke color.
   public let hudLine: PaletteRGBA
   /// Swatch accent preview color for Configure Sheet UI.
   public let swatchAccent: PaletteRGBA
   /// Swatch background preview color for Configure Sheet UI.
   public let swatchBackground: PaletteRGBA

   /// Creates a `MetropolisPalette` specifying all linear-HDR 3D scene tints and sRGB HUD colors.
   public init(
      id: MetropolisPaletteID,
      name: String,
      skyZenith: SIMD3<Float>,
      skyHorizon: SIMD3<Float>,
      fogColor: SIMD3<Float>,
      godRayColor: SIMD3<Float>,
      primary: SIMD3<Float>,
      bright: SIMD3<Float>,
      secondary: SIMD3<Float>,
      amber: SIMD3<Float>,
      crimson: SIMD3<Float>,
      metalBase: SIMD3<Float>,
      floorBase: SIMD3<Float>,
      hudPrimary: PaletteRGBA,
      hudAccent: PaletteRGBA,
      hudSecondary: PaletteRGBA,
      hudAmber: PaletteRGBA,
      hudCrimson: PaletteRGBA,
      hudOffline: PaletteRGBA,
      hudCode: PaletteRGBA,
      hudLine: PaletteRGBA,
      swatchAccent: PaletteRGBA,
      swatchBackground: PaletteRGBA
   ) {
      self.id = id
      self.name = name
      self.skyZenith = skyZenith
      self.skyHorizon = skyHorizon
      self.fogColor = fogColor
      self.godRayColor = godRayColor
      self.primary = primary
      self.bright = bright
      self.secondary = secondary
      self.amber = amber
      self.crimson = crimson
      self.metalBase = metalBase
      self.floorBase = floorBase
      self.hudPrimary = hudPrimary
      self.hudAccent = hudAccent
      self.hudSecondary = hudSecondary
      self.hudAmber = hudAmber
      self.hudCrimson = hudCrimson
      self.hudOffline = hudOffline
      self.hudCode = hudCode
      self.hudLine = hudLine
      self.swatchAccent = swatchAccent
      self.swatchBackground = swatchBackground
   }

   /// Looks up the canonical palette for the given identifier.
   public static func palette(for id: MetropolisPaletteID) -> MetropolisPalette {
      switch id {
      case .gibsonCobalt:
         return Self.gibsonCobalt
      case .s360Emerald:
         return Self.s360Emerald
      case .amberCRT:
         return Self.amberCRT
      }
   }

   /// Returns a Night Watch dimmed variant when `isNightWatch` is true, using the canonical `0.55x` luminance scale.
   public func appliedForNightWatch(_ isNightWatch: Bool) -> MetropolisPalette {
      guard isNightWatch else {
         return self
      }
      let scale = Self.nightWatchLuminanceMultiplier
      let hudScale = Double(Self.nightWatchLuminanceMultiplier)
      return MetropolisPalette(
         id: id,
         name: name,
         skyZenith: skyZenith * scale,
         skyHorizon: skyHorizon * scale,
         fogColor: fogColor * scale,
         godRayColor: godRayColor * scale,
         primary: primary * scale,
         bright: bright * scale,
         secondary: secondary * scale,
         amber: amber * scale,
         crimson: crimson * scale,
         metalBase: metalBase * scale,
         floorBase: floorBase * scale,
         hudPrimary: hudPrimary.scaledRGB(by: hudScale),
         hudAccent: hudAccent.scaledRGB(by: hudScale),
         hudSecondary: hudSecondary.scaledRGB(by: hudScale),
         hudAmber: hudAmber.scaledRGB(by: hudScale),
         hudCrimson: hudCrimson.scaledRGB(by: hudScale),
         hudOffline: hudOffline.scaledRGB(by: hudScale),
         hudCode: hudCode.scaledRGB(by: hudScale),
         hudLine: hudLine.scaledRGB(by: hudScale),
         swatchAccent: swatchAccent,
         swatchBackground: swatchBackground
      )
   }

   /// IBM Cobalt (`gibson-cobalt`) palette matching v2 Grand Mainframe Metropolis.
   public static let gibsonCobalt = MetropolisPalette(
      id: .gibsonCobalt,
      name: "IBM Cobalt",
      skyZenith: SIMD3<Float>(0.003, 0.006, 0.013),
      skyHorizon: SIMD3<Float>(0.015, 0.030, 0.048),
      fogColor: SIMD3<Float>(0.008, 0.017, 0.030),
      godRayColor: SIMD3<Float>(0.34, 0.54, 0.70),
      primary: SIMD3<Float>(0.04, 0.78, 1.00),
      bright: SIMD3<Float>(0.58, 0.90, 1.00),
      secondary: SIMD3<Float>(0.02, 0.96, 0.40),
      amber: SIMD3<Float>(1.00, 0.52, 0.04),
      crimson: SIMD3<Float>(1.00, 0.07, 0.02),
      metalBase: SIMD3<Float>(0.013, 0.018, 0.026),
      floorBase: SIMD3<Float>(0.004, 0.007, 0.012),
      hudPrimary: PaletteRGBA(red: 0.875, green: 0.961, blue: 1.000, alpha: HudAlpha.primary),
      hudAccent: PaletteRGBA(red: 0.220, green: 0.847, blue: 1.000, alpha: HudAlpha.accent),
      hudSecondary: PaletteRGBA(red: 0.133, green: 0.961, blue: 0.541, alpha: HudAlpha.accent),
      hudAmber: PaletteRGBA(red: 1.000, green: 0.682, blue: 0.157, alpha: HudAlpha.accent),
      hudCrimson: PaletteRGBA(red: 1.000, green: 0.235, blue: 0.141, alpha: HudAlpha.crimson),
      hudOffline: PaletteRGBA(red: 1.000, green: 0.337, blue: 0.282, alpha: HudAlpha.offline),
      hudCode: PaletteRGBA(red: 0.647, green: 0.831, blue: 0.925, alpha: HudAlpha.code),
      hudLine: PaletteRGBA(red: 0.431, green: 0.765, blue: 0.922, alpha: HudAlpha.line),
      swatchAccent: PaletteRGBA(red: 0.118, green: 0.565, blue: 1.000, alpha: 1.0),
      swatchBackground: PaletteRGBA(red: 0.012, green: 0.024, blue: 0.047, alpha: 1.0)
   )

   /// S/360 Green (`s360-emerald`) palette.
   public static let s360Emerald = MetropolisPalette(
      id: .s360Emerald,
      name: "S/360 Green",
      skyZenith: SIMD3<Float>(0.003, 0.009, 0.008),
      skyHorizon: SIMD3<Float>(0.012, 0.036, 0.026),
      fogColor: SIMD3<Float>(0.006, 0.020, 0.014),
      godRayColor: SIMD3<Float>(0.24, 0.68, 0.46),
      primary: SIMD3<Float>(0.04, 0.94, 0.42),
      bright: SIMD3<Float>(0.62, 1.00, 0.80),
      secondary: SIMD3<Float>(0.06, 0.84, 1.00),
      amber: SIMD3<Float>(1.00, 0.56, 0.06),
      crimson: SIMD3<Float>(1.00, 0.08, 0.03),
      metalBase: SIMD3<Float>(0.012, 0.020, 0.016),
      floorBase: SIMD3<Float>(0.003, 0.008, 0.006),
      hudPrimary: PaletteRGBA(red: 0.847, green: 1.000, blue: 0.910, alpha: HudAlpha.primary),
      hudAccent: PaletteRGBA(red: 0.204, green: 1.000, blue: 0.580, alpha: HudAlpha.accent),
      hudSecondary: PaletteRGBA(red: 0.157, green: 0.894, blue: 1.000, alpha: HudAlpha.accent),
      hudAmber: PaletteRGBA(red: 1.000, green: 0.706, blue: 0.188, alpha: HudAlpha.accent),
      hudCrimson: PaletteRGBA(red: 1.000, green: 0.251, blue: 0.157, alpha: HudAlpha.crimson),
      hudOffline: PaletteRGBA(red: 1.000, green: 0.345, blue: 0.286, alpha: HudAlpha.offline),
      hudCode: PaletteRGBA(red: 0.569, green: 0.910, blue: 0.725, alpha: HudAlpha.code),
      hudLine: PaletteRGBA(red: 0.322, green: 0.902, blue: 0.596, alpha: HudAlpha.line),
      swatchAccent: PaletteRGBA(red: 0.000, green: 0.902, blue: 0.463, alpha: 1.0),
      swatchBackground: PaletteRGBA(red: 0.008, green: 0.031, blue: 0.020, alpha: 1.0)
   )

   /// 3279 Amber (`amber-crt`) palette.
   public static let amberCRT = MetropolisPalette(
      id: .amberCRT,
      name: "3279 Amber",
      skyZenith: SIMD3<Float>(0.008, 0.004, 0.002),
      skyHorizon: SIMD3<Float>(0.032, 0.016, 0.007),
      fogColor: SIMD3<Float>(0.016, 0.008, 0.003),
      godRayColor: SIMD3<Float>(0.78, 0.48, 0.18),
      primary: SIMD3<Float>(1.00, 0.54, 0.05),
      bright: SIMD3<Float>(1.00, 0.82, 0.45),
      secondary: SIMD3<Float>(1.00, 0.30, 0.04),
      amber: SIMD3<Float>(1.00, 0.72, 0.14),
      crimson: SIMD3<Float>(1.00, 0.07, 0.02),
      metalBase: SIMD3<Float>(0.020, 0.014, 0.009),
      floorBase: SIMD3<Float>(0.008, 0.005, 0.003),
      hudPrimary: PaletteRGBA(red: 1.000, green: 0.925, blue: 0.816, alpha: HudAlpha.primary),
      hudAccent: PaletteRGBA(red: 1.000, green: 0.659, blue: 0.204, alpha: HudAlpha.accent),
      hudSecondary: PaletteRGBA(red: 1.000, green: 0.439, blue: 0.141, alpha: HudAlpha.accent),
      hudAmber: PaletteRGBA(red: 1.000, green: 0.816, blue: 0.314, alpha: HudAlpha.accent),
      hudCrimson: PaletteRGBA(red: 1.000, green: 0.188, blue: 0.094, alpha: HudAlpha.crimson),
      hudOffline: PaletteRGBA(red: 1.000, green: 0.314, blue: 0.251, alpha: HudAlpha.offline),
      hudCode: PaletteRGBA(red: 0.949, green: 0.769, blue: 0.518, alpha: HudAlpha.code),
      hudLine: PaletteRGBA(red: 1.000, green: 0.675, blue: 0.243, alpha: HudAlpha.line),
      swatchAccent: PaletteRGBA(red: 1.000, green: 0.690, blue: 0.000, alpha: 1.0),
      swatchBackground: PaletteRGBA(red: 0.031, green: 0.020, blue: 0.008, alpha: 1.0)
   )
}

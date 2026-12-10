import CoreGraphics
import Foundation
import simd

/// Camera choreography presets matching the approved v2 Grand Mainframe Metropolis.
public enum MetropolisCameraMode: String, CaseIterable, Codable, Sendable, Equatable {
   /// 64-second cinematic loop: Grand Aerial Vista -> East Sweep -> Wet PCB Canyon Dive -> Dark Horse Climb.
   case flythrough
   /// Continuous high-altitude orbital vista showing all 5 hero citadels (ideal for secondary monitors).
   case aerial
   /// Low-altitude wet PCB canyon corridor cruise.
   case canyon

   /// Human-readable display title.
   public var displayName: String {
      switch self {
      case .flythrough:
         return "Cinematic Flythrough"
      case .aerial:
         return "Grand Aerial Orbit"
      case .canyon:
         return "Wet PCB Canyon Dive"
      }
   }
}

/// Display rectangle in top-down canvas coordinates (points or pixels).
public struct DisplayRect: Sendable, Equatable {
   /// Left edge coordinate.
   public let x: Float
   /// Top edge coordinate (increases downward).
   public let y: Float
   /// Display width.
   public let width: Float
   /// Display height.
   public let height: Float

   /// Creates a `DisplayRect`.
   public init(x: Float, y: Float, width: Float, height: Float) {
      self.x = x
      self.y = y
      self.width = width
      self.height = height
   }
}

/// Unified multi-monitor panoramic canvas descriptor mapping one physical monitor into the shared virtual desktop wall.
public struct DisplaySpanViewport: Sendable, Equatable {
   /// This display's top-left X relative to virtual canvas left edge (`>= 0`).
   public let screenX: Float
   /// This display's top-left Y relative to virtual canvas top edge (`>= 0`).
   public let screenY: Float
   /// This display's width.
   public let screenWidth: Float
   /// This display's height.
   public let screenHeight: Float
   /// Total spanning virtual canvas width across all displays.
   public let virtualWidth: Float
   /// Total spanning virtual canvas height across all displays.
   public let virtualHeight: Float
   /// Primary reference display width (used for consistent HUD typography and overlay sizing).
   public let referenceWidth: Float
   /// Primary reference display height (used for consistent FOV vertical density and HUD scale).
   public let referenceHeight: Float
   /// Safe roaming band left X inside virtual canvas.
   public let roamX: Float
   /// Safe roaming band top Y inside virtual canvas.
   public let roamY: Float
   /// Safe roaming band width inside virtual canvas.
   public let roamWidth: Float
   /// Safe roaming band height inside virtual canvas.
   public let roamHeight: Float
   /// Total active monitors in this span.
   public let monitorCount: Int

   /// True when this viewport participates in a multi-monitor panoramic wall.
   public var isMultiMonitor: Bool {
      monitorCount > 1
   }

   /// Virtual UV transform `(offsetX, offsetY, scaleX, scaleY)` for continuous vignette/CA across monitor bezels.
   public var virtualUvRect: SIMD4<Float> {
      let invW = 1.0 / max(1.0, virtualWidth)
      let invH = 1.0 / max(1.0, virtualHeight)
      return SIMD4<Float>(screenX * invW, screenY * invH, screenWidth * invW, screenHeight * invH)
   }

   /// Creates a `DisplaySpanViewport`.
   public init(
      screenX: Float,
      screenY: Float,
      screenWidth: Float,
      screenHeight: Float,
      virtualWidth: Float,
      virtualHeight: Float,
      referenceWidth: Float,
      referenceHeight: Float,
      roamX: Float,
      roamY: Float,
      roamWidth: Float,
      roamHeight: Float,
      monitorCount: Int
   ) {
      self.screenX = screenX
      self.screenY = screenY
      self.screenWidth = screenWidth
      self.screenHeight = screenHeight
      self.virtualWidth = virtualWidth
      self.virtualHeight = virtualHeight
      self.referenceWidth = referenceWidth
      self.referenceHeight = referenceHeight
      self.roamX = roamX
      self.roamY = roamY
      self.roamWidth = roamWidth
      self.roamHeight = roamHeight
      self.monitorCount = monitorCount
   }

   /// Constructs a single-display viewport.
   public static func singleScreen(width: Float, height: Float) -> DisplaySpanViewport {
      let safeW = max(16.0, width)
      let safeH = max(16.0, height)
      return DisplaySpanViewport(
         screenX: 0.0,
         screenY: 0.0,
         screenWidth: safeW,
         screenHeight: safeH,
         virtualWidth: safeW,
         virtualHeight: safeH,
         referenceWidth: safeW,
         referenceHeight: safeH,
         roamX: 0.0,
         roamY: 0.0,
         roamWidth: safeW,
         roamHeight: safeH,
         monitorCount: 1
      )
   }

   /// Constructs a unified top-down panoramic span from AppKit Y-up `CGRect` display frames (`NSScreen.frame`).
   public static func fromAppKitScreens(
      allFrames: [CGRect],
      primaryFrame: CGRect,
      currentFrame: CGRect
   ) -> DisplaySpanViewport {
      guard allFrames.count > 1 else {
         return .singleScreen(width: Float(currentFrame.width), height: Float(currentFrame.height))
      }

      var minX = currentFrame.minX
      var maxX = currentFrame.maxX
      var minY = currentFrame.minY
      var maxY = currentFrame.maxY
      for f in allFrames {
         minX = min(minX, f.minX)
         maxX = max(maxX, f.maxX)
         minY = min(minY, f.minY)
         maxY = max(maxY, f.maxY)
      }

      func toTopDown(_ frame: CGRect) -> DisplayRect {
         DisplayRect(
            x: Float(frame.minX - minX),
            y: Float(maxY - frame.maxY),
            width: Float(max(16.0, frame.width)),
            height: Float(max(16.0, frame.height))
         )
      }

      let topDownAll = allFrames.map(toTopDown)
      return fromTopDownScreens(
         screens: topDownAll,
         primaryScreen: toTopDown(primaryFrame),
         currentScreen: toTopDown(currentFrame)
      )
   }

   /// Constructs a unified panoramic span from top-down display rectangles.
   public static func fromTopDownScreens(
      screens: [DisplayRect],
      primaryScreen: DisplayRect,
      currentScreen: DisplayRect
   ) -> DisplaySpanViewport {
      guard screens.count > 1 else {
         return .singleScreen(width: currentScreen.width, height: currentScreen.height)
      }

      var minX = currentScreen.x
      var minY = currentScreen.y
      var maxX = currentScreen.x + max(16.0, currentScreen.width)
      var maxY = currentScreen.y + max(16.0, currentScreen.height)
      for s in screens {
         minX = min(minX, s.x)
         minY = min(minY, s.y)
         maxX = max(maxX, s.x + max(16.0, s.width))
         maxY = max(maxY, s.y + max(16.0, s.height))
      }

      let virtualW = max(16.0, maxX - minX)
      let virtualH = max(16.0, maxY - minY)
      let refW = max(16.0, primaryScreen.width)
      let refH = max(16.0, primaryScreen.height)
      let primaryRelX = primaryScreen.x - minX
      let primaryRelY = primaryScreen.y - minY

      let roamX: Float
      let roamY: Float
      let roamW: Float
      let roamH: Float
      if virtualH > refH * 1.6 && virtualW <= refW * 1.25 {
         roamX = primaryRelX
         roamY = 0.0
         roamW = refW
         roamH = virtualH
      } else {
         var sharedTop: Float = 0.0
         var sharedBottom: Float = virtualH
         var minScreenH: Float = .greatestFiniteMagnitude
         for s in screens {
            let relTop = s.y - minY
            let relH = max(16.0, s.height)
            sharedTop = max(sharedTop, relTop)
            sharedBottom = min(sharedBottom, relTop + relH)
            minScreenH = min(minScreenH, relH)
         }
         let sharedH = sharedBottom - sharedTop
         if sharedH >= minScreenH * 0.60 {
            roamX = 0.0
            roamY = sharedTop
            roamW = virtualW
            roamH = sharedH
         } else {
            roamX = 0.0
            roamY = primaryRelY
            roamW = virtualW
            roamH = refH
         }
      }

      return DisplaySpanViewport(
         screenX: currentScreen.x - minX,
         screenY: currentScreen.y - minY,
         screenWidth: max(16.0, currentScreen.width),
         screenHeight: max(16.0, currentScreen.height),
         virtualWidth: virtualW,
         virtualHeight: virtualH,
         referenceWidth: refW,
         referenceHeight: refH,
         roamX: roamX,
         roamY: roamY,
         roamWidth: roamW,
         roamHeight: roamH,
         monitorCount: screens.count
      )
   }
}

/// Camera eye, target, and vertical field-of-view computed for a frame.
public struct CameraPose: Sendable, Equatable {
   /// World-space camera eye position.
   public let eye: SIMD3<Float>
   /// World-space camera look-at target.
   public let target: SIMD3<Float>
   /// Vertical field of view in degrees.
   public let fovDegrees: Float

   /// Creates a `CameraPose`.
   public init(eye: SIMD3<Float>, target: SIMD3<Float>, fovDegrees: Float) {
      self.eye = eye
      self.target = target
      self.fovDegrees = fovDegrees
   }
}

/// Projected 2D screen-space coordinate (top-left origin, in points or pixels matching `viewportSize`).
public struct ProjectedScreenPoint: Sendable, Equatable {
   /// Horizontal screen coordinate.
   public let x: Float
   /// Vertical screen coordinate (0 at top edge).
   public let y: Float
   /// Clip-space depth (`w`).
   public let depth: Float
   /// Normalized device Z in `[0, 1]` for Metal.
   public let ndcZ: Float

   /// Creates a `ProjectedScreenPoint`.
   public init(x: Float, y: Float, depth: Float, ndcZ: Float) {
      self.x = x
      self.y = y
      self.depth = depth
      self.ndcZ = ndcZ
   }
}

/// Visual tone category for a hero citadel callout.
public enum HeroCitadelTone: String, Sendable, Equatable {
   /// Primary flagship ice-cyan tone (Workstation / local node).
   case accent
   /// Molten bottleneck crimson tone (Dark Horse / >85% overloaded peer).
   case crimson
   /// Active emerald-cyan tone (Grogu / healthy peer).
   case secondary
   /// Warm amber gateway tone (Lore / secondary compute hub).
   case amber
   /// Unlit ghost lattice offline tower with pulsing red aviation beacon (Darth / offline peer).
   case offline
}

/// Hero citadel placement bound dynamically to live `NodeTelemetry`.
public struct HeroCitadelBinding: Sendable, Equatable {
   /// Architectural slot index (`0..4`).
   public let slotIndex: Int
   /// Shader role identifier (`1.0` Workstation .. `5.0` Darth lattice).
   public let shaderRole: Float
   /// World-space base position of the citadel.
   public let position: SIMD3<Float>
   /// Structural tower height.
   public let height: Float
   /// Top of spire/antenna used for 3D callout projection.
   public let spireTop: Float
   /// Hardware-scaled horizontal footprint radius.
   public let radius: Float
   /// Display title (already respecting redaction).
   public let displayName: String
   /// Formatted single-line metrics summary.
   public let metricsSummary: String
   /// Visual accent tone for callouts & lighting.
   public let tone: HeroCitadelTone
   /// Normalized hardware load in `[0, 1]`.
   public let normalizedLoad: Float
   /// True ONLY when this node is genuinely offline (`status == .offline`), rendered as a 3D steel lattice + red beacon.
   public let isOffline: Bool
   /// True when this node is linked without live telemetry (`status == .t3LinkedNoTelemetry`), rendered as a full dark-glass skyscraper in calm standby lighting.
   public let isStandby: Bool
   /// True when this node exceeds the 85% bottleneck load threshold.
   public let isBottlenecked: Bool

   /// Creates a `HeroCitadelBinding`.
   public init(
      slotIndex: Int,
      shaderRole: Float,
      position: SIMD3<Float>,
      height: Float,
      spireTop: Float,
      radius: Float = 9.5,
      displayName: String,
      metricsSummary: String,
      tone: HeroCitadelTone,
      normalizedLoad: Float,
      isOffline: Bool,
      isStandby: Bool = false,
      isBottlenecked: Bool
   ) {
      self.slotIndex = slotIndex
      self.shaderRole = shaderRole
      self.position = position
      self.height = height
      self.spireTop = spireTop
      self.radius = radius
      self.displayName = displayName
      self.metricsSummary = metricsSummary
      self.tone = tone
      self.normalizedLoad = normalizedLoad
      self.isOffline = isOffline
      self.isStandby = isStandby
      self.isBottlenecked = isBottlenecked
   }
}

/// Packed 48-byte city architecture vertex (layout-identical to `CityVertexData` in `ShaderTypes.h`).
public struct CityVertex: Sendable, Equatable {
   /// `xyz` = world position, `w` = deterministic building ID.
   public var positionAndBldId: SIMD4<Float>
   /// `xyz` = surface normal, `w` = hero role (`0` city, `1..5` hero citadels).
   public var normalAndRole: SIMD4<Float>
   /// `xy` = architectural UV, `z` = total tower height, `w` = part type (`0` wall, `1` roof/trim, `2` spire, `3` glow-fin, `4` steel-lattice).
   public var uvAndTowerMeta: SIMD4<Float>

   /// Creates a `CityVertex`.
   public init(
      position: SIMD3<Float>,
      buildingId: Float,
      normal: SIMD3<Float>,
      role: Float,
      uv: SIMD2<Float>,
      towerHeight: Float,
      partType: Float
   ) {
      self.positionAndBldId = SIMD4<Float>(position.x, position.y, position.z, buildingId)
      self.normalAndRole = SIMD4<Float>(normal.x, normal.y, normal.z, role)
      self.uvAndTowerMeta = SIMD4<Float>(uv.x, uv.y, towerHeight, partType)
   }
}

/// Packed 48-byte highway/conduit ribbon vertex (layout-identical to `HighwayRibbonVertexData` in `ShaderTypes.h`).
public struct HighwayRibbonVertex: Sendable, Equatable {
   /// `xyz` = world position, `w` = normalized route coordinate `u` in `[0, 1]`.
   public var positionAndRouteU: SIMD4<Float>
   /// `x` = across ribbon `[0, 1]`, `y` = world arc length, `z` = lane palette type (`0, 1, 2`), `w` = congested flag (`0` or `1`).
   public var uvAndLaneMeta: SIMD4<Float>
   /// `x` = conduit flag (`0` viaduct, `1` aerial parabolic conduit), `yzw` = reserved.
   public var conduitFlags: SIMD4<Float>

   /// Creates a `HighwayRibbonVertex`.
   public init(
      position: SIMD3<Float>,
      routeU: Float,
      uvAcross: Float,
      arcLength: Float,
      laneType: Float,
      congested: Float,
      isConduit: Float,
      tubeNormal: SIMD3<Float> = SIMD3<Float>(0.0, 1.0, 0.0)
   ) {
      self.positionAndRouteU = SIMD4<Float>(position.x, position.y, position.z, routeU)
      self.uvAndLaneMeta = SIMD4<Float>(uvAcross, arcLength, laneType, congested)
      self.conduitFlags = SIMD4<Float>(isConduit, tubeNormal.x, tubeNormal.y, tubeNormal.z)
   }
}

/// Packed 48-byte per-instance packet streak payload (layout-identical to `PacketInstanceData` in `ShaderTypes.h`).
public struct PacketInstance: Sendable, Equatable {
   /// `xyz` = world center position, `w` = world streak length.
   public var positionAndLength: SIMD4<Float>
   /// `xyz` = unit travel direction tangent, `w` = world streak width.
   public var tangentAndWidth: SIMD4<Float>
   /// `xyz` = HDR RGB color, `w` = luminance boost multiplier.
   public var colorAndBoost: SIMD4<Float>

   /// Creates a `PacketInstance`.
   public init(
      position: SIMD3<Float>,
      length: Float,
      tangent: SIMD3<Float>,
      width: Float,
      color: SIMD3<Float>,
      boost: Float
   ) {
      self.positionAndLength = SIMD4<Float>(position.x, position.y, position.z, length)
      self.tangentAndWidth = SIMD4<Float>(tangent.x, tangent.y, tangent.z, width)
      self.colorAndBoost = SIMD4<Float>(color.x, color.y, color.z, boost)
   }
}

/// Static procedural geometry generated once at renderer startup.
public struct MetropolisGeometryPack: Sendable {
   /// Combined hero citadels, secondary landmarks, and 280+ background skyscrapers.
   public let cityVertices: [CityVertex]
   /// Triangle indices for `cityVertices`.
   public let cityIndices: [UInt32]
   /// Viaduct structural deck girders, side fascia, and T-pylons.
   public let viaductStructVertices: [CityVertex]
   /// Triangle indices for `viaductStructVertices`.
   public let viaductStructIndices: [UInt32]
   /// Emissive multi-lane highway & parabolic aerial conduit ribbons.
   public let ribbonVertices: [HighwayRibbonVertex]
   /// Triangle indices for `ribbonVertices`.
   public let ribbonIndices: [UInt32]
   /// Total number of procedural city buildings generated (including heroes and landmarks).
   public let totalBuildingCount: Int
   /// Pre-sampled route tables shared by geometry and live packet physics.
   public let routeSamples: [SampledRoute]
}

/// Pre-sampled 3D spline lookup table for a suspended optical bus channel or parabolic inter-node bundle.
public struct SampledRoute: Sendable {
   /// Route identifier.
   public let name: String
   /// True for elevated aerial parabolic 3-strand optical bundles; false for suspended optical bus channels.
   public let isConduit: Bool
   /// True when the route forms a seamlessly closed continuous loop.
   public let isClosed: Bool
   /// Channel/bundle width in world units.
   public let width: Float
   /// Lane palette selector (`0`, `1`, or `2`).
   public let laneType: Float
   /// Whether this route feeds into the bottleneck compute tower and exhibits live deceleration/congestion.
   public let isCongested: Bool
   /// Sampled world positions along the curve.
   public let positions: [SIMD3<Float>]
   /// Unit tangents along the curve.
   public let tangents: [SIMD3<Float>]
   /// Unit horizontal right vectors perpendicular to the tangent.
   public let rights: [SIMD3<Float>]
   /// Total arc length in world units.
   public let totalLength: Float

   /// Interpolates position, tangent, and right basis vector at normalized coordinate `u` in `[0, 1]`.
   public func sample(at u: Float) -> (position: SIMD3<Float>, tangent: SIMD3<Float>, right: SIMD3<Float>) {
      let clamped = min(0.99999, max(0.0, u))
      let lastIndex = max(0, positions.count - 1)
      let scaled = clamped * Float(lastIndex)
      let i0 = Int(floor(scaled))
      let frac = scaled - Float(i0)
      let i1 = min(lastIndex, i0 + 1)

      let p = simd_mix(positions[i0], positions[i1], SIMD3<Float>(repeating: frac))
      let t = simd_normalize(simd_mix(tangents[i0], tangents[i1], SIMD3<Float>(repeating: frac)))
      let r = simd_normalize(simd_mix(rights[i0], rights[i1], SIMD3<Float>(repeating: frac)))
      return (p, t, r)
   }
}

/// Deterministic specification for one packet in the 1,500-packet Metropolis fleet.
public struct PacketAgentSpec: Sendable {
   /// Index into `MetropolisGeometryPack.routeSamples`.
   public let routeIndex: Int
   /// Lateral lane offset from route centerline.
   public let laneOffset: Float
   /// Travel direction (`+1.0` forward, `-1.0` reverse).
   public let direction: Float
   /// Base phase offset in `[0, 1)`.
   public let phase: Float
   /// Base normalized travel speed per second.
   public let speed: Float
   /// Uncongested streak length in world units.
   public let length: Float
   /// Uncongested streak width in world units.
   public let width: Float
   /// Lane color role (`0` primary, `1` secondary, `2` amber, `3` bright, `4` crimson).
   public let colorType: Int
   /// Whether this packet responds to live bottleneck congestion.
   public let isCongestedRoute: Bool
   /// Vertical offset above deck or conduit centerline.
   public let yLift: Float
   /// Base HDR luminance multiplier.
   public let brightness: Float
}

/// Volumetric diagonal god-ray shaft placement.
public struct GodRaySpec: Sendable, Equatable {
   /// World-space base position of the volumetric shaft.
   public let basePosition: SIMD3<Float>
   /// Shaft width in world units.
   public let width: Float
   /// Shaft height in world units.
   public let height: Float
   /// Diagonal lean along world X.
   public let leanX: Float
   /// Base intensity weight.
   public let intensity: Float
}

/// Low-altitude drifting ground mist plume placement.
public struct MistPlumeSpec: Sendable, Equatable {
   /// Color tint role for mist plumes.
   public enum Tint: String, Sendable, Equatable {
      /// Crimson bottleneck haze.
      case crimson
      /// Bright ice-cyan center haze.
      case bright
      /// Primary cyan haze.
      case primary
      /// Emerald eastern haze.
      case secondary
      /// Neutral dark horizon mist.
      case fog
   }

   /// World-space center of the billboard plume.
   public let position: SIMD3<Float>
   /// Plume horizontal radius scale.
   public let scale: Float
   /// Chromatic tint category.
   public let tint: Tint
   /// Deterministic turbulence seed.
   public let seed: Float
}

/// Deterministic 32-bit PRNG (Mulberry32) matching the WebGL2 reference generator.
public struct Mulberry32: Sendable {
   private var state: UInt32

   /// Initializes the generator with an explicit seed.
   public init(seed: UInt32) {
      self.state = seed
   }

   /// Returns the next deterministic uniform float in `[0, 1)`.
   public mutating func nextFloat() -> Float {
      state = state &+ 0x6D2B79F5
      var t = (state ^ (state >> 15)) &* (1 | state)
      t = (t &+ ((t ^ (t >> 7)) &* (61 | t))) ^ t
      let value = t ^ (t >> 14)
      return Float(value) / 4_294_967_296.0
   }
}

/// Pure `simd` 3D math, camera choreography, city builder, and packet congestion simulator for the Vigilia Metropolis.
public enum MetropolisSceneMath {
   /// Full cinematic flythrough loop duration in seconds.
   public static let loopDurationSeconds: Float = 64.0
   /// Maximum instanced translucent data motes simulated on real active entity connections.
   public static let packetCount: Int = 240
   /// Raised projection near plane for crisp 32-bit depth precision and zero distant Z-fighting.
   public static let defaultNearPlane: Float = 2.5
   /// Far projection plane covering the entire real-entity constellation and zoomed-out panoramic vistas.
   public static let defaultFarPlane: Float = 960.0
   /// Maximum combined horizontal field of view across multi-monitor arrays to prevent side-display distortion.
   public static let maxSpanHorizontalFovDegrees: Float = 104.0

   /// Canonical hero citadel anchor metadata (widely spaced across `-110..+122` urban expanse).
   public struct HeroAnchor: Sendable {
      /// Slot index (`0..4`).
      public let slotIndex: Int
      /// Shader role ID (`1.0..5.0`).
      public let shaderRole: Float
      /// Base world position.
      public let position: SIMD3<Float>
      /// Main tower height.
      public let height: Float
      /// Spire apex height.
      public let spireTop: Float
      /// Exclusion footprint radius for surrounding buildings.
      public let exclusionRadius: Float
      /// Default display name when no live peer fills this slot.
      public let defaultName: String
      /// Default tone category.
      public let defaultTone: HeroCitadelTone
   }

   /// The 5 iconic hero citadel anchors matching `world-hd-v2-grand-metropolis.html`.
   public static let heroAnchors: [HeroAnchor] = [
      HeroAnchor(
         slotIndex: 0,
         shaderRole: 1.0,
         position: SIMD3<Float>(0.0, 0.0, 0.0),
         height: 82.0,
         spireTop: 98.0,
         exclusionRadius: 11.5,
         defaultName: "WORKSTATION",
         defaultTone: .accent
      ),
      HeroAnchor(
         slotIndex: 1,
         shaderRole: 2.0,
         position: SIMD3<Float>(-72.0, 0.0, -18.0),
         height: 68.0,
         spireTop: 84.0,
         exclusionRadius: 11.0,
         defaultName: "DARK HORSE",
         defaultTone: .crimson
      ),
      HeroAnchor(
         slotIndex: 2,
         shaderRole: 3.0,
         position: SIMD3<Float>(70.0, 0.0, -14.0),
         height: 64.0,
         spireTop: 80.0,
         exclusionRadius: 9.0,
         defaultName: "GROGU",
         defaultTone: .secondary
      ),
      HeroAnchor(
         slotIndex: 3,
         shaderRole: 4.0,
         position: SIMD3<Float>(18.0, 0.0, -76.0),
         height: 62.0,
         spireTop: 75.0,
         exclusionRadius: 10.5,
         defaultName: "LORE",
         defaultTone: .amber
      ),
      HeroAnchor(
         slotIndex: 4,
         shaderRole: 5.0,
         position: SIMD3<Float>(122.0, 0.0, -64.0),
         height: 64.0,
         spireTop: 66.0,
         exclusionRadius: 7.5,
         defaultName: "DARTH",
         defaultTone: .offline
      )
   ]

   /// Diagonal volumetric god-ray shafts positioned behind WORKSTATION.
   public static let godRays: [GodRaySpec] = [
      GodRaySpec(basePosition: SIMD3<Float>(-16.0, 12.0, -26.0), width: 14.0, height: 150.0, leanX: -0.18, intensity: 0.72),
      GodRaySpec(basePosition: SIMD3<Float>(-2.0, 10.0, -24.0), width: 18.0, height: 165.0, leanX: 0.04, intensity: 0.92),
      GodRaySpec(basePosition: SIMD3<Float>(14.0, 14.0, -22.0), width: 15.0, height: 170.0, leanX: 0.24, intensity: 0.85),
      GodRaySpec(basePosition: SIMD3<Float>(26.0, 12.0, -30.0), width: 13.0, height: 180.0, leanX: 0.46, intensity: 1.00),
      GodRaySpec(basePosition: SIMD3<Float>(36.0, 10.0, -34.0), width: 10.0, height: 160.0, leanX: 0.52, intensity: 0.62),
      GodRaySpec(basePosition: SIMD3<Float>(-28.0, 12.0, -32.0), width: 12.0, height: 140.0, leanX: -0.34, intensity: 0.45)
   ]

   /// Builds deterministic drifting low-altitude ground mist plumes.
   public static func buildMistPlumes() -> [MistPlumeSpec] {
      var rand = Mulberry32(seed: 44_112)
      var list: [MistPlumeSpec] = [
         MistPlumeSpec(position: SIMD3<Float>(-72.0, 15.0, -18.0), scale: 44.0, tint: .crimson, seed: 0.0),
         MistPlumeSpec(position: SIMD3<Float>(-52.0, 14.0, -8.0), scale: 34.0, tint: .crimson, seed: 1.37),
         MistPlumeSpec(position: SIMD3<Float>(-88.0, 16.0, -30.0), scale: 38.0, tint: .crimson, seed: 2.74),
         MistPlumeSpec(position: SIMD3<Float>(0.0, 14.0, -6.0), scale: 36.0, tint: .bright, seed: 4.11),
         MistPlumeSpec(position: SIMD3<Float>(-16.0, 15.0, 12.0), scale: 32.0, tint: .bright, seed: 5.48),
         MistPlumeSpec(position: SIMD3<Float>(18.0, 15.0, 8.0), scale: 30.0, tint: .primary, seed: 6.85),
         MistPlumeSpec(position: SIMD3<Float>(70.0, 14.0, -14.0), scale: 36.0, tint: .secondary, seed: 8.22),
         MistPlumeSpec(position: SIMD3<Float>(84.0, 16.0, -26.0), scale: 34.0, tint: .secondary, seed: 9.59),
         MistPlumeSpec(position: SIMD3<Float>(18.0, 18.0, -76.0), scale: 42.0, tint: .fog, seed: 10.96),
         MistPlumeSpec(position: SIMD3<Float>(122.0, 18.0, -64.0), scale: 46.0, tint: .fog, seed: 12.33)
      ]
      for idx in 0..<24 {
         let angle = rand.nextFloat() * Float.pi * 2.0
         let distance = 36.0 + rand.nextFloat() * 115.0
         let pos = SIMD3<Float>(
            cos(angle) * distance,
            12.0 + rand.nextFloat() * 14.0,
            sin(angle) * distance - 18.0
         )
         list.append(
            MistPlumeSpec(
               position: pos,
               scale: 28.0 + rand.nextFloat() * 26.0,
               tint: .fog,
               seed: 20.0 + Float(idx) * 2.13
            )
         )
      }
      return list
   }

   // MARK: - Matrix & Projection Math (Metal Right-Handed NDC z in [0, 1])

   /// Builds a right-handed perspective projection matrix mapping view space to Metal NDC `z in [0, 1]`.
   public static func perspectiveMetal(
      fovRadians: Float,
      aspect: Float,
      nearZ: Float,
      farZ: Float
   ) -> simd_float4x4 {
      let safeAspect = max(0.01, aspect)
      let ys = 1.0 / tan(fovRadians * 0.5)
      let xs = ys / safeAspect
      let zs = farZ / (nearZ - farZ)
      return simd_float4x4(
         SIMD4<Float>(xs, 0.0, 0.0, 0.0),
         SIMD4<Float>(0.0, ys, 0.0, 0.0),
         SIMD4<Float>(0.0, 0.0, zs, -1.0),
         SIMD4<Float>(0.0, 0.0, nearZ * zs, 0.0)
      )
   }

   /// Computes an adaptive camera zoom-out multiplier (`1.0...1.55`) that pulls the camera back on larger displays
   /// and multi-monitor arrays so grand canvases reveal a wider establishing vista of the metropolis.
   public static func canvasZoomOutFactor(for span: DisplaySpanViewport) -> Float {
      let spanDiag = hypot(max(16.0, span.virtualWidth), max(16.0, span.virtualHeight))
      let baselineDiag: Float = 2_000.0
      let diagRatio = max(1.0, spanDiag / baselineDiag)
      let aspectSpan = span.virtualWidth / max(1.0, span.referenceHeight)
      let aspectBonus = 0.06 * max(0.0, aspectSpan - 1.78)
      return min(1.55, max(1.0, 1.0 + 0.24 * log2(diagRatio) + aspectBonus))
   }

   /// Returns a camera pose pulled back along the view ray according to the total display canvas size.
   public static func zoomedCameraPose(_ pose: CameraPose, for span: DisplaySpanViewport) -> CameraPose {
      let zoomOut = canvasZoomOutFactor(for: span)
      guard zoomOut > 1.0001 else {
         return pose
      }
      let zoomedEye = pose.target + (pose.eye - pose.target) * zoomOut
      return CameraPose(eye: zoomedEye, target: pose.target, fovDegrees: pose.fovDegrees)
   }

   /// Builds an off-axis asymmetric right-handed perspective projection matrix for Metal NDC `z in [0, 1]`
   /// so multiple monitors render one seamless, pixel-continuous 3D panorama across bezels.
   public static func perspectiveMetalOffAxis(
      fovRadians: Float,
      span: DisplaySpanViewport,
      nearZ: Float,
      farZ: Float
   ) -> simd_float4x4 {
      let halfHeightAtNear = nearZ * tan(fovRadians * 0.5)
      let maxHalfWidthAtNear = nearZ * tan((Self.maxSpanHorizontalFovDegrees * 0.5) * Float.pi / 180.0)

      let unitsPerPtY = (2.0 * halfHeightAtNear) / max(1.0, span.referenceHeight)
      let unitsPerPtXCap = (2.0 * maxHalfWidthAtNear) / max(1.0, span.virtualWidth)
      let unitsPerPt = min(unitsPerPtY, unitsPerPtXCap)

      let virtualCenterX = span.virtualWidth * 0.5
      let virtualCenterY = span.virtualHeight * 0.5

      let left = (span.screenX - virtualCenterX) * unitsPerPt
      let right = (span.screenX + span.screenWidth - virtualCenterX) * unitsPerPt
      let top = (virtualCenterY - span.screenY) * unitsPerPt
      let bottom = (virtualCenterY - (span.screenY + span.screenHeight)) * unitsPerPt

      let rl = max(1e-5, right - left)
      let tb = max(1e-5, top - bottom)
      let zs = farZ / (nearZ - farZ)
      return simd_float4x4(
         SIMD4<Float>((2.0 * nearZ) / rl, 0.0, 0.0, 0.0),
         SIMD4<Float>(0.0, (2.0 * nearZ) / tb, 0.0, 0.0),
         SIMD4<Float>((right + left) / rl, (top + bottom) / tb, zs, -1.0),
         SIMD4<Float>(0.0, 0.0, nearZ * zs, 0.0)
      )
   }

   /// Builds a right-handed look-at view matrix.
   public static func lookAt(
      eye: SIMD3<Float>,
      target: SIMD3<Float>,
      up: SIMD3<Float> = SIMD3<Float>(0.0, 1.0, 0.0)
   ) -> simd_float4x4 {
      let zAxis = safeNormalize(eye - target, fallback: SIMD3<Float>(0.0, 0.0, 1.0))
      let xAxis = safeNormalize(simd_cross(up, zAxis), fallback: SIMD3<Float>(1.0, 0.0, 0.0))
      let yAxis = simd_cross(zAxis, xAxis)
      return simd_float4x4(
         SIMD4<Float>(xAxis.x, yAxis.x, zAxis.x, 0.0),
         SIMD4<Float>(xAxis.y, yAxis.y, zAxis.y, 0.0),
         SIMD4<Float>(xAxis.z, yAxis.z, zAxis.z, 0.0),
         SIMD4<Float>(-simd_dot(xAxis, eye), -simd_dot(yAxis, eye), -simd_dot(zAxis, eye), 1.0)
      )
   }

   /// Projects a world-space point into 2D screen coordinates (top-left origin). Returns `nil` when behind the camera.
   public static func projectWorldToScreen(
      viewProjection: simd_float4x4,
      worldPoint: SIMD3<Float>,
      viewportSize: SIMD2<Float>
   ) -> ProjectedScreenPoint? {
      let clip = viewProjection * SIMD4<Float>(worldPoint.x, worldPoint.y, worldPoint.z, 1.0)
      guard clip.w > 0.1 else {
         return nil
      }
      let invW = 1.0 / clip.w
      let ndcX = clip.x * invW
      let ndcY = clip.y * invW
      let ndcZ = clip.z * invW
      return ProjectedScreenPoint(
         x: (ndcX * 0.5 + 0.5) * viewportSize.x,
         y: (0.5 - ndcY * 0.5) * viewportSize.y,
         depth: clip.w,
         ndcZ: ndcZ
      )
   }

   /// Builds a tilted horizontal disc model matrix for shockwave and orbital hologram quads.
   public static func horizontalRingMatrix(
      center: SIMD3<Float>,
      radius: Float,
      tiltX: Float = 0.0,
      tiltZ: Float = 0.0
   ) -> simd_float4x4 {
      let ca = cos(tiltX)
      let sa = sin(tiltX)
      let cb = cos(tiltZ)
      let sb = sin(tiltZ)
      let ex = SIMD3<Float>(cb * radius, sb * radius, 0.0)
      let ey = SIMD3<Float>(0.0, -sa * radius, ca * radius)
      return simd_float4x4(
         SIMD4<Float>(ex.x, ex.y, ex.z, 0.0),
         SIMD4<Float>(ey.x, ey.y, ey.z, 0.0),
         SIMD4<Float>(0.0, 1.0, 0.0, 0.0),
         SIMD4<Float>(center.x, center.y, center.z, 1.0)
      )
   }

   /// Builds a camera-facing billboard model matrix for mist plumes and Darth's aviation beacon.
   public static func billboardMatrix(
      position: SIMD3<Float>,
      cameraPosition: SIMD3<Float>,
      scaleX: Float,
      scaleY: Float
   ) -> simd_float4x4 {
      let fwd = safeNormalize(cameraPosition - position, fallback: SIMD3<Float>(0.0, 0.0, 1.0))
      let right = safeNormalize(simd_cross(SIMD3<Float>(0.0, 1.0, 0.0), fwd), fallback: SIMD3<Float>(1.0, 0.0, 0.0))
      let up = safeNormalize(simd_cross(fwd, right), fallback: SIMD3<Float>(0.0, 1.0, 0.0))
      return simd_float4x4(
         SIMD4<Float>(right.x * scaleX, right.y * scaleX, right.z * scaleX, 0.0),
         SIMD4<Float>(up.x * scaleY, up.y * scaleY, up.z * scaleY, 0.0),
         SIMD4<Float>(fwd.x, fwd.y, fwd.z, 0.0),
         SIMD4<Float>(position.x, position.y, position.z, 1.0)
      )
   }

   /// Builds a cylindrical camera-facing volumetric god-ray shaft matrix along a diagonal axis.
   public static func godRayMatrix(
      spec: GodRaySpec,
      cameraPosition: SIMD3<Float>
   ) -> simd_float4x4 {
      let axis = safeNormalize(SIMD3<Float>(spec.leanX, 1.0, 0.08), fallback: SIMD3<Float>(0.0, 1.0, 0.0))
      let toCam = safeNormalize(cameraPosition - spec.basePosition, fallback: SIMD3<Float>(0.0, 0.0, 1.0))
      let right = safeNormalize(simd_cross(axis, toCam), fallback: SIMD3<Float>(1.0, 0.0, 0.0))
      let fwd = safeNormalize(simd_cross(right, axis), fallback: SIMD3<Float>(0.0, 0.0, 1.0))
      let center = spec.basePosition + axis * (spec.height * 0.5)
      let halfH = spec.height * 0.5
      return simd_float4x4(
         SIMD4<Float>(right.x * spec.width, right.y * spec.width, right.z * spec.width, 0.0),
         SIMD4<Float>(axis.x * halfH, axis.y * halfH, axis.z * halfH, 0.0),
         SIMD4<Float>(fwd.x, fwd.y, fwd.z, 0.0),
         SIMD4<Float>(center.x, center.y, center.z, 1.0)
      )
   }

   /// Computes smooth OLED burn-in pixel-drift offset within `[-oledShiftMaxPixels, +oledShiftMaxPixels]`.
   public static func oledPixelDriftOffset(elapsedSeconds: Double) -> SIMD2<Float> {
      let period = MetropolisPalette.oledShiftIntervalSeconds
      let maxPx = MetropolisPalette.oledShiftMaxPixels
      let phase = (elapsedSeconds / period) * Double.pi * 2.0
      let dx = Float(sin(phase)) * maxPx
      let dy = Float(cos(phase * 0.75)) * (maxPx * 0.75)
      return SIMD2<Float>(dx, dy)
   }

   /// Computes a slow, continuous full-screen Lissajous roaming origin for the floating status overlay
   /// so HUD text and utilization bars glide smoothly across all four quadrants and never cause OLED/LCD burn-in.
   public static func roamingOverlayOrigin(
      viewportSize: SIMD2<Float>,
      overlaySize: SIMD2<Float>,
      margin: Float,
      elapsedSeconds: Double
   ) -> SIMD2<Float> {
      let minX = margin
      let maxX = max(margin, viewportSize.x - overlaySize.x - margin)
      let minY = margin
      let maxY = max(margin, viewportSize.y - overlaySize.y - margin)

      let t = max(0.0, elapsedSeconds)
      let normX = Float(0.5 - 0.5 * cos(t * 0.031))
      let normY = Float(0.5 + 0.5 * cos(t * 0.0217))
      return SIMD2<Float>(
         minX + (maxX - minX) * normX,
         minY + (maxY - minY) * normY
      )
   }

   /// Computes the single unified roaming overlay origin in virtual desktop coordinates, constrained strictly
   /// inside the shared visible roaming band of `span` across multi-monitor arrays.
   public static func roamingOverlayOrigin(
      in span: DisplaySpanViewport,
      overlaySize: SIMD2<Float>,
      margin: Float,
      elapsedSeconds: Double
   ) -> SIMD2<Float> {
      let local = roamingOverlayOrigin(
         viewportSize: SIMD2<Float>(span.roamWidth, span.roamHeight),
         overlaySize: overlaySize,
         margin: margin,
         elapsedSeconds: elapsedSeconds
      )
      return SIMD2<Float>(span.roamX + local.x, span.roamY + local.y)
   }

   // MARK: - Catmull-Rom Spline & 64-Second Camera Choreography

   /// Evaluates an open or closed Catmull-Rom spline at normalized parameter `u` in `[0, 1]`.
   public static func catmullRom(points: [SIMD3<Float>], u: Float, closed: Bool) -> SIMD3<Float> {
      guard !points.isEmpty else {
         return .zero
      }
      if points.count == 1 {
         return points[0]
      }
      let n = points.count
      let t: Float
      if closed {
         let wrapped = u.truncatingRemainder(dividingBy: 1.0)
         let positive = wrapped < 0.0 ? wrapped + 1.0 : wrapped
         t = positive * Float(n)
      } else {
         t = min(0.999999, max(0.0, u)) * Float(n - 1)
      }

      let idx = Int(floor(t))
      let f = t - Float(idx)

      func pointAt(_ rawIndex: Int) -> SIMD3<Float> {
         if closed {
            let wrapped = ((rawIndex % n) + n) % n
            return points[wrapped]
         }
         return points[min(n - 1, max(0, rawIndex))]
      }

      let p0 = pointAt(idx - 1)
      let p1 = pointAt(idx)
      let p2 = pointAt(idx + 1)
      let p3 = pointAt(idx + 2)

      let f2 = f * f
      let f3 = f2 * f

      let term0 = p1 * 2.0
      let term1 = (-p0 + p2) * f
      let term2 = (p0 * 2.0 - p1 * 5.0 + p2 * 4.0 - p3) * f2
      let term3 = (-p0 + p1 * 3.0 - p2 * 3.0 + p3) * f3
      return (term0 + term1 + term2 + term3) * 0.5
   }

   // Sweeping architectural flythrough orbit: monotonic exterior ring staying cleanly above viaducts (y >= 36)
   // and well clear of all hero towers, docking conduits, and highway piers.
   private static let flythroughEyes: [SIMD3<Float>] = [
      SIMD3<Float>(10.0, 90.0, 205.0),
      SIMD3<Float>(118.0, 76.0, 152.0),
      SIMD3<Float>(154.0, 56.0, 48.0),
      SIMD3<Float>(182.0, 74.0, -92.0),
      SIMD3<Float>(56.0, 94.0, -162.0),
      SIMD3<Float>(-86.0, 86.0, -138.0),
      SIMD3<Float>(-148.0, 58.0, -12.0),
      SIMD3<Float>(-104.0, 42.0, 98.0),
      SIMD3<Float>(-14.0, 38.0, 120.0)
   ]

   private static let flythroughTargets: [SIMD3<Float>] = [
      SIMD3<Float>(4.0, 30.0, -18.0),
      SIMD3<Float>(6.0, 30.0, -18.0),
      SIMD3<Float>(18.0, 32.0, -16.0),
      SIMD3<Float>(36.0, 34.0, -34.0),
      SIMD3<Float>(8.0, 30.0, -24.0),
      SIMD3<Float>(-24.0, 32.0, -20.0),
      SIMD3<Float>(-52.0, 34.0, -18.0),
      SIMD3<Float>(-24.0, 30.0, -10.0),
      SIMD3<Float>(0.0, 34.0, -8.0)
   ]

   // Elevated canyon boulevard glide: stays cleanly above viaduct decks (y >= 30) with wide architectural clearances.
   private static let canyonEyes: [SIMD3<Float>] = [
      SIMD3<Float>(0.0, 32.0, 126.0),
      SIMD3<Float>(74.0, 34.0, 96.0),
      SIMD3<Float>(134.0, 38.0, 28.0),
      SIMD3<Float>(172.0, 42.0, -96.0),
      SIMD3<Float>(54.0, 40.0, -142.0),
      SIMD3<Float>(-68.0, 40.0, -124.0),
      SIMD3<Float>(-136.0, 36.0, 20.0),
      SIMD3<Float>(-66.0, 32.0, 98.0)
   ]

   private static let canyonTargets: [SIMD3<Float>] = [
      SIMD3<Float>(0.0, 38.0, -6.0),
      SIMD3<Float>(24.0, 36.0, -12.0),
      SIMD3<Float>(46.0, 36.0, -16.0),
      SIMD3<Float>(52.0, 36.0, -34.0),
      SIMD3<Float>(16.0, 36.0, -44.0),
      SIMD3<Float>(-36.0, 36.0, -24.0),
      SIMD3<Float>(-46.0, 36.0, -16.0),
      SIMD3<Float>(-14.0, 34.0, -8.0)
   ]

   /// Evaluates the camera pose at `elapsedSeconds` for the active camera preset.
   public static func cameraPose(at elapsedSeconds: Float, mode: MetropolisCameraMode) -> CameraPose {
      switch mode {
      case .aerial:
         let angle = (elapsedSeconds / Self.loopDurationSeconds) * Float.pi * 2.0
         let radius: Float = 205.0
         let eye = SIMD3<Float>(
            4.0 + sin(angle) * radius,
            88.0 + sin(angle * 2.0) * 10.0,
            -18.0 + cos(angle) * radius
         )
         return CameraPose(eye: eye, target: SIMD3<Float>(4.0, 28.0, -18.0), fovDegrees: 42.0)

      case .canyon:
         let canyonLoop: Float = 44.0
         let wrapped = elapsedSeconds.truncatingRemainder(dividingBy: canyonLoop)
         let u = (wrapped < 0.0 ? wrapped + canyonLoop : wrapped) / canyonLoop
         let eye = catmullRom(points: Self.canyonEyes, u: u, closed: true)
         let target = catmullRom(points: Self.canyonTargets, u: u, closed: true)
         return CameraPose(eye: eye, target: target, fovDegrees: 46.0)

      case .flythrough:
         let wrapped = elapsedSeconds.truncatingRemainder(dividingBy: Self.loopDurationSeconds)
         let u = (wrapped < 0.0 ? wrapped + Self.loopDurationSeconds : wrapped) / Self.loopDurationSeconds
         let eye = catmullRom(points: Self.flythroughEyes, u: u, closed: true)
         let target = catmullRom(points: Self.flythroughTargets, u: u, closed: true)
         let canyonBlend = min(1.0, max(0.0, (58.0 - eye.y) / 24.0))
         return CameraPose(eye: eye, target: target, fovDegrees: 42.0 + canyonBlend * 5.0)
      }
   }

   // MARK: - Dynamic Telemetry-to-Hero Citadel Mapping

   /// Computes logarithmic architectural height and footprint scales from machine hardware specs (RAM, CPU cores, GPU VRAM).
   public static func computeHardwareScale(for node: NodeTelemetry?) -> (heightScale: Float, footprintScale: Float) {
      guard let node else {
         return (0.62, 0.78)
      }
      let hasSpecs = node.ramTotalGb > 1.0 || (node.cpuCores ?? 0) > 0 || (node.gpuVramGb ?? 0.0) > 0.5
      if !hasSpecs {
         return (0.62, 0.78)
      }

      let ramGb = Float(min(1024.0, max(4.0, node.ramTotalGb > 1.0 ? node.ramTotalGb : 32.0)))
      let ramNorm = (log2(ramGb) - log2(64.0)) / 2.0

      let cpuNorm: Float
      if let cores = node.cpuCores, cores > 0 {
         let clampedCores = Float(min(256, max(2, cores)))
         cpuNorm = (log2(clampedCores) - log2(16.0)) / 2.0
      } else {
         cpuNorm = ramNorm * 0.6
      }

      let gpuNorm: Float
      if let vram = node.gpuVramGb, vram > 0.5 {
         let clampedVram = Float(min(256.0, max(2.0, vram)))
         gpuNorm = ((log2(clampedVram) - log2(16.0)) / 2.5) + 0.12
      } else if node.gpuPercent != nil {
         gpuNorm = 0.10
      } else {
         gpuNorm = -0.35
      }

      let capacityScore = (ramNorm * 0.44) + (cpuNorm * 0.34) + (gpuNorm * 0.22)
      let heightScale = min(1.55, max(0.52, 1.0 + capacityScore * 0.52))
      let footprintScale = min(1.38, max(0.68, 1.0 + (ramNorm * 0.20) + (cpuNorm * 0.12) + (gpuNorm * 0.08)))
      return (heightScale, footprintScale)
   }

   /// Dynamically maps a live `VigiliaSnapshot` strictly to real fleet nodes (local host + actual `snapshot.peers`)
   /// plus real active T3 workstreams / LLM service pavilions — ZERO visual-filler or phantom placeholder towers.
   public static func bindHeroCitadels(from snapshot: VigiliaSnapshot) -> [HeroCitadelBinding] {
      var bindings: [HeroCitadelBinding] = []

      let local = snapshot.localNode
      let localAnchor = Self.heroAnchors[0]
      let localScale = computeHardwareScale(for: local)
      let localHeight = (62.0 * localScale.heightScale * 10.0).rounded() / 10.0
      let localRadius = (9.5 * localScale.footprintScale * 10.0).rounded() / 10.0
      let localSpire = localHeight + max(8.0, 13.5 * localScale.heightScale)
      let localLoad = Float(min(100.0, max(0.0, local.peakLoadPercent)) / 100.0)
      bindings.append(
         HeroCitadelBinding(
            slotIndex: 0,
            shaderRole: localAnchor.shaderRole,
            position: localAnchor.position,
            height: localHeight,
            spireTop: localSpire,
            radius: localRadius,
            displayName: local.label.uppercased(),
            metricsSummary: formatMetrics(for: local),
            tone: local.isBottlenecked ? .crimson : localAnchor.defaultTone,
            normalizedLoad: localLoad,
            isOffline: false,
            isStandby: false,
            isBottlenecked: local.isBottlenecked
         )
      )

      let maxPeers = min(snapshot.peers.count, Self.heroAnchors.count - 1)
      for pIdx in 0..<maxPeers {
         let node = snapshot.peers[pIdx]
         let anchor = Self.heroAnchors[pIdx + 1]
         let peerScale = computeHardwareScale(for: node)
         let peerHeight = (62.0 * peerScale.heightScale * 10.0).rounded() / 10.0
         let peerRadius = (9.5 * peerScale.footprintScale * 10.0).rounded() / 10.0
         let peerSpire = peerHeight + max(8.0, 13.5 * peerScale.heightScale)
         let offline = node.status == .offline
         let standby = node.status == .t3LinkedNoTelemetry
         let bottleneck = node.isBottlenecked
         let load: Float = (offline || standby) ? 0.0 : Float(min(100.0, max(0.0, node.peakLoadPercent)) / 100.0)
         let tone: HeroCitadelTone
         if offline {
            tone = .offline
         } else if bottleneck {
            tone = .crimson
         } else if standby {
            tone = (pIdx == 0) ? .accent : anchor.defaultTone
         } else if pIdx == 0 {
            tone = load >= 0.75 ? .crimson : .amber
         } else {
            tone = anchor.defaultTone
         }
         bindings.append(
            HeroCitadelBinding(
               slotIndex: anchor.slotIndex,
               shaderRole: offline ? 5.0 : anchor.shaderRole,
               position: anchor.position,
               height: peerHeight,
               spireTop: peerSpire,
               radius: peerRadius,
               displayName: node.label.uppercased(),
               metricsSummary: formatMetrics(for: node),
               tone: tone,
               normalizedLoad: load,
               isOffline: offline,
               isStandby: standby,
               isBottlenecked: bottleneck
            )
         )
      }

      let satOffsets: [SIMD3<Float>] = [
         SIMD3<Float>(-28.0, 0.0, 22.0),
         SIMD3<Float>(30.0, 0.0, 18.0),
         SIMD3<Float>(-34.0, 0.0, -34.0),
         SIMD3<Float>(34.0, 0.0, -36.0),
         SIMD3<Float>(0.0, 0.0, 34.0),
         SIMD3<Float>(-12.0, 0.0, -40.0),
         SIMD3<Float>(42.0, 0.0, 2.0)
      ]
      var satIdx = 0
      for thread in snapshot.mission.activeThreads.prefix(6) {
         guard satIdx < satOffsets.count else { break }
         let subCount = max(0, thread.activeSubagents)
         let height = min(36.0, max(22.0, 22.0 + Float(subCount) * 4.5))
         let label = snapshot.redacted ? "WORK-0\(satIdx + 1)" : thread.project.uppercased()
         let summary = subCount > 0 ? "\(subCount) SUB · \(thread.status.uppercased())" : thread.status.uppercased()
         bindings.append(
            HeroCitadelBinding(
               slotIndex: 10 + satIdx,
               shaderRole: 1.0,
               position: satOffsets[satIdx],
               height: height,
               spireTop: height + 4.5,
               displayName: label,
               metricsSummary: summary,
               tone: .accent,
               normalizedLoad: 0.55,
               isOffline: false,
               isStandby: false,
               isBottlenecked: false
            )
         )
         satIdx += 1
      }

      if snapshot.mission.headlineSource == .llm, satIdx < satOffsets.count {
         bindings.append(
            HeroCitadelBinding(
               slotIndex: 10 + satIdx,
               shaderRole: 4.0,
               position: satOffsets[satIdx],
               height: 26.0,
               spireTop: 31.0,
               displayName: snapshot.redacted ? "SVC-LLM" : "LOCAL LLM",
               metricsSummary: "DIGEST ENGINE",
               tone: .amber,
               normalizedLoad: 0.45,
               isOffline: false,
               isStandby: false,
               isBottlenecked: false
            )
         )
      }

      return bindings
   }

   private static func formatMetrics(for node: NodeTelemetry) -> String {
      if node.status == .offline {
         return "OFFLINE"
      }
      if node.status == .t3LinkedNoTelemetry {
         return "T3 LINKED · NO TELEMETRY"
      }
      let cpu = Int(node.cpuPercent.rounded())
      var parts: [String] = ["\(cpu)% CPU"]
      if let gpu = node.gpuPercent {
         parts.append("\(Int(gpu.rounded()))% GPU")
      } else {
         parts.append("\(Int(node.ramPercent.rounded()))% RAM")
      }
      if node.isBottlenecked {
         parts.append("BOTTLENECK")
      } else if node.activeAgents > 0 {
         parts.append("\(node.activeAgents) AGT")
      }
      return parts.joined(separator: " · ")
   }

   // MARK: - Real-Entity-Only Buildings & Transparent Optical Links (ZERO Visual Filler, ZERO Solid Highways)

   /// Generates deterministic real-entity buildings (local host, real peers, and active T3 workloads/services)
   /// with ZERO visual-filler skyscrapers and ZERO solid opaque highway bridges.
   public static func buildMetropolisGeometry(from snapshot: VigiliaSnapshot? = nil) -> MetropolisGeometryPack {
      let bindings = snapshot.map { bindHeroCitadels(from: $0) }
         ?? bindHeroCitadels(from: DemoSnapshotGenerator.makeSnapshot(elapsedSeconds: 0.0))
      return buildDynamicWorldGeometry(from: bindings)
   }

   /// Builds dynamic 3D architecture and transparent unstructured gossamer links strictly from real bound entities.
   public static func buildDynamicWorldGeometry(from bindings: [HeroCitadelBinding]) -> MetropolisGeometryPack {
      var cityBuilder = CityMeshBuilder()
      var buildingCount = 0

      for binding in bindings {
         buildingCount += 1
         let ws = max(0.65, min(1.45, binding.radius / 9.5))
         if binding.isOffline {
            appendSteelLattice(to: &cityBuilder, id: Float(binding.slotIndex + 1), role: binding.shaderRole, cx: binding.position.x, cz: binding.position.z, h0: binding.height, ws: ws)
         } else if binding.slotIndex >= 10 {
            appendWorkloadPavilion(to: &cityBuilder, binding: binding)
         } else {
            appendFleetCitadel(to: &cityBuilder, binding: binding, ws: ws)
         }
      }

      let routes = buildEntityRoutes(from: bindings)
      let connectionGeometry = buildTransparentConnectionGeometry(from: routes)

      return MetropolisGeometryPack(
         cityVertices: cityBuilder.vertices,
         cityIndices: cityBuilder.indices,
         viaductStructVertices: [],
         viaductStructIndices: [],
         ribbonVertices: connectionGeometry.ribbonVertices,
         ribbonIndices: connectionGeometry.ribbonIndices,
         totalBuildingCount: buildingCount,
         routeSamples: routes
      )
   }

   /// Stable topology signature used by `MetropolisRenderer` to rebuild dynamic buffers only when real entities change.
   public static func topologySignature(for bindings: [HeroCitadelBinding]) -> String {
      bindings.map { "\($0.slotIndex):\($0.isOffline ? 0 : 1):\($0.isStandby ? 1 : 0):\(Int(($0.height * 10.0).rounded())):\(Int(($0.radius * 10.0).rounded()))" }
         .joined(separator: ";")
   }

   private static func appendFleetCitadel(to mb: inout CityMeshBuilder, binding: HeroCitadelBinding, ws: Float) {
      switch binding.slotIndex {
      case 0:
         appendWorkstationCitadel(to: &mb, h0: binding.height, ws: ws)
      case 1:
         appendDarkHorseCitadel(to: &mb, cx: binding.position.x, cz: binding.position.z, h0: binding.height, ws: ws)
      case 2:
         appendGroguCitadel(to: &mb, cx: binding.position.x, cz: binding.position.z, h0: binding.height, ws: ws)
      case 3:
         appendLoreCitadel(to: &mb, cx: binding.position.x, cz: binding.position.z, h0: binding.height, ws: ws)
      default:
         let cx = binding.position.x
         let cz = binding.position.z
         let id = Float(binding.slotIndex + 1)
         let h0 = binding.height
         let hs = h0 / 64.0
         mb.addTaperedBox(cx: cx, y0: 0.0, cz: cz, w0: 14.4 * ws, d0: 14.4 * ws, w1: 11.4 * ws, d1: 11.4 * ws, h: 26.0 * hs, bldId: id, role: binding.shaderRole, towerH: h0, partType: 0.0, roofType: 1.0)
         mb.addBox(cx: cx, y0: 26.0 * hs, cz: cz, w: 11.8 * ws, h: 0.7 * hs, d: 11.8 * ws, bldId: id, role: binding.shaderRole, towerH: h0, partType: 1.0, roofType: 1.0)
         mb.addBox(cx: cx, y0: 26.7 * hs, cz: cz, w: 10.6 * ws, h: 28.6 * hs, d: 10.6 * ws, bldId: id, role: binding.shaderRole, towerH: h0, partType: 0.0, roofType: 1.0)
         mb.addBox(cx: cx, y0: 55.3 * hs, cz: cz, w: 7.4 * ws, h: 8.7 * hs, d: 7.4 * ws, bldId: id, role: binding.shaderRole, towerH: h0, partType: 1.0, roofType: 1.0)
         mb.addBox(cx: cx, y0: h0, cz: cz, w: 0.22, h: 11.0 * hs, d: 0.22, bldId: id, role: binding.shaderRole, towerH: h0, partType: 2.0, roofType: 2.0)
      }
   }

   private static func appendWorkloadPavilion(to mb: inout CityMeshBuilder, binding: HeroCitadelBinding) {
      let cx = binding.position.x
      let cz = binding.position.z
      let h0 = binding.height
      let id = Float(100 + binding.slotIndex)
      let role: Float = binding.tone == .amber ? 4.0 : 1.0
      let shaftH = max(8.0, h0 - 7.8)
      mb.addBox(cx: cx, y0: 0.0, cz: cz, w: 9.6, h: 4.0, d: 9.6, bldId: id, role: role, towerH: h0, partType: 0.0, roofType: 1.0)
      mb.addBox(cx: cx, y0: 4.0, cz: cz, w: 10.0, h: 0.55, d: 10.0, bldId: id, role: role, towerH: h0, partType: 1.0, roofType: 1.0)
      mb.addBox(cx: cx, y0: 4.55, cz: cz, w: 8.0, h: shaftH, d: 8.0, bldId: id, role: role, towerH: h0, partType: 0.0, roofType: 1.0)
      let mechY = 4.55 + shaftH
      mb.addBox(cx: cx, y0: mechY, cz: cz, w: 7.0, h: 1.45, d: 7.0, bldId: id, role: role, towerH: h0, partType: 1.0, roofType: 1.0)
      mb.addBox(cx: cx, y0: mechY + 1.45, cz: cz, w: 5.2, h: 1.80, d: 5.2, bldId: id, role: role, towerH: h0, partType: 1.0, roofType: 1.0)
      mb.addBox(cx: cx, y0: mechY + 3.25, cz: cz, w: 0.18, h: 4.2, d: 0.18, bldId: id, role: role, towerH: h0, partType: 2.0, roofType: 2.0)
   }

   private static func appendSteelLattice(to mb: inout CityMeshBuilder, id: Float, role: Float, cx: Float, cz: Float, h0: Float, ws: Float) {
      let scale = h0 / 64.0
      mb.addBox(cx: cx, y0: 0.0, cz: cz, w: 12.0 * ws, h: 2.5 * scale, d: 12.0 * ws, bldId: id, role: role, towerH: h0, partType: 4.0, roofType: 4.0)
      let levels: [(y: Float, r: Float)] = [
         (2.5 * scale, 5.5 * ws), (12.5 * scale, 4.3 * ws), (23.0 * scale, 3.2 * ws), (33.5 * scale, 2.4 * ws),
         (44.0 * scale, 1.75 * ws), (53.0 * scale, 1.3 * ws), (60.0 * scale, 0.95 * ws), (64.0 * scale, 0.65 * ws)
      ]
      func corners(for level: (y: Float, r: Float)) -> [SIMD3<Float>] {
         [
            SIMD3<Float>(cx - level.r, level.y, cz - level.r),
            SIMD3<Float>(cx + level.r, level.y, cz - level.r),
            SIMD3<Float>(cx + level.r, level.y, cz + level.r),
            SIMD3<Float>(cx - level.r, level.y, cz + level.r)
         ]
      }
      for idx in 0..<(levels.count - 1) {
         let a = corners(for: levels[idx])
         let b = corners(for: levels[idx + 1])
         let legR = max(0.16, (0.36 - Float(idx) * 0.025) * ws)
         let braceR = max(0.10, (0.21 - Float(idx) * 0.012) * ws)
         for c in 0..<4 {
            let nextC = (c + 1) % 4
            mb.addBeam(from: a[c], to: b[c], radius: legR, bldId: id, role: role, towerH: h0, partType: 4.0)
            mb.addBeam(from: b[c], to: b[nextC], radius: braceR, bldId: id, role: role, towerH: h0, partType: 4.0)
            mb.addBeam(from: a[c], to: b[nextC], radius: braceR * 0.85, bldId: id, role: role, towerH: h0, partType: 4.0)
            mb.addBeam(from: a[nextC], to: b[c], radius: braceR * 0.85, bldId: id, role: role, towerH: h0, partType: 4.0)
         }
      }
      mb.addBox(cx: cx, y0: 53.0 * scale, cz: cz, w: 5.2 * ws, h: 0.65 * scale, d: 5.2 * ws, bldId: id, role: role, towerH: h0, partType: 4.0, roofType: 4.0)
      mb.addBox(cx: cx, y0: 64.0 * scale, cz: cz, w: 0.34, h: 3.2 * scale, d: 0.34, bldId: id, role: role, towerH: h0, partType: 4.0, roofType: 4.0)
   }

   private static func buildEntityRoutes(from bindings: [HeroCitadelBinding]) -> [SampledRoute] {
      guard bindings.count > 1, !bindings[0].isOffline else {
         return []
      }
      let local = bindings[0]
      var routes: [SampledRoute] = []
      var activePeers: [HeroCitadelBinding] = []

      for idx in 1..<bindings.count {
         let target = bindings[idx]
         if target.isOffline {
            continue
         }
         if target.slotIndex >= 10 {
            let laneType: Float = target.tone == .amber ? 2.0 : 0.0
            routes.append(sampleSoftLinkRoute(from: local, to: target, startY: min(local.height * 0.48, 22.0), endY: target.height * 0.68, archHeight: 6.5, width: 1.05, laneType: laneType, congested: false, tag: "sat"))
         } else {
            activePeers.append(target)
            let laneType: Float = target.isBottlenecked ? 2.0 : (target.slotIndex == 2 ? 1.0 : 0.0)
            routes.append(sampleSoftLinkRoute(from: local, to: target, startY: local.height * 0.58, endY: target.height * 0.62, archHeight: 11.5, width: target.isStandby ? 1.05 : 1.45, laneType: laneType, congested: target.isBottlenecked || target.slotIndex == 1, tag: "primary"))
            if !target.isStandby {
               routes.append(sampleSoftLinkRoute(from: local, to: target, startY: local.height * 0.36, endY: target.height * 0.40, archHeight: 7.0, width: 1.25, laneType: laneType, congested: target.isBottlenecked || target.slotIndex == 1, tag: "aux"))
            }
         }
      }

      if activePeers.count >= 2 {
         for idx in 0..<min(2, activePeers.count - 1) {
            let a = activePeers[idx]
            let b = activePeers[idx + 1]
            if a.isStandby && b.isStandby {
               continue
            }
            let congested = a.isBottlenecked || b.isBottlenecked
            routes.append(sampleSoftLinkRoute(from: a, to: b, startY: a.height * 0.50, endY: b.height * 0.50, archHeight: 10.0, width: 1.15, laneType: congested ? 2.0 : 1.0, congested: congested, tag: "mesh"))
         }
      }

      return routes
   }

   private static func sampleSoftLinkRoute(
      from: HeroCitadelBinding,
      to: HeroCitadelBinding,
      startY: Float,
      endY: Float,
      archHeight: Float,
      width: Float,
      laneType: Float,
      congested: Bool,
      tag: String
   ) -> SampledRoute {
      let delta = to.position - from.position
      let horizDir = safeNormalize(SIMD3<Float>(delta.x, 0.0, delta.z), fallback: SIMD3<Float>(1.0, 0.0, 0.0))
      let startOff: Float = from.slotIndex >= 10 ? 4.4 : from.radius * 0.85
      let endOff: Float = to.slotIndex >= 10 ? 4.4 : to.radius * 0.85
      let p0 = SIMD3<Float>(from.position.x + horizDir.x * startOff, startY, from.position.z + horizDir.z * startOff)
      let p3 = SIMD3<Float>(to.position.x - horizDir.x * endOff, endY, to.position.z - horizDir.z * endOff)
      let span = simd_length(p3 - p0)
      let side = safeNormalize(simd_cross(horizDir, SIMD3<Float>(0.0, 1.0, 0.0)), fallback: SIMD3<Float>(0.0, 0.0, 1.0))
      let sway: Float = tag == "aux" ? 4.5 : -2.2
      let p1 = p0 + horizDir * (span * 0.30) + side * sway + SIMD3<Float>(0.0, archHeight, 0.0)
      let p2 = p3 - horizDir * (span * 0.30) + side * (sway * 0.6) + SIMD3<Float>(0.0, archHeight * 0.92, 0.0)

      let segs = 64
      var positions: [SIMD3<Float>] = []
      var tangents: [SIMD3<Float>] = []
      var rights: [SIMD3<Float>] = []
      positions.reserveCapacity(segs + 1)
      tangents.reserveCapacity(segs + 1)
      rights.reserveCapacity(segs + 1)

      var totalLen: Float = 0.0
      for i in 0...segs {
         let u = Float(i) / Float(segs)
         let inv = 1.0 - u
         let p = (inv * inv * inv) * p0 + (3.0 * inv * inv * u) * p1 + (3.0 * inv * u * u) * p2 + (u * u * u) * p3
         let dt = (3.0 * inv * inv) * (p1 - p0) + (6.0 * inv * u) * (p2 - p1) + (3.0 * u * u) * (p3 - p2)
         let tan = safeNormalize(dt, fallback: horizDir)
         let right = safeNormalize(simd_cross(tan, SIMD3<Float>(0.0, 1.0, 0.0)), fallback: SIMD3<Float>(1.0, 0.0, 0.0))
         if i > 0 {
            totalLen += simd_length(p - positions[i - 1])
         }
         positions.append(p)
         tangents.append(tan)
         rights.append(right)
      }

      return SampledRoute(
         name: "link-\(from.slotIndex)-\(to.slotIndex)-\(tag)",
         isConduit: true,
         isClosed: false,
         width: width,
         laneType: laneType,
         isCongested: congested,
         positions: positions,
         tangents: tangents,
         rights: rights,
         totalLength: totalLen
      )
   }

   private static func buildTransparentConnectionGeometry(from routes: [SampledRoute]) -> (
      ribbonVertices: [HighwayRibbonVertex],
      ribbonIndices: [UInt32]
   ) {
      var ribbonVertices: [HighwayRibbonVertex] = []
      var ribbonIndices: [UInt32] = []

      for route in routes {
         let segs = route.positions.count - 1
         let halfW = route.width * 0.5
         let congestedFloat: Float = route.isCongested ? 1.0 : 0.0
         for angle: Float in [0.0, Float.pi * 0.5] {
            let ca = cos(angle)
            let sa = sin(angle)
            let baseV = UInt32(ribbonVertices.count)
            var accDist: Float = 0.0

            for i in 0...segs {
               if i > 0 {
                  accDist += simd_length(route.positions[i] - route.positions[i - 1])
               }
               let u = Float(i) / Float(segs)
               let p = route.positions[i]
               let t = route.tangents[i]
               let r = route.rights[i]
               let up = safeNormalize(simd_cross(r, t), fallback: SIMD3<Float>(0.0, 1.0, 0.0))
               let tIn = min(1.0, max(0.0, u / 0.14))
               let tOut = min(1.0, max(0.0, (1.0 - u) / 0.14))
               let sIn = tIn * tIn * (3.0 - 2.0 * tIn)
               let sOut = tOut * tOut * (3.0 - 2.0 * tOut)
               let taper = 0.45 + 0.55 * min(sIn, sOut)
               let axis = (r * ca + up * sa) * (halfW * taper)

               ribbonVertices.append(HighwayRibbonVertex(position: p - axis, routeU: u, uvAcross: 0.0, arcLength: accDist, laneType: route.laneType, congested: congestedFloat, isConduit: 1.0))
               ribbonVertices.append(HighwayRibbonVertex(position: p + axis, routeU: u, uvAcross: 1.0, arcLength: accDist, laneType: route.laneType, congested: congestedFloat, isConduit: 1.0))
            }

            for i in 0..<segs {
               let a = baseV + UInt32(i * 2)
               ribbonIndices.append(contentsOf: [a, a + 1, a + 3, a, a + 3, a + 2])
            }
         }
      }

      return (ribbonVertices, ribbonIndices)
   }

   // MARK: - Packet Fleet & Live Bottleneck Congestion Physics

   /// Parallel 3-strand cross-sectional offsets `(right, up)` for taut parabolic inter-node optical bundles.
   private static let conduitStrandOffsets: [(right: Float, up: Float)] = [
      (0.0, 0.24),
      (-0.34, -0.14),
      (0.34, -0.14)
   ]

   /// Creates the deterministic 1,500-packet fleet distributed across all suspended 5-fiber optical bus channels and 3-strand parabolic conduits.
   public static func buildPacketFleet(routes: [SampledRoute]) -> [PacketAgentSpec] {
      guard !routes.isEmpty else {
         return []
      }
      var rand = Mulberry32(seed: 990_042)
      let weights: [Float] = routes.map { route in
         if route.name == "grand-expressway" { return 3.2 }
         if route.name == "east-viaduct" { return 2.6 }
         if route.isCongested { return 2.3 }
         if !route.isConduit { return 1.9 }
         return 1.35
      }
      let totalWeight = weights.reduce(0.0, +)
      // Aligned dead-center with the 5 hairline laser-fiber tracks (x = 0.10, 0.30, 0.50, 0.70, 0.90)
      let busTrackFractions: [Float] = [-0.80, -0.40, 0.0, 0.40, 0.80]

      var fleet: [PacketAgentSpec] = []
      fleet.reserveCapacity(Self.packetCount)

      for idx in 0..<Self.packetCount {
         var pick = rand.nextFloat() * totalWeight
         var routeIndex = 0
         for k in 0..<weights.count {
            pick -= weights[k]
            if pick <= 0.0 {
               routeIndex = k
               break
            }
         }
         let route = routes[routeIndex]
         let trackIdx = route.isConduit ? (idx % 3) : (idx % 5)
         let direction: Float = route.isCongested
            ? (rand.nextFloat() < 0.84 ? 1.0 : -1.0)
            : (route.isConduit ? (trackIdx == 2 ? -1.0 : 1.0) : (trackIdx < 3 ? 1.0 : -1.0))

         let isBurst = (idx % 5) < 2
         let burstGroup = Float(idx / 6)
         let basePhase = isBurst
            ? (burstGroup * 0.193).truncatingRemainder(dividingBy: 1.0) + Float(idx % 6) * 0.011
            : rand.nextFloat()

         let colorType: Int
         if route.laneType < 0.5 {
            colorType = [0, 3, 1, 0, 2][trackIdx % 5]
         } else if route.laneType < 1.5 {
            colorType = [1, 0, 3, 2, 0][trackIdx % 5]
         } else {
            colorType = [0, 2, 3, 2, 0][trackIdx % 5]
         }

         let normalizedSpeed = (0.048 + rand.nextFloat() * 0.056)
            * (isBurst ? 1.28 : 1.0)
            * (160.0 / max(70.0, route.totalLength))

         let laneOffset: Float
         let yLift: Float
         if route.isConduit {
            let strand = Self.conduitStrandOffsets[trackIdx]
            laneOffset = strand.right
            yLift = strand.up
         } else {
            laneOffset = busTrackFractions[trackIdx] * (route.width * 0.5)
            yLift = 0.14
         }

         // Razor-thin, elongated long-exposure optical light-trails
         let pktLen: Float = route.isConduit
            ? (isBurst ? (10.5 + rand.nextFloat() * 8.0) : (6.8 + rand.nextFloat() * 6.2))
            : (isBurst ? (10.0 + rand.nextFloat() * 9.5) : (6.0 + rand.nextFloat() * 7.2))
         let pktWidth: Float = route.isConduit
            ? (isBurst ? (0.13 + rand.nextFloat() * 0.05) : (0.09 + rand.nextFloat() * 0.04))
            : (isBurst ? (0.16 + rand.nextFloat() * 0.06) : (0.11 + rand.nextFloat() * 0.05))

         fleet.append(
            PacketAgentSpec(
               routeIndex: routeIndex,
               laneOffset: laneOffset,
               direction: direction,
               phase: basePhase.truncatingRemainder(dividingBy: 1.0),
               speed: normalizedSpeed,
               length: pktLen,
               width: pktWidth,
               colorType: colorType,
               isCongestedRoute: route.isCongested,
               yLift: yLift,
               brightness: isBurst ? (1.55 + rand.nextFloat() * 0.75) : (0.95 + rand.nextFloat() * 0.65)
            )
         )
      }
      return fleet
   }

   /// Evaluates live packet positions, deceleration compression, and blazing amber-crimson bottleneck shift into `output` buffer.
   public static func updatePacketInstances(
      fleet: [PacketAgentSpec],
      routes: [SampledRoute],
      time: Float,
      palette: MetropolisPalette,
      bottleneckIntensity: Float,
      spikeAmp: Float,
      nightFactor: Float,
      output: inout [PacketInstance]
   ) {
      if output.count != fleet.count {
         output = Array(
            repeating: PacketInstance(
               position: .zero,
               length: 1.0,
               tangent: SIMD3<Float>(0.0, 0.0, 1.0),
               width: 0.12,
               color: palette.primary,
               boost: 1.0
            ),
            count: fleet.count
         )
      }

      let speedMultiplier = (1.0 + spikeAmp * 0.75) * (1.0 - nightFactor * 0.25)
      let activeBottleneck = min(1.0, max(0.0, bottleneckIntensity + spikeAmp * 0.45))

      for idx in 0..<fleet.count {
         let spec = fleet[idx]
         let route = routes[spec.routeIndex]

         var rawU = (spec.phase + time * spec.speed * spec.direction * speedMultiplier).truncatingRemainder(dividingBy: 1.0)
         if rawU < 0.0 {
            rawU += 1.0
         }

         var u = rawU
         var congestion: Float = 0.0
         var lengthScale: Float = 1.0
         if spec.isCongestedRoute && spec.direction > 0.0 && activeBottleneck > 0.01 {
            if rawU > 0.45 {
               let k = (rawU - 0.45) / 0.55
               let exponent = 1.0 + (0.92 + spikeAmp * 0.75) * activeBottleneck
               u = 0.45 + 0.55 * (1.0 - pow(1.0 - k, exponent))
               congestion = min(1.0, pow(k, 0.80) * activeBottleneck * 1.20)
               lengthScale = max(0.40, 1.0 - congestion * 0.54)
            }
         }

         let sample = route.sample(at: u)
         let worldPos: SIMD3<Float>
         if route.isConduit {
            let up = safeNormalize(simd_cross(sample.right, sample.tangent), fallback: SIMD3<Float>(0.0, 1.0, 0.0))
            let dockIn = min(1.0, max(0.0, u / 0.08))
            let dockOut = min(1.0, max(0.0, (1.0 - u) / 0.08))
            let sIn = dockIn * dockIn * (3.0 - 2.0 * dockIn)
            let sOut = dockOut * dockOut * (3.0 - 2.0 * dockOut)
            let pinch = 0.55 + 0.45 * min(sIn, sOut)
            worldPos = sample.position + sample.right * (spec.laneOffset * pinch) + up * (spec.yLift * pinch)
         } else {
            worldPos = SIMD3<Float>(
               sample.position.x + sample.right.x * spec.laneOffset,
               sample.position.y + spec.yLift,
               sample.position.z + sample.right.z * spec.laneOffset
            )
         }

         var color: SIMD3<Float>
         switch spec.colorType {
         case 0:
            color = palette.primary
         case 1:
            color = palette.secondary
         case 2:
            color = palette.amber
         case 3:
            color = palette.bright
         default:
            color = palette.crimson
         }

         if congestion > 0.01 {
            let hotAmber = SIMD3<Float>(
               max(palette.amber.x, 1.0),
               palette.amber.y * 0.85,
               palette.amber.z * 0.35
            )
            let blazingCrimson = SIMD3<Float>(
               palette.crimson.x * 1.48,
               palette.crimson.y * 0.65,
               palette.crimson.z * 0.32
            )
            let thermal = simd_mix(hotAmber, blazingCrimson, SIMD3<Float>(repeating: min(1.0, congestion * 1.25)))
            color = simd_mix(color, thermal, SIMD3<Float>(repeating: congestion))
         }

         // Closed orbital rings stay continuously lit; docked/horizon routes taper cleanly at ends
         let edgeFade: Float
         if route.isClosed {
            edgeFade = 1.0
         } else {
            let margin: Float = route.isConduit ? 0.06 : 0.04
            let tIn = min(1.0, max(0.0, u / margin))
            let tOut = min(1.0, max(0.0, (1.0 - u) / margin))
            let smoothIn = tIn * tIn * (3.0 - 2.0 * tIn)
            let smoothOut = tOut * tOut * (3.0 - 2.0 * tOut)
            edgeFade = smoothIn * smoothOut
         }

         let boost = spec.brightness
            * edgeFade
            * (1.30 + spikeAmp * 0.65 + congestion * 0.95)
            * (1.0 - nightFactor * 0.18)

         output[idx] = PacketInstance(
            position: worldPos,
            length: spec.length * lengthScale * (1.0 + spikeAmp * 0.25),
            tangent: sample.tangent * spec.direction,
            width: spec.width * (1.0 + congestion * 0.32),
            color: color,
            boost: boost
         )
      }
   }

   // MARK: - Private Hero Citadels & Route Builders

   private static func safeNormalize(_ v: SIMD3<Float>, fallback: SIMD3<Float>) -> SIMD3<Float> {
      let len = simd_length(v)
      return len > 1e-5 ? (v / len) : fallback
   }

   private static func appendWorkstationCitadel(to mb: inout CityMeshBuilder, h0: Float, ws: Float) {
      let id: Float = 1.0
      let role: Float = 1.0
      let hs: Float = h0 / 82.5

      mb.addBox(cx: 0.0, y0: 0.0, cz: 0.0, w: 14.8 * ws, h: 4.2 * hs, d: 14.8 * ws, bldId: id, role: role, towerH: h0, partType: 0.0, roofType: 1.0)
      mb.addBox(cx: 0.0, y0: 4.2 * hs, cz: 0.0, w: 16.8 * ws, h: 0.8 * hs, d: 16.8 * ws, bldId: id, role: role, towerH: h0, partType: 1.0, roofType: 1.0)
      mb.addBox(cx: 0.0, y0: 5.0 * hs, cz: 0.0, w: 16.0 * ws, h: 9.0 * hs, d: 16.0 * ws, bldId: id, role: role, towerH: h0, partType: 0.0, roofType: 1.0)
      mb.addBox(cx: 0.0, y0: 14.0 * hs, cz: 0.0, w: 16.6 * ws, h: 0.8 * hs, d: 16.6 * ws, bldId: id, role: role, towerH: h0, partType: 1.0, roofType: 1.0)
      mb.addBox(cx: 0.0, y0: 14.8 * hs, cz: 0.0, w: 12.8 * ws, h: 27.2 * hs, d: 12.8 * ws, bldId: id, role: role, towerH: h0, partType: 0.0, roofType: 1.0)
      mb.addBox(cx: 0.0, y0: 42.0 * hs, cz: 0.0, w: 11.8 * ws, h: 3.6 * hs, d: 11.8 * ws, bldId: id, role: role, towerH: h0, partType: 1.0, roofType: 1.0)
      mb.addBox(cx: 0.0, y0: 45.6 * hs, cz: 0.0, w: 10.4 * ws, h: 20.4 * hs, d: 10.4 * ws, bldId: id, role: role, towerH: h0, partType: 0.0, roofType: 1.0)
      mb.addBox(cx: 0.0, y0: 66.0 * hs, cz: 0.0, w: 10.8 * ws, h: 0.8 * hs, d: 10.8 * ws, bldId: id, role: role, towerH: h0, partType: 1.0, roofType: 1.0)
      mb.addBox(cx: 0.0, y0: 66.8 * hs, cz: 0.0, w: 8.0 * ws, h: 11.2 * hs, d: 8.0 * ws, bldId: id, role: role, towerH: h0, partType: 0.0, roofType: 1.0)

      mb.addParapetRim(cx: 0.0, y0: 78.0 * hs, cz: 0.0, w: 8.0 * ws, d: 8.0 * ws, wallH: 1.1 * hs, thickness: 0.42 * ws, bldId: id, role: role, towerH: h0)
      mb.addBox(cx: 0.0, y0: 78.0 * hs, cz: 0.0, w: 4.8 * ws, h: 4.5 * hs, d: 4.8 * ws, bldId: id, role: role, towerH: h0, partType: 1.0, roofType: 1.0)

      for sx: Float in [-1.0, 1.0] {
         for sz: Float in [-1.0, 1.0] {
            mb.addBox(cx: sx * 8.0 * ws, y0: 5.0 * hs, cz: sz * 8.0 * ws, w: 1.15 * ws, h: 8.92 * hs, d: 1.15 * ws, bldId: id, role: role, towerH: h0, partType: 1.0, roofType: 1.0)
            mb.addBox(cx: sx * 6.4 * ws, y0: 14.8 * hs, cz: sz * 6.4 * ws, w: 1.18 * ws, h: 27.12 * hs, d: 1.18 * ws, bldId: id, role: role, towerH: h0, partType: 1.0, roofType: 1.0)
            mb.addBox(cx: sx * 5.2 * ws, y0: 45.6 * hs, cz: sz * 5.2 * ws, w: 0.96 * ws, h: 20.32 * hs, d: 0.96 * ws, bldId: id, role: role, towerH: h0, partType: 1.0, roofType: 1.0)
            mb.addBox(cx: sx * 4.0 * ws, y0: 66.8 * hs, cz: sz * 4.0 * ws, w: 0.76 * ws, h: 11.12 * hs, d: 0.76 * ws, bldId: id, role: role, towerH: h0, partType: 1.0, roofType: 1.0)
         }
      }

      let coveFace = 6.4 * ws + 0.16
      for off: Float in [-2.6 * ws, 2.6 * ws] {
         mb.addBox(cx: off, y0: 15.2 * hs, cz: coveFace, w: 0.18, h: 26.4 * hs, d: 0.16, bldId: id, role: role, towerH: h0, partType: 3.0, roofType: 3.0)
         mb.addBox(cx: off, y0: 15.2 * hs, cz: -coveFace, w: 0.18, h: 26.4 * hs, d: 0.16, bldId: id, role: role, towerH: h0, partType: 3.0, roofType: 3.0)
         mb.addBox(cx: coveFace, y0: 15.2 * hs, cz: off, w: 0.16, h: 26.4 * hs, d: 0.18, bldId: id, role: role, towerH: h0, partType: 3.0, roofType: 3.0)
         mb.addBox(cx: -coveFace, y0: 15.2 * hs, cz: off, w: 0.16, h: 26.4 * hs, d: 0.18, bldId: id, role: role, towerH: h0, partType: 3.0, roofType: 3.0)
      }

      mb.addBox(cx: 0.0, y0: h0, cz: 0.0, w: 1.9 * ws, h: 2.6 * hs, d: 1.9 * ws, bldId: id, role: role, towerH: h0, partType: 1.0, roofType: 1.0)
      mb.addBox(cx: -1.5 * ws, y0: h0, cz: 0.45 * ws, w: 0.42, h: 13.5 * hs, d: 0.42, bldId: id, role: role, towerH: h0, partType: 2.0, roofType: 2.0)
      mb.addBox(cx: 1.5 * ws, y0: h0, cz: -0.45 * ws, w: 0.34, h: 10.2 * hs, d: 0.34, bldId: id, role: role, towerH: h0, partType: 2.0, roofType: 2.0)
   }

   private static func appendDarkHorseCitadel(to mb: inout CityMeshBuilder, cx: Float, cz: Float, h0: Float, ws: Float) {
      let id: Float = 2.0
      let role: Float = 2.0
      let hs: Float = h0 / 68.0

      mb.addTaperedBox(cx: cx, y0: 0.0, cz: cz, w0: 16.0 * ws, d0: 16.0 * ws, w1: 13.6 * ws, d1: 13.6 * ws, h: 18.0 * hs, bldId: id, role: role, towerH: h0, partType: 0.0, roofType: 1.0)
      mb.addTaperedBox(cx: cx, y0: 18.0 * hs, cz: cz, w0: 13.6 * ws, d0: 13.6 * ws, w1: 12.4 * ws, d1: 12.4 * ws, h: 16.0 * hs, bldId: id, role: role, towerH: h0, partType: 0.0, roofType: 1.0)
      mb.addBox(cx: cx, y0: 34.0 * hs, cz: cz, w: 11.4 * ws, h: 3.6 * hs, d: 11.4 * ws, bldId: id, role: role, towerH: h0, partType: 1.0, roofType: 1.0)
      mb.addTaperedBox(cx: cx, y0: 37.6 * hs, cz: cz, w0: 12.2 * ws, d0: 12.2 * ws, w1: 11.2 * ws, d1: 11.2 * ws, h: 15.6 * hs, bldId: id, role: role, towerH: h0, partType: 0.0, roofType: 1.0)
      mb.addBox(cx: cx, y0: 53.2 * hs, cz: cz, w: 12.2 * ws, h: 1.2 * hs, d: 12.2 * ws, bldId: id, role: role, towerH: h0, partType: 3.0, roofType: 3.0)
      mb.addBox(cx: cx, y0: 54.4 * hs, cz: cz, w: 11.2 * ws, h: 9.1 * hs, d: 11.2 * ws, bldId: id, role: role, towerH: h0, partType: 0.0, roofType: 1.0)

      mb.addParapetRim(cx: cx, y0: 63.5 * hs, cz: cz, w: 11.2 * ws, d: 11.2 * ws, wallH: 1.0 * hs, thickness: 0.44 * ws, bldId: id, role: role, towerH: h0)
      mb.addBox(cx: cx, y0: 63.5 * hs, cz: cz, w: 6.8 * ws, h: 4.5 * hs, d: 6.8 * ws, bldId: id, role: role, towerH: h0, partType: 1.0, roofType: 1.0)

      for s: Float in [-1.0, 1.0] {
         mb.addBox(cx: cx + s * 7.6 * ws, y0: 0.0, cz: cz, w: 1.1 * ws, h: 33.8 * hs, d: 4.0 * ws, bldId: id, role: role, towerH: h0, partType: 1.0, roofType: 1.0)
         mb.addBox(cx: cx, y0: 0.0, cz: cz + s * 7.6 * ws, w: 4.0 * ws, h: 33.8 * hs, d: 1.1 * ws, bldId: id, role: role, towerH: h0, partType: 1.0, roofType: 1.0)
      }

      mb.addBox(cx: cx - 1.6 * ws, y0: h0, cz: cz + 0.7 * ws, w: 0.48, h: 13.5 * hs, d: 0.48, bldId: id, role: role, towerH: h0, partType: 2.0, roofType: 2.0)
      mb.addBox(cx: cx + 2.0 * ws, y0: h0, cz: cz - 0.9 * ws, w: 0.34, h: 9.6 * hs, d: 0.34, bldId: id, role: role, towerH: h0, partType: 2.0, roofType: 2.0)
   }

   private static func appendGroguCitadel(to mb: inout CityMeshBuilder, cx: Float, cz: Float, h0: Float, ws: Float) {
      let id: Float = 3.0
      let role: Float = 3.0
      let hs: Float = h0 / 64.5

      mb.addTaperedBox(cx: cx, y0: 0.0, cz: cz, w0: 14.8 * ws, d0: 14.8 * ws, w1: 12.0 * ws, d1: 12.0 * ws, h: 22.0 * hs, bldId: id, role: role, towerH: h0, partType: 0.0, roofType: 1.0)
      mb.addBox(cx: cx, y0: 22.0 * hs, cz: cz, w: 11.6 * ws, h: 11.5 * hs, d: 11.6 * ws, bldId: id, role: role, towerH: h0, partType: 0.0, roofType: 1.0)
      mb.addBox(cx: cx, y0: 33.5 * hs, cz: cz, w: 10.6 * ws, h: 3.5 * hs, d: 10.6 * ws, bldId: id, role: role, towerH: h0, partType: 1.0, roofType: 1.0)
      mb.addBox(cx: cx, y0: 37.0 * hs, cz: cz, w: 11.4 * ws, h: 15.0 * hs, d: 11.4 * ws, bldId: id, role: role, towerH: h0, partType: 0.0, roofType: 1.0)
      mb.addBox(cx: cx, y0: 52.0 * hs, cz: cz, w: 9.4 * ws, h: 9.5 * hs, d: 9.4 * ws, bldId: id, role: role, towerH: h0, partType: 0.0, roofType: 1.0)

      mb.addParapetRim(cx: cx, y0: 61.5 * hs, cz: cz, w: 9.4 * ws, d: 9.4 * ws, wallH: 0.9 * hs, thickness: 0.40 * ws, bldId: id, role: role, towerH: h0)
      mb.addBox(cx: cx, y0: 61.5 * hs, cz: cz, w: 5.4 * ws, h: 3.0 * hs, d: 5.4 * ws, bldId: id, role: role, towerH: h0, partType: 1.0, roofType: 1.0)

      for sx: Float in [-1.0, 1.0] {
         for sz: Float in [-1.0, 1.0] {
            mb.addBox(cx: cx + sx * 5.95 * ws, y0: 22.0 * hs, cz: cz + sz * 5.95 * ws, w: 0.96 * ws, h: 11.42 * hs, d: 0.96 * ws, bldId: id, role: role, towerH: h0, partType: 1.0, roofType: 1.0)
            mb.addBox(cx: cx + sx * 5.85 * ws, y0: 37.0 * hs, cz: cz + sz * 5.85 * ws, w: 0.96 * ws, h: 14.92 * hs, d: 0.96 * ws, bldId: id, role: role, towerH: h0, partType: 1.0, roofType: 1.0)
         }
      }

      mb.addBox(cx: cx, y0: h0, cz: cz, w: 0.42, h: 13.5 * hs, d: 0.42, bldId: id, role: role, towerH: h0, partType: 2.0, roofType: 2.0)
   }

   private static func appendLoreCitadel(to mb: inout CityMeshBuilder, cx: Float, cz: Float, h0: Float, ws: Float) {
      let id: Float = 4.0
      let role: Float = 4.0
      let hs: Float = h0 / 62.0

      mb.addBox(cx: cx, y0: 0.0, cz: cz, w: 16.4 * ws, h: 16.0 * hs, d: 12.2 * ws, bldId: id, role: role, towerH: h0, partType: 0.0, roofType: 1.0)
      mb.addBox(cx: cx - 5.0 * ws, y0: 16.0 * hs, cz: cz, w: 5.4 * ws, h: 21.0 * hs, d: 9.8 * ws, bldId: id, role: role, towerH: h0, partType: 0.0, roofType: 1.0)
      mb.addBox(cx: cx, y0: 16.0 * hs, cz: cz, w: 4.4 * ws, h: 21.0 * hs, d: 8.2 * ws, bldId: id, role: role, towerH: h0, partType: 0.0, roofType: 1.0)
      mb.addBox(cx: cx + 5.0 * ws, y0: 16.0 * hs, cz: cz, w: 5.4 * ws, h: 21.0 * hs, d: 9.8 * ws, bldId: id, role: role, towerH: h0, partType: 0.0, roofType: 1.0)
      mb.addBox(cx: cx, y0: 37.0 * hs, cz: cz, w: 13.8 * ws, h: 3.4 * hs, d: 9.0 * ws, bldId: id, role: role, towerH: h0, partType: 1.0, roofType: 1.0)
      mb.addBox(cx: cx - 4.8 * ws, y0: 40.4 * hs, cz: cz, w: 5.0 * ws, h: 17.4 * hs, d: 9.2 * ws, bldId: id, role: role, towerH: h0, partType: 0.0, roofType: 1.0)
      mb.addBox(cx: cx, y0: 40.4 * hs, cz: cz, w: 4.4 * ws, h: 17.4 * hs, d: 7.8 * ws, bldId: id, role: role, towerH: h0, partType: 0.0, roofType: 1.0)
      mb.addBox(cx: cx + 4.8 * ws, y0: 40.4 * hs, cz: cz, w: 5.0 * ws, h: 17.4 * hs, d: 9.2 * ws, bldId: id, role: role, towerH: h0, partType: 0.0, roofType: 1.0)
      mb.addBox(cx: cx, y0: 57.8 * hs, cz: cz, w: 12.8 * ws, h: 4.2 * hs, d: 8.0 * ws, bldId: id, role: role, towerH: h0, partType: 1.0, roofType: 1.0)

      let coveFace = 4.1 * ws + 0.18
      mb.addBox(cx: cx, y0: 16.2 * hs, cz: cz + coveFace, w: 0.28, h: 20.6 * hs, d: 0.18, bldId: id, role: role, towerH: h0, partType: 3.0, roofType: 3.0)
      mb.addBox(cx: cx, y0: 16.2 * hs, cz: cz - coveFace, w: 0.28, h: 20.6 * hs, d: 0.18, bldId: id, role: role, towerH: h0, partType: 3.0, roofType: 3.0)

      mb.addBox(cx: cx - 1.2 * ws, y0: h0, cz: cz, w: 0.38, h: 12.8 * hs, d: 0.38, bldId: id, role: role, towerH: h0, partType: 2.0, roofType: 2.0)
      mb.addBox(cx: cx + 1.8 * ws, y0: h0, cz: cz, w: 0.32, h: 9.0 * hs, d: 0.32, bldId: id, role: role, towerH: h0, partType: 2.0, roofType: 2.0)
   }

   private static func appendDarthSteelLattice(to mb: inout CityMeshBuilder) {
      let id: Float = 5.0
      let role: Float = 5.0
      let cx: Float = 122.0
      let cz: Float = -64.0
      let h0: Float = 64.0
      mb.addBox(cx: cx, y0: 0.0, cz: cz, w: 12.0, h: 2.5, d: 12.0, bldId: id, role: role, towerH: h0, partType: 4.0, roofType: 4.0)

      let levels: [(y: Float, r: Float)] = [
         (2.5, 5.5),
         (12.5, 4.3),
         (23.0, 3.2),
         (33.5, 2.4),
         (44.0, 1.75),
         (53.0, 1.3),
         (60.0, 0.95),
         (64.0, 0.65)
      ]

      func corners(for level: (y: Float, r: Float)) -> [SIMD3<Float>] {
         [
            SIMD3<Float>(cx - level.r, level.y, cz - level.r),
            SIMD3<Float>(cx + level.r, level.y, cz - level.r),
            SIMD3<Float>(cx + level.r, level.y, cz + level.r),
            SIMD3<Float>(cx - level.r, level.y, cz + level.r)
         ]
      }

      for idx in 0..<(levels.count - 1) {
         let a = corners(for: levels[idx])
         let b = corners(for: levels[idx + 1])
         let legR = max(0.18, 0.36 - Float(idx) * 0.025)
         let braceR = max(0.11, 0.21 - Float(idx) * 0.012)
         for c in 0..<4 {
            let nextC = (c + 1) % 4
            mb.addBeam(from: a[c], to: b[c], radius: legR, bldId: id, role: role, towerH: h0, partType: 4.0)
            mb.addBeam(from: b[c], to: b[nextC], radius: braceR, bldId: id, role: role, towerH: h0, partType: 4.0)
            mb.addBeam(from: a[c], to: b[nextC], radius: braceR * 0.85, bldId: id, role: role, towerH: h0, partType: 4.0)
            mb.addBeam(from: a[nextC], to: b[c], radius: braceR * 0.85, bldId: id, role: role, towerH: h0, partType: 4.0)
         }
      }

      // Non-overlapping upper service platform & cruciform crossarms (split wings prevent center Z-fighting)
      mb.addBox(cx: cx, y0: 53.0, cz: cz, w: 5.2, h: 0.65, d: 5.2, bldId: id, role: role, towerH: h0, partType: 4.0, roofType: 4.0)
      mb.addBox(cx: cx, y0: 60.0, cz: cz, w: 7.2, h: 0.55, d: 1.5, bldId: id, role: role, towerH: h0, partType: 4.0, roofType: 4.0)
      mb.addBox(cx: cx, y0: 60.0, cz: cz + 2.175, w: 1.5, h: 0.55, d: 2.85, bldId: id, role: role, towerH: h0, partType: 4.0, roofType: 4.0)
      mb.addBox(cx: cx, y0: 60.0, cz: cz - 2.175, w: 1.5, h: 0.55, d: 2.85, bldId: id, role: role, towerH: h0, partType: 4.0, roofType: 4.0)
      mb.addBox(cx: cx, y0: 64.0, cz: cz, w: 0.36, h: 3.2, d: 0.36, bldId: id, role: role, towerH: h0, partType: 4.0, roofType: 4.0)
   }

   private struct RouteSpec {
      let name: String
      let isConduit: Bool
      let isClosed: Bool
      let width: Float
      let segments: Int
      let laneType: Float
      let isCongested: Bool
      let parabolicArchHeight: Float
      let points: [SIMD3<Float>]
   }

   private static func buildSampledRoutes() -> [SampledRoute] {
      let specs: [RouteSpec] = [
         // 1. Continuous horizon-to-horizon (-320..+320) Grand Optical Bus Channel
         RouteSpec(
            name: "grand-expressway",
            isConduit: false,
            isClosed: false,
            width: 5.4,
            segments: 160,
            laneType: 0.0,
            isCongested: false,
            parabolicArchHeight: 0.0,
            points: [
               SIMD3<Float>(-320.0, 15.0, 156.0),
               SIMD3<Float>(-220.0, 16.5, 118.0),
               SIMD3<Float>(-120.0, 18.0, 74.0),
               SIMD3<Float>(-36.0, 19.8, 44.0),
               SIMD3<Float>(14.0, 20.5, 34.0),
               SIMD3<Float>(54.0, 19.2, 58.0),
               SIMD3<Float>(126.0, 17.5, 96.0),
               SIMD3<Float>(225.0, 16.0, 132.0),
               SIMD3<Float>(320.0, 15.0, 164.0)
            ]
         ),
         // 2. Continuous horizon-to-horizon (-320..+320) Mid-Canyon Cross-Bus Channel
         RouteSpec(
            name: "east-viaduct",
            isConduit: false,
            isClosed: false,
            width: 4.8,
            segments: 160,
            laneType: 1.0,
            isCongested: false,
            parabolicArchHeight: 0.0,
            points: [
               SIMD3<Float>(-320.0, 16.0, 56.0),
               SIMD3<Float>(-210.0, 17.5, 44.0),
               SIMD3<Float>(-110.0, 19.2, 34.0),
               SIMD3<Float>(-34.0, 21.0, 28.0),
               SIMD3<Float>(18.0, 21.8, 24.0),
               SIMD3<Float>(70.0, 19.8, 26.0),
               SIMD3<Float>(140.0, 18.2, 34.0),
               SIMD3<Float>(230.0, 17.0, 44.0),
               SIMD3<Float>(320.0, 16.0, 54.0)
            ]
         ),
         // 3. Tower-docked Workstation -> Dark Horse suspended optical bus (cleanly docked into both tower shafts)
         RouteSpec(
            name: "ws-darkhorse-viaduct",
            isConduit: false,
            isClosed: false,
            width: 4.0,
            segments: 96,
            laneType: 2.0,
            isCongested: true,
            parabolicArchHeight: 0.0,
            points: [
               SIMD3<Float>(-6.8, 21.5, 2.0),
               SIMD3<Float>(-20.0, 22.5, 4.0),
               SIMD3<Float>(-40.0, 23.5, -1.5),
               SIMD3<Float>(-56.0, 24.0, -10.0),
               SIMD3<Float>(-65.0, 24.0, -16.0)
            ]
         ),
         // 4. Seamlessly closed continuous orbital optical bus ring (zero dead ends)
         RouteSpec(
            name: "rear-interchange-loop",
            isConduit: false,
            isClosed: true,
            width: 4.2,
            segments: 128,
            laneType: 1.0,
            isCongested: false,
            parabolicArchHeight: 0.0,
            points: [
               SIMD3<Float>(-22.0, 22.0, -18.0),
               SIMD3<Float>(-16.0, 23.5, -48.0),
               SIMD3<Float>(16.0, 24.5, -60.0),
               SIMD3<Float>(46.0, 23.5, -48.0),
               SIMD3<Float>(56.0, 22.0, -16.0),
               SIMD3<Float>(44.0, 21.2, 12.0),
               SIMD3<Float>(12.0, 21.2, 22.0),
               SIMD3<Float>(-16.0, 21.5, 10.0)
            ]
         ),
         // 5. Tower-docked Lore -> Dark Horse suspended optical bus (cleanly docked into both tower shafts)
         RouteSpec(
            name: "dh-lore-viaduct",
            isConduit: false,
            isClosed: false,
            width: 3.8,
            segments: 96,
            laneType: 2.0,
            isCongested: true,
            parabolicArchHeight: 0.0,
            points: [
               SIMD3<Float>(10.2, 23.8, -74.0),
               SIMD3<Float>(-12.0, 25.0, -68.0),
               SIMD3<Float>(-36.0, 25.2, -55.0),
               SIMD3<Float>(-56.0, 24.6, -40.0),
               SIMD3<Float>(-69.5, 24.0, -25.0)
            ]
         ),
         // 6 taut mathematically pure smooth parabolic inter-node 3-strand optical bundles (80 subdivisions)
         // Launching directly out of the physical brushed-titanium 3D docking collars (zero sine wobble)
         RouteSpec(
            name: "arc-ws-grogu-a",
            isConduit: true,
            isClosed: false,
            width: 1.1,
            segments: 80,
            laneType: 1.0,
            isCongested: false,
            parabolicArchHeight: 13.5,
            points: [
               SIMD3<Float>(8.55, 44.4, -2.0),
               SIMD3<Float>(62.95, 35.8, -15.6)
            ]
         ),
         RouteSpec(
            name: "arc-ws-grogu-b",
            isConduit: true,
            isClosed: false,
            width: 1.0,
            segments: 80,
            laneType: 0.0,
            isCongested: false,
            parabolicArchHeight: 7.5,
            points: [
               SIMD3<Float>(8.55, 43.0, 2.0),
               SIMD3<Float>(62.95, 34.4, -12.4)
            ]
         ),
         RouteSpec(
            name: "arc-ws-lore",
            isConduit: true,
            isClosed: false,
            width: 1.1,
            segments: 80,
            laneType: 0.0,
            isCongested: false,
            parabolicArchHeight: 14.0,
            points: [
               SIMD3<Float>(2.0, 44.2, -8.55),
               SIMD3<Float>(16.8, 38.8, -69.25)
            ]
         ),
         RouteSpec(
            name: "arc-lore-grogu",
            isConduit: true,
            isClosed: false,
            width: 1.0,
            segments: 80,
            laneType: 1.0,
            isCongested: false,
            parabolicArchHeight: 12.5,
            points: [
               SIMD3<Float>(27.35, 38.8, -74.6),
               SIMD3<Float>(68.6, 35.6, -21.05)
            ]
         ),
         RouteSpec(
            name: "arc-ws-darkhorse-a",
            isConduit: true,
            isClosed: false,
            width: 1.1,
            segments: 80,
            laneType: 2.0,
            isCongested: true,
            parabolicArchHeight: 13.5,
            points: [
               SIMD3<Float>(-8.55, 44.4, -2.0),
               SIMD3<Float>(-63.75, 36.4, -19.6)
            ]
         ),
         RouteSpec(
            name: "arc-ws-darkhorse-b",
            isConduit: true,
            isClosed: false,
            width: 1.0,
            segments: 80,
            laneType: 2.0,
            isCongested: true,
            parabolicArchHeight: 7.5,
            points: [
               SIMD3<Float>(-8.55, 43.0, 2.0),
               SIMD3<Float>(-63.75, 35.0, -16.4)
            ]
         )
      ]

      return specs.map { spec in
         var positions: [SIMD3<Float>] = []
         var tangents: [SIMD3<Float>] = []
         var rights: [SIMD3<Float>] = []
         positions.reserveCapacity(spec.segments + 1)
         tangents.reserveCapacity(spec.segments + 1)
         rights.reserveCapacity(spec.segments + 1)

         var totalLen: Float = 0.0
         for i in 0...spec.segments {
            let u = Float(i) / Float(spec.segments)
            let p: SIMD3<Float>
            let tan: SIMD3<Float>

            if spec.isConduit, spec.points.count >= 2 {
               // Mathematically pure smooth parabolic arc (zero wobble/inflection)
               let start = spec.points[0]
               let end = spec.points[spec.points.count - 1]
               let linear = simd_mix(start, end, SIMD3<Float>(repeating: u))
               let lift = 4.0 * u * (1.0 - u) * spec.parabolicArchHeight
               p = SIMD3<Float>(linear.x, linear.y + lift, linear.z)

               let dLinear = end - start
               let dLift = 4.0 * (1.0 - 2.0 * u) * spec.parabolicArchHeight
               tan = safeNormalize(
                  SIMD3<Float>(dLinear.x, dLinear.y + dLift, dLinear.z),
                  fallback: SIMD3<Float>(0.0, 0.0, 1.0)
               )
            } else {
               let uEval = (spec.isClosed && i == spec.segments) ? 0.0 : u
               p = catmullRom(points: spec.points, u: uEval, closed: spec.isClosed)
               let uA = spec.isClosed ? (uEval - 0.004) : max(0.0, uEval - 0.004)
               let uB = spec.isClosed ? (uEval + 0.004) : min(1.0, uEval + 0.004)
               let pA = catmullRom(points: spec.points, u: uA, closed: spec.isClosed)
               let pB = catmullRom(points: spec.points, u: uB, closed: spec.isClosed)
               tan = safeNormalize(pB - pA, fallback: SIMD3<Float>(0.0, 0.0, 1.0))
            }

            let right = safeNormalize(simd_cross(tan, SIMD3<Float>(0.0, 1.0, 0.0)), fallback: SIMD3<Float>(1.0, 0.0, 0.0))
            if i > 0 {
               totalLen += simd_length(p - positions[i - 1])
            }
            positions.append(p)
            tangents.append(tan)
            rights.append(right)
         }

         return SampledRoute(
            name: spec.name,
            isConduit: spec.isConduit,
            isClosed: spec.isClosed,
            width: spec.width,
            laneType: spec.laneType,
            isCongested: spec.isCongested,
            positions: positions,
            tangents: tangents,
            rights: rights,
            totalLength: totalLen
         )
      }
   }

   private static func buildHighwayGeometry(from routes: [SampledRoute]) -> (
      structVertices: [CityVertex],
      structIndices: [UInt32],
      ribbonVertices: [HighwayRibbonVertex],
      ribbonIndices: [UInt32]
   ) {
      var structBuilder = CityMeshBuilder()
      var ribbonVertices: [HighwayRibbonVertex] = []
      var ribbonIndices: [UInt32] = []

      for (routeIdx, route) in routes.enumerated() {
         let segmentCount = route.positions.count - 1
         let halfW = route.width * 0.5
         let isConduitFloat: Float = route.isConduit ? 1.0 : 0.0
         let congestedFloat: Float = route.isCongested ? 1.0 : 0.0

         if route.isConduit {
            // Taut 3-strand parallel hairline tubular optical laser bundle (radius ~0.18 core + tight Gaussian optical halo)
            let radialSides = 8
            let ringStride = radialSides + 1
            let strandRadii: [Float] = [0.18, 0.15, 0.15]
            let strandFracs: [Float] = [0.0, 0.5, 1.0]

            for (strandIdx, strandOffset) in Self.conduitStrandOffsets.enumerated() {
               let baseRadius = strandRadii[strandIdx]
               let strandFrac = strandFracs[strandIdx]
               let baseVertex = UInt32(ribbonVertices.count)
               var accDist: Float = 0.0

               for i in 0...segmentCount {
                  if i > 0 {
                     accDist += simd_length(route.positions[i] - route.positions[i - 1])
                  }
                  let u = Float(i) / Float(segmentCount)
                  let centerP = route.positions[i]
                  let tan = route.tangents[i]
                  let right = route.rights[i]
                  let up = safeNormalize(simd_cross(right, tan), fallback: SIMD3<Float>(0.0, 1.0, 0.0))

                  // Smooth pinch convergence cleanly into the brushed-titanium 3D optical docking collars
                  let dockIn = min(1.0, max(0.0, u / 0.08))
                  let dockOut = min(1.0, max(0.0, (1.0 - u) / 0.08))
                  let smoothIn = dockIn * dockIn * (3.0 - 2.0 * dockIn)
                  let smoothOut = dockOut * dockOut * (3.0 - 2.0 * dockOut)
                  let smoothDock = min(smoothIn, smoothOut)
                  let pinch = 0.55 + 0.45 * smoothDock
                  let p = centerP + right * (strandOffset.right * pinch) + up * (strandOffset.up * pinch)
                  let radius = baseRadius * (0.78 + 0.22 * smoothDock)

                  for s in 0...radialSides {
                     let theta = (Float(s) / Float(radialSides)) * Float.pi * 2.0
                     let radialDir = safeNormalize(right * cos(theta) + up * sin(theta), fallback: up)
                     let pos = p + radialDir * radius
                     ribbonVertices.append(
                        HighwayRibbonVertex(
                           position: pos,
                           routeU: u,
                           uvAcross: strandFrac,
                           arcLength: accDist,
                           laneType: route.laneType,
                           congested: congestedFloat,
                           isConduit: isConduitFloat,
                           tubeNormal: radialDir
                        )
                     )
                  }
               }

               for i in 0..<segmentCount {
                  let row0 = baseVertex + UInt32(i * ringStride)
                  let row1 = row0 + UInt32(ringStride)
                  for s in 0..<radialSides {
                     let sU = UInt32(s)
                     let a = row0 + sU
                     let b = row0 + sU + 1
                     let c = row1 + sU + 1
                     let d = row1 + sU
                     ribbonIndices.append(contentsOf: [a, b, c, a, c, d])
                  }
               }
            }
         } else {
            // 5-track razor-thin hairline optical laser ribbon hovering cleanly above the smoked-glass channel bed
            let baseVertex = UInt32(ribbonVertices.count)
            var accDist: Float = 0.0
            for i in 0...segmentCount {
               if i > 0 {
                  accDist += simd_length(route.positions[i] - route.positions[i - 1])
               }
               let u = Float(i) / Float(segmentCount)
               let p = route.positions[i]
               let r = route.rights[i]
               let lift: Float = 0.08
               let pL = SIMD3<Float>(p.x - r.x * halfW, p.y + lift, p.z - r.z * halfW)
               let pR = SIMD3<Float>(p.x + r.x * halfW, p.y + lift, p.z + r.z * halfW)

               ribbonVertices.append(
                  HighwayRibbonVertex(
                     position: pL,
                     routeU: u,
                     uvAcross: 0.0,
                     arcLength: accDist,
                     laneType: route.laneType,
                     congested: congestedFloat,
                     isConduit: isConduitFloat
                  )
               )
               ribbonVertices.append(
                  HighwayRibbonVertex(
                     position: pR,
                     routeU: u,
                     uvAcross: 1.0,
                     arcLength: accDist,
                     laneType: route.laneType,
                     congested: congestedFloat,
                     isConduit: isConduitFloat
                  )
               )
            }

            for i in 0..<segmentCount {
               let a = baseVertex + UInt32(i * 2)
               ribbonIndices.append(contentsOf: [a, a + 1, a + 3, a, a + 3, a + 2])
            }
         }

         if !route.isConduit {
            // Sleek suspended brushed-titanium & dark smoked-glass optical bus channel (height ~0.35, ZERO bridge piers!)
            let channelH: Float = 0.35
            let channelHW = halfW + 0.24
            let undersideHW = halfW + 0.04
            let railH: Float = 0.22
            let railW: Float = 0.14
            let flangeOut: Float = 0.06
            let channelId = Float(500 + routeIdx)

            var segArcDist: Float = 0.0
            for i in 0..<segmentCount {
               let p0 = route.positions[i]
               let p1 = route.positions[i + 1]
               let r0 = route.rights[i]
               let r1 = route.rights[i + 1]
               let segLen = simd_length(p1 - p0)
               let v0 = segArcDist
               let v1 = segArcDist + segLen
               segArcDist = v1

               // Razor-slim beveled optical tray (smoked-glass top bed + tapered brushed-titanium underside, height = 0.35)
               let l0t = p0 - r0 * channelHW
               let r0t = p0 + r0 * channelHW
               let l1t = p1 - r1 * channelHW
               let r1t = p1 + r1 * channelHW
               let down = SIMD3<Float>(0.0, -channelH, 0.0)
               let l0b = p0 - r0 * undersideHW + down
               let r0b = p0 + r0 * undersideHW + down
               let l1b = p1 - r1 * undersideHW + down
               let r1b = p1 + r1 * undersideHW + down

               let leftBevelN = safeNormalize(-r0 + SIMD3<Float>(0.0, -0.35, 0.0), fallback: -r0)
               let rightBevelN = safeNormalize(r0 + SIMD3<Float>(0.0, -0.35, 0.0), fallback: r0)

               structBuilder.addQuad(l0t, r0t, r1t, l1t, normal: SIMD3<Float>(0.0, 1.0, 0.0), u0: 0.0, v0: v0, u1: 1.0, v1: v1, bldId: channelId, role: 0.0, towerH: 22.0, partType: 1.0)
               structBuilder.addQuad(r0b, l0b, l1b, r1b, normal: SIMD3<Float>(0.0, -1.0, 0.0), u0: 0.0, v0: v0, u1: 1.0, v1: v1, bldId: channelId, role: 0.0, towerH: 22.0, partType: 1.0)
               structBuilder.addQuad(l0b, l0t, l1t, l1b, normal: leftBevelN, u0: 0.0, v0: v0, u1: 1.0, v1: v1, bldId: channelId, role: 0.0, towerH: 22.0, partType: 1.0)
               structBuilder.addQuad(r0t, r0b, r1b, r1t, normal: rightBevelN, u0: 0.0, v0: v0, u1: 1.0, v1: v1, bldId: channelId, role: 0.0, towerH: 22.0, partType: 1.0)

               // Slim dark brushed-titanium edge rails framing the smoked-glass optical channel
               let upRail = SIMD3<Float>(0.0, railH, 0.0)
               for side: Float in [-1.0, 1.0] {
                  let outerOff = channelHW
                  let innerOff = channelHW - railW
                  let flangeOff = channelHW + flangeOut
                  let s0OuterBot = p0 + r0 * (side * outerOff)
                  let s1OuterBot = p1 + r1 * (side * outerOff)
                  let s0OuterTop = p0 + r0 * (side * flangeOff) + upRail
                  let s1OuterTop = p1 + r1 * (side * flangeOff) + upRail
                  let s0InnerBot = p0 + r0 * (side * innerOff)
                  let s1InnerBot = p1 + r1 * (side * innerOff)
                  let s0InnerTop = s0InnerBot + upRail
                  let s1InnerTop = s1InnerBot + upRail
                  let outN = r0 * side
                  let inN = -outN

                  if side > 0.0 {
                     structBuilder.addQuad(s0InnerTop, s0OuterTop, s1OuterTop, s1InnerTop, normal: SIMD3<Float>(0.0, 1.0, 0.0), u0: 0.0, v0: v0, u1: 1.0, v1: v1, bldId: channelId, role: 0.0, towerH: 22.0, partType: 1.0)
                     structBuilder.addQuad(s0OuterTop, s0OuterBot, s1OuterBot, s1OuterTop, normal: outN, u0: 0.0, v0: v0, u1: 1.0, v1: v1, bldId: channelId, role: 0.0, towerH: 22.0, partType: 1.0)
                     structBuilder.addQuad(s0InnerBot, s0InnerTop, s1InnerTop, s1InnerBot, normal: inN, u0: 0.0, v0: v0, u1: 1.0, v1: v1, bldId: channelId, role: 0.0, towerH: 22.0, partType: 1.0)
                  } else {
                     structBuilder.addQuad(s0OuterTop, s0InnerTop, s1InnerTop, s1OuterTop, normal: SIMD3<Float>(0.0, 1.0, 0.0), u0: 0.0, v0: v0, u1: 1.0, v1: v1, bldId: channelId, role: 0.0, towerH: 22.0, partType: 1.0)
                     structBuilder.addQuad(s0OuterBot, s0OuterTop, s1OuterTop, s1OuterBot, normal: outN, u0: 0.0, v0: v0, u1: 1.0, v1: v1, bldId: channelId, role: 0.0, towerH: 22.0, partType: 1.0)
                     structBuilder.addQuad(s0InnerTop, s0InnerBot, s1InnerBot, s1InnerTop, normal: inN, u0: 0.0, v0: v0, u1: 1.0, v1: v1, bldId: channelId, role: 0.0, towerH: 22.0, partType: 1.0)
                  }
               }
            }
         }
      }

      return (structBuilder.vertices, structBuilder.indices, ribbonVertices, ribbonIndices)
   }
}

/// Internal mesh builder assembling batched city and viaduct primitives.
private struct CityMeshBuilder {
   var vertices: [CityVertex] = []
   var indices: [UInt32] = []

   mutating func addQuad(
      _ p0: SIMD3<Float>,
      _ p1: SIMD3<Float>,
      _ p2: SIMD3<Float>,
      _ p3: SIMD3<Float>,
      normal: SIMD3<Float>,
      u0: Float,
      v0: Float,
      u1: Float,
      v1: Float,
      bldId: Float,
      role: Float,
      towerH: Float,
      partType: Float
   ) {
      let base = UInt32(vertices.count)
      vertices.append(CityVertex(position: p0, buildingId: bldId, normal: normal, role: role, uv: SIMD2<Float>(u0, v0), towerHeight: towerH, partType: partType))
      vertices.append(CityVertex(position: p1, buildingId: bldId, normal: normal, role: role, uv: SIMD2<Float>(u1, v0), towerHeight: towerH, partType: partType))
      vertices.append(CityVertex(position: p2, buildingId: bldId, normal: normal, role: role, uv: SIMD2<Float>(u1, v1), towerHeight: towerH, partType: partType))
      vertices.append(CityVertex(position: p3, buildingId: bldId, normal: normal, role: role, uv: SIMD2<Float>(u0, v1), towerHeight: towerH, partType: partType))
      indices.append(contentsOf: [base, base + 1, base + 2, base, base + 2, base + 3])
   }

   mutating func addBox(
      cx: Float,
      y0: Float,
      cz: Float,
      w: Float,
      h: Float,
      d: Float,
      bldId: Float,
      role: Float,
      towerH: Float,
      partType: Float,
      roofType: Float
   ) {
      let hw = w * 0.5
      let hd = d * 0.5
      let y1 = y0 + h
      addQuad(
         SIMD3<Float>(cx - hw, y0, cz + hd), SIMD3<Float>(cx + hw, y0, cz + hd),
         SIMD3<Float>(cx + hw, y1, cz + hd), SIMD3<Float>(cx - hw, y1, cz + hd),
         normal: SIMD3<Float>(0.0, 0.0, 1.0), u0: 0.0, v0: y0, u1: w, v1: y1, bldId: bldId, role: role, towerH: towerH, partType: partType
      )
      addQuad(
         SIMD3<Float>(cx + hw, y0, cz - hd), SIMD3<Float>(cx - hw, y0, cz - hd),
         SIMD3<Float>(cx - hw, y1, cz - hd), SIMD3<Float>(cx + hw, y1, cz - hd),
         normal: SIMD3<Float>(0.0, 0.0, -1.0), u0: 0.0, v0: y0, u1: w, v1: y1, bldId: bldId, role: role, towerH: towerH, partType: partType
      )
      addQuad(
         SIMD3<Float>(cx + hw, y0, cz + hd), SIMD3<Float>(cx + hw, y0, cz - hd),
         SIMD3<Float>(cx + hw, y1, cz - hd), SIMD3<Float>(cx + hw, y1, cz + hd),
         normal: SIMD3<Float>(1.0, 0.0, 0.0), u0: 0.0, v0: y0, u1: d, v1: y1, bldId: bldId, role: role, towerH: towerH, partType: partType
      )
      addQuad(
         SIMD3<Float>(cx - hw, y0, cz - hd), SIMD3<Float>(cx - hw, y0, cz + hd),
         SIMD3<Float>(cx - hw, y1, cz + hd), SIMD3<Float>(cx - hw, y1, cz - hd),
         normal: SIMD3<Float>(-1.0, 0.0, 0.0), u0: 0.0, v0: y0, u1: d, v1: y1, bldId: bldId, role: role, towerH: towerH, partType: partType
      )
      addQuad(
         SIMD3<Float>(cx - hw, y1, cz + hd), SIMD3<Float>(cx + hw, y1, cz + hd),
         SIMD3<Float>(cx + hw, y1, cz - hd), SIMD3<Float>(cx - hw, y1, cz - hd),
         normal: SIMD3<Float>(0.0, 1.0, 0.0), u0: 0.0, v0: 0.0, u1: w, v1: d, bldId: bldId, role: role, towerH: towerH, partType: roofType
      )
   }

   mutating func addTaperedBox(
      cx: Float,
      y0: Float,
      cz: Float,
      w0: Float,
      d0: Float,
      w1: Float,
      d1: Float,
      h: Float,
      bldId: Float,
      role: Float,
      towerH: Float,
      partType: Float,
      roofType: Float
   ) {
      let hw0 = w0 * 0.5
      let hd0 = d0 * 0.5
      let hw1 = w1 * 0.5
      let hd1 = d1 * 0.5
      let y1 = y0 + h
      let nF = simd_normalize(SIMD3<Float>(0.0, hd0 - hd1, h))
      let nB = simd_normalize(SIMD3<Float>(0.0, hd0 - hd1, -h))
      let nR = simd_normalize(SIMD3<Float>(h, hw0 - hw1, 0.0))
      let nL = simd_normalize(SIMD3<Float>(-h, hw0 - hw1, 0.0))

      addQuad(
         SIMD3<Float>(cx - hw0, y0, cz + hd0), SIMD3<Float>(cx + hw0, y0, cz + hd0),
         SIMD3<Float>(cx + hw1, y1, cz + hd1), SIMD3<Float>(cx - hw1, y1, cz + hd1),
         normal: nF, u0: 0.0, v0: y0, u1: w0, v1: y1, bldId: bldId, role: role, towerH: towerH, partType: partType
      )
      addQuad(
         SIMD3<Float>(cx + hw0, y0, cz - hd0), SIMD3<Float>(cx - hw0, y0, cz - hd0),
         SIMD3<Float>(cx - hw1, y1, cz - hd1), SIMD3<Float>(cx + hw1, y1, cz - hd1),
         normal: nB, u0: 0.0, v0: y0, u1: w0, v1: y1, bldId: bldId, role: role, towerH: towerH, partType: partType
      )
      addQuad(
         SIMD3<Float>(cx + hw0, y0, cz + hd0), SIMD3<Float>(cx + hw0, y0, cz - hd0),
         SIMD3<Float>(cx + hw1, y1, cz - hd1), SIMD3<Float>(cx + hw1, y1, cz + hd1),
         normal: nR, u0: 0.0, v0: y0, u1: d0, v1: y1, bldId: bldId, role: role, towerH: towerH, partType: partType
      )
      addQuad(
         SIMD3<Float>(cx - hw0, y0, cz - hd0), SIMD3<Float>(cx - hw0, y0, cz + hd0),
         SIMD3<Float>(cx - hw1, y1, cz + hd1), SIMD3<Float>(cx - hw1, y1, cz - hd1),
         normal: nL, u0: 0.0, v0: y0, u1: d0, v1: y1, bldId: bldId, role: role, towerH: towerH, partType: partType
      )
      addQuad(
         SIMD3<Float>(cx - hw1, y1, cz + hd1), SIMD3<Float>(cx + hw1, y1, cz + hd1),
         SIMD3<Float>(cx + hw1, y1, cz - hd1), SIMD3<Float>(cx - hw1, y1, cz - hd1),
         normal: SIMD3<Float>(0.0, 1.0, 0.0), u0: 0.0, v0: 0.0, u1: w1, v1: d1, bldId: bldId, role: role, towerH: towerH, partType: roofType
      )
   }

   mutating func addBeam(
      from a: SIMD3<Float>,
      to b: SIMD3<Float>,
      radius r: Float,
      bldId: Float,
      role: Float,
      towerH: Float,
      partType: Float
   ) {
      let dir = b - a
      let len = simd_length(dir)
      guard len > 1e-4 else {
         return
      }
      let t = dir / len
      let up = abs(t.y) > 0.92 ? SIMD3<Float>(1.0, 0.0, 0.0) : SIMD3<Float>(0.0, 1.0, 0.0)
      let u = simd_normalize(simd_cross(up, t)) * r
      let v = simd_normalize(simd_cross(t, u)) * r

      let ca = [a + u + v, a - u + v, a - u - v, a + u - v]
      let cb = [b + u + v, b - u + v, b - u - v, b + u - v]
      let normals = [
         simd_normalize(v),
         simd_normalize(-u),
         simd_normalize(-v),
         simd_normalize(u)
      ]

      for i in 0..<4 {
         let nextI = (i + 1) % 4
         addQuad(ca[i], ca[nextI], cb[nextI], cb[i], normal: normals[i], u0: 0.0, v0: 0.0, u1: r * 2.0, v1: len, bldId: bldId, role: role, towerH: towerH, partType: partType)
      }
   }

   /// Adds a 4-sided perimeter rooftop parapet rim framing a recessed roof well.
   mutating func addParapetRim(
      cx: Float,
      y0: Float,
      cz: Float,
      w: Float,
      d: Float,
      wallH: Float,
      thickness: Float,
      bldId: Float,
      role: Float,
      towerH: Float
   ) {
      let halfW = w * 0.5
      let halfD = d * 0.5
      let t = min(thickness, min(w, d) * 0.25)
      let innerD = max(0.2, d - t * 2.0)
      addBox(cx: cx, y0: y0, cz: cz + halfD - t * 0.5, w: w, h: wallH, d: t, bldId: bldId, role: role, towerH: towerH, partType: 1.0, roofType: 1.0)
      addBox(cx: cx, y0: y0, cz: cz - halfD + t * 0.5, w: w, h: wallH, d: t, bldId: bldId, role: role, towerH: towerH, partType: 1.0, roofType: 1.0)
      addBox(cx: cx + halfW - t * 0.5, y0: y0, cz: cz, w: t, h: wallH, d: innerD, bldId: bldId, role: role, towerH: towerH, partType: 1.0, roofType: 1.0)
      addBox(cx: cx - halfW + t * 0.5, y0: y0, cz: cz, w: t, h: wallH, d: innerD, bldId: bldId, role: role, towerH: towerH, partType: 1.0, roofType: 1.0)
   }

   /// Adds a physical 3D brushed-titanium optical docking housing + stepped bezel + glowing aperture collar
   /// protruding cleanly outward along an axis-aligned horizontal facade normal (zero overlap).
   mutating func addOpticalDockingPort(
      anchor: SIMD3<Float>,
      outwardNormal: SIMD3<Float>,
      bldId: Float,
      role: Float,
      towerH: Float
   ) {
      let alongX = abs(outwardNormal.x) >= abs(outwardNormal.z)

      func addPortSegment(offsetStart: Float, depth: Float, spanWidth: Float, height: Float, partType: Float) {
         let center = anchor + outwardNormal * (offsetStart + depth * 0.5)
         let w = alongX ? depth : spanWidth
         let d = alongX ? spanWidth : depth
         addBox(
            cx: center.x,
            y0: center.y - height * 0.5,
            cz: center.z,
            w: w,
            h: height,
            d: d,
            bldId: bldId,
            role: role,
            towerH: towerH,
            partType: partType,
            roofType: partType
         )
      }

      // 1. Main cantilevered brushed-titanium housing shroud (0.0 .. 1.25)
      addPortSegment(offsetStart: 0.0, depth: 1.25, spanWidth: 2.10, height: 1.65, partType: 1.0)
      // 2. Stepped outer titanium docking collar bezel (1.25 .. 1.70)
      addPortSegment(offsetStart: 1.25, depth: 0.45, spanWidth: 1.62, height: 1.22, partType: 1.0)
      // 3. Glowing optical aperture receiver seated cleanly inside bezel (1.70 .. 1.98)
      addPortSegment(offsetStart: 1.70, depth: 0.28, spanWidth: 1.08, height: 0.78, partType: 3.0)
   }
}

import CoreGraphics
import Foundation
import simd

/// Camera choreography presets matching the approved v2 Grand Mainframe Metropolis.
public enum MetropolisCameraMode: String, CaseIterable, Codable, Sendable, Equatable {
   /// 64-second cinematic loop: Grand Aerial Vista -> East Sweep -> Glass Canyon -> Dark Horse Climb.
   case flythrough
   /// Continuous high-altitude orbital vista showing all hero citadels.
   case aerial
   /// Low-altitude glass canyon corridor cruise.
   case canyon
   /// Apple TV Aerial-inspired ultra-smooth slow telephoto drift parallel to the waterfront skyline.
   case aerialDrift = "aerial_drift"
   /// Apple TV Aerial-inspired low-over-water coastal ocean approach gliding toward the illuminated skyline.
   case coastalApproach = "coastal_approach"
   /// Automatically cross-blends smoothly across all 5 cinematic camera paths every 45 seconds.
   case autoShowcase = "auto_showcase"

   /// Human-readable display title.
   public var displayName: String {
      switch self {
      case .flythrough:
         return "Metropolis Flythrough"
      case .aerial:
         return "Grand Aerial Orbit"
      case .canyon:
         return "Canyon Dive"
      case .aerialDrift:
         return "Aerial Slow Drift (Apple TV)"
      case .coastalApproach:
         return "Coastal Ocean Approach (Apple TV)"
      case .autoShowcase:
         return "Auto Showcase (All Styles)"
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
   /// Minimum display extent and multi-monitor roaming band heuristics.
   private enum Constants {
      static let minScreenDimension: Float = 16.0
      static let stackedHeightRatio: Float = 1.6
      static let stackedWidthRatio: Float = 1.25
      static let sharedBandMinHeightRatio: Float = 0.60
   }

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
      let safeW = max(Constants.minScreenDimension, width)
      let safeH = max(Constants.minScreenDimension, height)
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

      /// Converts one AppKit Y-up display frame into normalized top-down virtual desktop coordinates.
      func toTopDown(_ frame: CGRect) -> DisplayRect {
         DisplayRect(
            x: Float(frame.minX - minX),
            y: Float(maxY - frame.maxY),
            width: max(Constants.minScreenDimension, Float(frame.width)),
            height: max(Constants.minScreenDimension, Float(frame.height))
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
      var maxX = currentScreen.x + max(Constants.minScreenDimension, currentScreen.width)
      var maxY = currentScreen.y + max(Constants.minScreenDimension, currentScreen.height)
      for s in screens {
         minX = min(minX, s.x)
         minY = min(minY, s.y)
         maxX = max(maxX, s.x + max(Constants.minScreenDimension, s.width))
         maxY = max(maxY, s.y + max(Constants.minScreenDimension, s.height))
      }

      let virtualW = max(Constants.minScreenDimension, maxX - minX)
      let virtualH = max(Constants.minScreenDimension, maxY - minY)
      let refW = max(Constants.minScreenDimension, primaryScreen.width)
      let refH = max(Constants.minScreenDimension, primaryScreen.height)
      let primaryRelX = primaryScreen.x - minX
      let primaryRelY = primaryScreen.y - minY

      let roamX: Float
      let roamY: Float
      let roamW: Float
      let roamH: Float
      if virtualH > refH * Constants.stackedHeightRatio && virtualW <= refW * Constants.stackedWidthRatio {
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
            let relH = max(Constants.minScreenDimension, s.height)
            sharedTop = max(sharedTop, relTop)
            sharedBottom = min(sharedBottom, relTop + relH)
            minScreenH = min(minScreenH, relH)
         }
         let sharedH = sharedBottom - sharedTop
         if sharedH >= minScreenH * Constants.sharedBandMinHeightRatio {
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
         screenWidth: max(Constants.minScreenDimension, currentScreen.width),
         screenHeight: max(Constants.minScreenDimension, currentScreen.height),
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

/// Architectural silhouette archetype selected dynamically from each host's hardware capabilities.
public enum BuildingStyle: Int, Sendable, Equatable {
   /// Stepped flagship tower with structural pilasters, twin spires, and subtle vertical light coves.
   case flagshipCitadel = 0
   /// Tapered heavy compute monolith for high-GPU / high-VRAM machines.
   case computeMonolith = 1
   /// Sleek faceted crystalline stepped spire for compact or balanced hosts.
   case crystallineSpire = 2
   /// Tri-wing gateway hub with broad flanking Curtain-Wall shafts for high-core-count hosts.
   case gatewayFortress = 3
   /// Broad fortified storage bastion with deep terraced podiums for multi-TB archive/NAS hosts.
   case storageBastion = 4
   /// Modern tiered setback curtain-wall skyscraper for general-purpose peer workstations.
   case setbackCurtainTower = 5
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
   /// Default baseline horizontal footprint radius in world units for a reference fleet citadel.
   public static let defaultRadius: Float = 9.5

   /// Architectural slot index (`0..15` for fleet towers, `100..106` for satellite parcels).
   public let slotIndex: Int
   /// Hardware-driven architectural silhouette archetype for this tower.
   public let buildingStyle: BuildingStyle
   /// Shader role identifier (`1.0` primary .. `5.0` offline lattice).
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
   /// Normalized live CPU utilization in `[0, 1]`.
   public let cpuLoad: Float
   /// Normalized live GPU utilization in `[0, 1]`.
   public let gpuLoad: Float
   /// True when this node reports GPU telemetry.
   public let hasGpu: Bool
   /// Normalized live RAM utilization in `[0, 1]`.
   public let ramLoad: Float
   /// Normalized logarithmic RAM working-set activity in `[0, 1]`.
   public let ramActivity: Float
   /// Total physical RAM in GiB.
   public let ramTotalGb: Float
   /// Estimated aggregate network link capability in Gbps.
   public let netLinkGbps: Float
   /// Normalized logarithmic network receive activity in `[0, 1]`.
   public let netRxActivity: Float
   /// Normalized logarithmic network transmit activity in `[0, 1]`.
   public let netTxActivity: Float
   /// Normalized peak network traffic activity in `[0, 1]`.
   public let netActivity: Float
   /// Total SSD/NVMe storage capacity in GiB.
   public let ssdTotalGb: Float
   /// Normalized SSD/NVMe capacity used in `[0, 1]`.
   public let ssdUsedLoad: Float
   /// Normalized logarithmic SSD/NVMe I/O activity in `[0, 1]`.
   public let ssdActivity: Float
   /// Total spinning HDD capacity in GiB (`0` when absent).
   public let hddTotalGb: Float
   /// Normalized HDD capacity used in `[0, 1]`.
   public let hddUsedLoad: Float
   /// Normalized logarithmic HDD I/O activity in `[0, 1]`.
   public let hddActivity: Float
   /// Fixed satellite parcel index (`0..6`), or `-1` for main fleet citadels.
   public let satelliteParcelIndex: Int
   /// Normalized ocean emergence progress in `[0, 1]`.
   public let lifecycleElevation: Float
   /// Normalized interior illumination power level in `[0, 1]`.
   public let powerLevel: Float
   /// Normalized weathering, rust, and erosion factor in `[0, 1]`.
   public let decayFactor: Float
   /// Smooth vertical height multiplier driven by subagents.
   public let heightScale: Float
   /// Temporary ocean surge-wake foam boost in `[0, 1]`.
   public let surgeWake: Float
   /// Settling tilt around world X axis in radians.
   public let tiltX: Float
   /// Settling tilt around world Z axis in radians.
   public let tiltZ: Float
   /// World-space vertical emergence/submersion offset.
   public let sinkOffsetY: Float
   /// Misty inter-building conduit opacity in `[0, 1]`.
   public let linkOpacity: Float
   /// Floating 3D callout opacity in `[0, 1]`.
   public let calloutOpacity: Float

   /// True when this binding represents a satellite workload or Local LLM service pavilion.
   public var isSatellite: Bool {
      satelliteParcelIndex >= 0 || slotIndex >= MetropolisSceneMath.satelliteSlotBaseIndex
   }

   /// Live world-space roof height accounting for subagent scale gliding and ocean emergence/submersion offset.
   public var effectiveRoofHeight: Float {
      isSatellite ? max(0.0, height * heightScale + sinkOffsetY) : height
   }

   /// Live world-space spire tip elevation used for 3D callout anchoring and ray occlusion testing.
   public var effectiveSpireTop: Float {
      isSatellite ? max(0.0, spireTop * heightScale + sinkOffsetY) : spireTop
   }

   /// Creates a `HeroCitadelBinding`.
   public init(
      slotIndex: Int,
      buildingStyle: BuildingStyle = .flagshipCitadel,
      shaderRole: Float,
      position: SIMD3<Float>,
      height: Float,
      spireTop: Float,
      radius: Float = HeroCitadelBinding.defaultRadius,
      displayName: String,
      metricsSummary: String,
      tone: HeroCitadelTone,
      normalizedLoad: Float,
      isOffline: Bool,
      isStandby: Bool = false,
      isBottlenecked: Bool,
      cpuLoad: Float = 0.0,
      gpuLoad: Float = 0.0,
      hasGpu: Bool = false,
      ramLoad: Float = 0.0,
      ramActivity: Float = 0.0,
      ramTotalGb: Float = 0.0,
      netLinkGbps: Float = 0.0,
      netRxActivity: Float = 0.0,
      netTxActivity: Float = 0.0,
      netActivity: Float = 0.0,
      ssdTotalGb: Float = 0.0,
      ssdUsedLoad: Float = 0.0,
      ssdActivity: Float = 0.0,
      hddTotalGb: Float = 0.0,
      hddUsedLoad: Float = 0.0,
      hddActivity: Float = 0.0,
      satelliteParcelIndex: Int = -1,
      lifecycleElevation: Float = 1.0,
      powerLevel: Float = 1.0,
      decayFactor: Float = 0.0,
      heightScale: Float = 1.0,
      surgeWake: Float = 0.0,
      tiltX: Float = 0.0,
      tiltZ: Float = 0.0,
      sinkOffsetY: Float = 0.0,
      linkOpacity: Float = 1.0,
      calloutOpacity: Float = 1.0
   ) {
      self.slotIndex = slotIndex
      self.buildingStyle = buildingStyle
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
      self.cpuLoad = cpuLoad
      self.gpuLoad = gpuLoad
      self.hasGpu = hasGpu
      self.ramLoad = ramLoad
      self.ramActivity = ramActivity
      self.ramTotalGb = ramTotalGb
      self.netLinkGbps = netLinkGbps
      self.netRxActivity = netRxActivity
      self.netTxActivity = netTxActivity
      self.netActivity = netActivity
      self.ssdTotalGb = ssdTotalGb
      self.ssdUsedLoad = ssdUsedLoad
      self.ssdActivity = ssdActivity
      self.hddTotalGb = hddTotalGb
      self.hddUsedLoad = hddUsedLoad
      self.hddActivity = hddActivity
      self.satelliteParcelIndex = satelliteParcelIndex
      self.lifecycleElevation = lifecycleElevation
      self.powerLevel = powerLevel
      self.decayFactor = decayFactor
      self.heightScale = heightScale
      self.surgeWake = surgeWake
      self.tiltX = tiltX
      self.tiltZ = tiltZ
      self.sinkOffsetY = sinkOffsetY
      self.linkOpacity = linkOpacity
      self.calloutOpacity = calloutOpacity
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
   /// Route sampling boundary constants.
   private enum Constants {
      static let maxNormalizedParam: Float = 0.99999
   }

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
      let clamped = min(Constants.maxNormalizedParam, max(0.0, u))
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
   /// Bit-mixing constants defining the canonical Mulberry32 generator sequence.
   private enum Constants {
      static let stateIncrement: UInt32 = 0x6D2B79F5
      static let shiftA: UInt32 = 15
      static let shiftB: UInt32 = 7
      static let mixConstant: UInt32 = 61
      static let shiftC: UInt32 = 14
      static let uint32Range: Float = 4_294_967_296.0
   }

   private var state: UInt32

   /// Initializes the generator with an explicit seed.
   public init(seed: UInt32) {
      self.state = seed
   }

   /// Returns the next deterministic uniform float in `[0, 1)`.
   public mutating func nextFloat() -> Float {
      state = state &+ Constants.stateIncrement
      var t = (state ^ (state >> Constants.shiftA)) &* (1 | state)
      t = (t &+ ((t ^ (t >> Constants.shiftB)) &* (Constants.mixConstant | t))) ^ t
      let value = t ^ (t >> Constants.shiftC)
      return Float(value) / Constants.uint32Range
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
   /// Far projection plane covering the entire real-entity constellation, Internet Moon, and zoomed-out panoramic vistas.
   public static let defaultFarPlane: Float = 1_400.0
   /// Maximum concurrent fleet host towers placed in the concentric harbor layout.
   public static let maxFleetTowerSlots: Int = 16
   /// Maximum number of ocean collision footprint primitives packed per frame.
   public static let maxOceanFootprints: Int = 64
   /// World-space celestial anchor of the bright cloud-veiled Internet Moon receiving skyward optical uplink wisps.
   public static let internetMoonWorldPos = SIMD3<Float>(-52.0, 212.0, -560.0)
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

   /// The 16 concentric harbor fleet anchors (minimum 46.9m spacing) matching Windows Direct3D 11 (`MetropolisSceneBuilder.cs`).
   public static let fleetAnchors: [HeroAnchor] = [
      HeroAnchor(slotIndex: 0, shaderRole: 1.0, position: SIMD3<Float>(0.0, 0.0, 0.0), height: 82.0, spireTop: 98.0, exclusionRadius: 11.5, defaultName: "NODE-01", defaultTone: .accent),
      HeroAnchor(slotIndex: 1, shaderRole: 2.0, position: SIMD3<Float>(-66.0, 0.0, -18.0), height: 68.0, spireTop: 84.0, exclusionRadius: 11.0, defaultName: "NODE-02", defaultTone: .crimson),
      HeroAnchor(slotIndex: 2, shaderRole: 3.0, position: SIMD3<Float>(64.0, 0.0, -16.0), height: 64.0, spireTop: 80.0, exclusionRadius: 9.0, defaultName: "NODE-03", defaultTone: .secondary),
      HeroAnchor(slotIndex: 3, shaderRole: 4.0, position: SIMD3<Float>(16.0, 0.0, -72.0), height: 62.0, spireTop: 75.0, exclusionRadius: 10.5, defaultName: "NODE-04", defaultTone: .amber),
      HeroAnchor(slotIndex: 4, shaderRole: 5.0, position: SIMD3<Float>(-48.0, 0.0, -68.0), height: 58.0, spireTop: 70.0, exclusionRadius: 8.5, defaultName: "NODE-05", defaultTone: .secondary),
      HeroAnchor(slotIndex: 5, shaderRole: 3.0, position: SIMD3<Float>(96.0, 0.0, -58.0), height: 56.0, spireTop: 68.0, exclusionRadius: 8.5, defaultName: "NODE-06", defaultTone: .secondary),
      HeroAnchor(slotIndex: 6, shaderRole: 4.0, position: SIMD3<Float>(-96.0, 0.0, -54.0), height: 56.0, spireTop: 68.0, exclusionRadius: 8.5, defaultName: "NODE-07", defaultTone: .amber),
      HeroAnchor(slotIndex: 7, shaderRole: 3.0, position: SIMD3<Float>(-16.0, 0.0, -108.0), height: 54.0, spireTop: 66.0, exclusionRadius: 8.5, defaultName: "NODE-08", defaultTone: .accent),
      HeroAnchor(slotIndex: 8, shaderRole: 4.0, position: SIMD3<Float>(56.0, 0.0, -100.0), height: 54.0, spireTop: 66.0, exclusionRadius: 8.5, defaultName: "NODE-09", defaultTone: .secondary),
      HeroAnchor(slotIndex: 9, shaderRole: 3.0, position: SIMD3<Float>(-126.0, 0.0, -10.0), height: 52.0, spireTop: 64.0, exclusionRadius: 8.2, defaultName: "NODE-10", defaultTone: .amber),
      HeroAnchor(slotIndex: 10, shaderRole: 4.0, position: SIMD3<Float>(124.0, 0.0, -8.0), height: 52.0, spireTop: 64.0, exclusionRadius: 8.2, defaultName: "NODE-11", defaultTone: .secondary),
      HeroAnchor(slotIndex: 11, shaderRole: 3.0, position: SIMD3<Float>(-86.0, 0.0, -110.0), height: 52.0, spireTop: 64.0, exclusionRadius: 8.2, defaultName: "NODE-12", defaultTone: .accent),
      HeroAnchor(slotIndex: 12, shaderRole: 4.0, position: SIMD3<Float>(114.0, 0.0, -106.0), height: 52.0, spireTop: 64.0, exclusionRadius: 8.2, defaultName: "NODE-13", defaultTone: .amber),
      HeroAnchor(slotIndex: 13, shaderRole: 3.0, position: SIMD3<Float>(22.0, 0.0, -142.0), height: 50.0, spireTop: 62.0, exclusionRadius: 8.0, defaultName: "NODE-14", defaultTone: .secondary),
      HeroAnchor(slotIndex: 14, shaderRole: 4.0, position: SIMD3<Float>(-48.0, 0.0, -144.0), height: 50.0, spireTop: 62.0, exclusionRadius: 8.0, defaultName: "NODE-15", defaultTone: .accent),
      HeroAnchor(slotIndex: 15, shaderRole: 3.0, position: SIMD3<Float>(-134.0, 0.0, -86.0), height: 50.0, spireTop: 62.0, exclusionRadius: 8.0, defaultName: "NODE-16", defaultTone: .secondary)
   ]

   /// The 5 inner iconic hero citadel anchors preserved for compatibility and spline framing tests.
   public static let heroAnchors: [HeroAnchor] = Array(fleetAnchors.prefix(5))

   /// Diagonal volumetric god-ray shafts positioned behind the flagship citadel.
   public static let godRays: [GodRaySpec] = [
      GodRaySpec(basePosition: SIMD3<Float>(-16.0, 12.0, -26.0), width: 14.0, height: 150.0, leanX: -0.18, intensity: 0.44),
      GodRaySpec(basePosition: SIMD3<Float>(-2.0, 10.0, -24.0), width: 18.0, height: 165.0, leanX: 0.04, intensity: 0.56),
      GodRaySpec(basePosition: SIMD3<Float>(14.0, 14.0, -22.0), width: 15.0, height: 170.0, leanX: 0.24, intensity: 0.50),
      GodRaySpec(basePosition: SIMD3<Float>(26.0, 12.0, -30.0), width: 13.0, height: 180.0, leanX: 0.46, intensity: 0.58)
   ]

   /// Mean ocean water elevation in world units so all tower bases sit submerged below deep wave troughs.
   public static let oceanWaterLevelY: Float = 2.2

   /// Seed, distribution, and placement constants for deterministic atmospheric mist plumes and ocean footprint packing.
   private enum AtmosphereConstants {
      static let mistSeed: UInt32 = 44_112
      static let proceduralMistCount = 18
      static let fullCircleRadians: Float = Float.pi * 2.0
      static let mistDistanceBase: Float = 18.0
      static let mistDistanceRange: Float = 112.0
      static let mistHeightBase: Float = 5.2
      static let mistHeightRange: Float = 7.6
      static let mistCenterOffsetZ: Float = -22.0
      static let mistScaleBase: Float = 52.0
      static let mistScaleRange: Float = 36.0
      static let mistProceduralSeedBase: Float = 20.0
      static let mistProceduralSeedStep: Float = 2.13

      static let idleFleetSeaLoad: Float = 0.08
      static let spikeMinFleetSeaLoad: Float = 0.94
      static let spikeTriggerThreshold: Float = 0.5
      static let fleetAvgLoadWeight: Float = 0.72
      static let fleetPeakLoadWeight: Float = 0.28
      static let satelliteSlotThreshold = 100
      static let satelliteFootprintHalf: Float = 4.35
      static let latticeFootprintHalf: Float = 6.0
      static let workstationFootprintHalf: Float = 8.05
      static let monolithFootprintHalf: Float = 7.85
      static let spireFootprintHalf: Float = 7.25
      static let gatewayFootprintHalfW: Float = 8.20
      static let gatewayFootprintHalfD: Float = 6.10
      static let storageBastionFootprintHalfW: Float = 8.40
      static let storageBastionFootprintHalfD: Float = 7.40
      static let setbackTowerFootprintHalf: Float = 7.40
      static let outerRimFootprintHalf: Float = 7.10
      static let circleFootprintSentinel: Float = -1.0
   }

   /// Projection, off-axis frustum, adaptive canvas zoom, billboard, OLED drift, roaming, and spline constants.
   private enum ProjectionConstants {
      static let minAspect: Float = 0.01
      static let half: Float = 0.5
      static let two: Float = 2.0
      static let halfDouble: Double = 0.5
      static let twoPiDouble: Double = Double.pi * 2.0
      static let degreesToRadians: Float = Float.pi / 180.0
      static let minFrustumSpan: Float = 1e-5
      static let minScreenDimension: Float = 16.0
      static let zoomBaselineDiagonal: Float = 2_000.0
      static let zoomAspectBaseline: Float = 1.78
      static let zoomAspectWeight: Float = 0.06
      static let zoomDiagWeight: Float = 0.24
      static let zoomMaxFactor: Float = 1.55
      static let zoomNoOpThreshold: Float = 1.0001
      static let minClipDepth: Float = 0.1
      static let godRayAxisLeanZ: Float = 0.08
      static let oledDriftYPhaseRatio: Double = 0.75
      static let oledDriftYAmplitudeRatio: Float = 0.75
      static let roamingFrequencyX: Double = 0.031
      static let roamingFrequencyY: Double = 0.0217
      static let openSplineMaxParam: Float = 0.999999
      static let catmullTerm0Coeff: Float = 2.0
      static let catmullQuadP0Coeff: Float = 2.0
      static let catmullQuadP1Coeff: Float = 5.0
      static let catmullQuadP2Coeff: Float = 4.0
      static let catmullCubicCoeff: Float = 3.0
      static let normalizeEpsilon: Float = 1e-5
   }

   /// Camera orbit geometry, loop periods, FOV presets, and flythrough blend thresholds matching Windows `MetropolisCamera.cs`.
   private enum CameraConstants {
      static let fullCircleRadians: Float = Float.pi * 2.0
      static let aerialOrbitRadius: Float = 158.0
      static let aerialCenterX: Float = 0.0
      static let aerialBaseY: Float = 72.0
      static let aerialWaveAmplitudeY: Float = 8.0
      static let aerialWaveFrequency: Float = 2.0
      static let aerialCenterZ: Float = 0.0
      static let aerialTarget = SIMD3<Float>(-2.0, 36.0, -18.0)
      static let aerialFovDegrees: Float = 43.0
      static let canyonLoopSeconds: Float = 40.0
      static let canyonFovDegrees: Float = 46.0
      static let flythroughBlendCeilingY: Float = 42.0
      static let flythroughBlendSpanY: Float = 18.0
      static let flythroughBaseFovDegrees: Float = 43.0
      static let flythroughCanyonFovGain: Float = 4.0
   }

   /// Builds deterministic drifting low-altitude ground mist plumes dynamically anchored around the active fleet towers (zero hardcoded peer coordinates).
   public static func buildMistPlumes(for bindings: [HeroCitadelBinding] = []) -> [MistPlumeSpec] {
      var rand = Mulberry32(seed: AtmosphereConstants.mistSeed)
      var list: [MistPlumeSpec] = []
      var seedCursor: Float = 0.0
      var maxExtent: Float = 42.0

      for binding in bindings {
         if binding.isSatellite {
            continue
         }
         let distFromOrigin = hypot(binding.position.x, binding.position.z)
         maxExtent = max(maxExtent, distFromOrigin + 28.0)

         let tint: MistPlumeSpec.Tint
         if binding.isOffline || binding.isStandby {
            tint = .fog
         } else if binding.isBottlenecked || binding.tone == .crimson {
            tint = .crimson
         } else if binding.slotIndex == 0 {
            tint = .bright
         } else if binding.tone == .secondary {
            tint = .secondary
         } else {
            tint = .fog
         }

         list.append(
            MistPlumeSpec(
               position: SIMD3<Float>(binding.position.x, 7.6, binding.position.z - 2.0),
               scale: 66.0,
               tint: tint,
               seed: seedCursor
            )
         )
         seedCursor += 2.15
         list.append(
            MistPlumeSpec(
               position: SIMD3<Float>(binding.position.x + 6.0, 6.2, binding.position.z + 12.0),
               scale: 60.0,
               tint: .fog,
               seed: seedCursor
            )
         )
         seedCursor += 1.96
      }

      if list.isEmpty {
         list.append(MistPlumeSpec(position: SIMD3<Float>(0.0, 7.6, -2.0), scale: 66.0, tint: .bright, seed: 0.0))
         list.append(MistPlumeSpec(position: SIMD3<Float>(4.0, 6.4, 14.0), scale: 60.0, tint: .fog, seed: 2.15))
      }

      let outerRadiusRange = max(AtmosphereConstants.mistDistanceRange, maxExtent)
      for idx in 0..<AtmosphereConstants.proceduralMistCount {
         let angle = rand.nextFloat() * AtmosphereConstants.fullCircleRadians
         let distance = AtmosphereConstants.mistDistanceBase + rand.nextFloat() * outerRadiusRange
         let pos = SIMD3<Float>(
            cos(angle) * distance,
            AtmosphereConstants.mistHeightBase + rand.nextFloat() * AtmosphereConstants.mistHeightRange,
            sin(angle) * distance + AtmosphereConstants.mistCenterOffsetZ
         )
         list.append(
            MistPlumeSpec(
               position: pos,
               scale: AtmosphereConstants.mistScaleBase + rand.nextFloat() * AtmosphereConstants.mistScaleRange,
               tint: .fog,
               seed: AtmosphereConstants.mistProceduralSeedBase + Float(idx) * AtmosphereConstants.mistProceduralSeedStep
            )
         )
      }
      return list
   }

   /// Computes the aggregate fleet compute load in `[0, 1]` across ALL unique online machines in the full snapshot
   /// (local host plus every remote peer, independent of visible tower slot caps) to drive global ocean sea state.
   public static func computeAggregateFleetLoad(snapshot: VigiliaSnapshot?, spikeAmp: Float) -> Float {
      guard let snapshot else {
         return spikeAmp > AtmosphereConstants.spikeTriggerThreshold
            ? AtmosphereConstants.spikeMinFleetSeaLoad
            : AtmosphereConstants.idleFleetSeaLoad
      }

      var seenIds = Set<String>()
      var sum: Float = 0.0
      var peak: Float = 0.0
      var activeCount = 0

      func accumulate(_ node: NodeTelemetry) {
         guard node.status == .online else { return }
         let key = (node.id.isEmpty ? node.label : node.id).lowercased()
         if !key.isEmpty && !seenIds.insert(key).inserted {
            return
         }
         let cpu = min(HardwareScaleConstants.maxPercent, max(0.0, node.cpuPercent))
         let gpu = node.gpuPercent.map { min(HardwareScaleConstants.maxPercent, max(0.0, $0)) } ?? cpu
         let load = Float(max(cpu, gpu) / HardwareScaleConstants.maxPercent)
         sum += load
         peak = max(peak, load)
         activeCount += 1
      }

      accumulate(snapshot.localNode)
      for peer in snapshot.peers {
         accumulate(peer)
      }

      let raw: Float = activeCount > 0
         ? min(1.0, max(0.0, (sum / Float(activeCount)) * AtmosphereConstants.fleetAvgLoadWeight + peak * AtmosphereConstants.fleetPeakLoadWeight))
         : AtmosphereConstants.idleFleetSeaLoad
      return spikeAmp > AtmosphereConstants.spikeTriggerThreshold ? max(raw, AtmosphereConstants.spikeMinFleetSeaLoad) : raw
   }

   /// Computes the aggregate fleet compute load in `[0, 1]` across all online, non-standby bound machines to drive ocean sea state.
   public static func computeAggregateFleetLoad(bindings: [HeroCitadelBinding], spikeAmp: Float) -> Float {
      var sum: Float = 0.0
      var peak: Float = 0.0
      var activeCount = 0

      for binding in bindings {
         if binding.slotIndex >= AtmosphereConstants.satelliteSlotThreshold || binding.isOffline || binding.isStandby {
            continue
         }
         let load = min(1.0, max(0.0, binding.normalizedLoad))
         sum += load
         peak = max(peak, load)
         activeCount += 1
      }

      let raw: Float = activeCount > 0
         ? min(1.0, max(0.0, (sum / Float(activeCount)) * AtmosphereConstants.fleetAvgLoadWeight + peak * AtmosphereConstants.fleetPeakLoadWeight))
         : AtmosphereConstants.idleFleetSeaLoad
      return spikeAmp > AtmosphereConstants.spikeTriggerThreshold ? max(raw, AtmosphereConstants.spikeMinFleetSeaLoad) : raw
   }

   /// Packs exact world-space tower core, hardware wing box, and circular HDD silo footprint primitives for directional ocean wave collision.
   /// Boxes use `(cx, cz, halfW, halfD)` with `halfD >= 0`; circular HDD silos use `(cx, cz, radius, -1)`.
   public static func packBuildingFootprints(bindings: [HeroCitadelBinding], maxCount: Int = MetropolisSceneMath.maxOceanFootprints) -> (footprints: [SIMD4<Float>], activeCount: Int) {
      var packed = Array(repeating: SIMD4<Float>(0.0, 0.0, 0.0, 0.0), count: maxCount)
      var cursor = 0

      func write(_ fp: SIMD4<Float>) {
         if cursor < maxCount {
            packed[cursor] = fp
            cursor += 1
         }
      }

      for binding in bindings {
         if cursor >= maxCount { break }
         if binding.isSatellite {
            if binding.lifecycleElevation <= 0.02 {
               continue
            }
            let emergeFrac = min(1.0, max(0.0, binding.lifecycleElevation / 0.28))
            let smoothEmerge = emergeFrac * emergeFrac * (3.0 - 2.0 * emergeFrac)
            let extent = (AtmosphereConstants.satelliteFootprintHalf + FoundationConstants.wingWaterlineOutset) * smoothEmerge + 0.85 * binding.surgeWake
            write(SIMD4<Float>(binding.position.x, binding.position.z, extent, extent))
            continue
         }

         let ws = min(HardwareScaleConstants.maxWidthScale, max(HardwareScaleConstants.minWidthScale, binding.radius / HeroCitadelBinding.defaultRadius))
         let (baseHalfW, baseHalfD) = resolveTowerFootprintHalfExtents(style: binding.buildingStyle, isOffline: binding.isOffline, ws: ws)
         let wallOutset = FoundationConstants.waterlineOutset * ws
         write(SIMD4<Float>(binding.position.x, binding.position.z, baseHalfW + wallOutset, baseHalfD + wallOutset))

         if binding.isOffline || binding.isStandby {
            continue
         }

         let wingOutset = FoundationConstants.wingWaterlineOutset * ws
         if hasMemoryWing(binding) {
            let mem = computeMemoryWingGeometry(binding: binding, baseHalfW: baseHalfW, ws: ws)
            write(SIMD4<Float>(mem.centerX, mem.centerZ, mem.width * ProjectionConstants.half + wingOutset, mem.depth * ProjectionConstants.half + wingOutset))
         }
         if binding.ssdTotalGb > 0.0 {
            let ssd = computeSsdVaultGeometry(binding: binding, baseHalfW: baseHalfW, ws: ws)
            let spanHalfD = ssd.zOffset + ssd.podDepth * ProjectionConstants.half + wingOutset
            write(SIMD4<Float>(ssd.centerX, binding.position.z, ssd.podWidth * ProjectionConstants.half + wingOutset, spanHalfD))
         }
         if binding.hddTotalGb > 0.0 {
            let hdd = computeHddSiloGeometry(binding: binding, baseHalfD: baseHalfD, ws: ws)
            if hdd.isTwin {
               write(SIMD4<Float>(binding.position.x - hdd.twinOffsetX, hdd.centerZ, hdd.radius + wingOutset, AtmosphereConstants.circleFootprintSentinel))
               write(SIMD4<Float>(binding.position.x + hdd.twinOffsetX, hdd.centerZ, hdd.radius * HardwareWingConstants.hddTwinSecondScale + wingOutset, AtmosphereConstants.circleFootprintSentinel))
            } else {
               write(SIMD4<Float>(binding.position.x, hdd.centerZ, hdd.radius + wingOutset, AtmosphereConstants.circleFootprintSentinel))
            }
         }
      }
      return (packed, cursor)
   }

   /// Resolves the waterline horizontal half-extents for a fleet tower style scaled by `ws`.
   private static func resolveTowerFootprintHalfExtents(style: BuildingStyle, isOffline: Bool, ws: Float) -> (halfW: Float, halfD: Float) {
      if isOffline {
         return (AtmosphereConstants.latticeFootprintHalf * ws, AtmosphereConstants.latticeFootprintHalf * ws)
      }
      switch style {
      case .flagshipCitadel:
         return (AtmosphereConstants.workstationFootprintHalf * ws, AtmosphereConstants.workstationFootprintHalf * ws)
      case .computeMonolith:
         return (AtmosphereConstants.monolithFootprintHalf * ws, AtmosphereConstants.monolithFootprintHalf * ws)
      case .crystallineSpire:
         return (AtmosphereConstants.spireFootprintHalf * ws, AtmosphereConstants.spireFootprintHalf * ws)
      case .gatewayFortress:
         return (AtmosphereConstants.gatewayFootprintHalfW * ws, AtmosphereConstants.gatewayFootprintHalfD * ws)
      case .storageBastion:
         return (AtmosphereConstants.storageBastionFootprintHalfW * ws, AtmosphereConstants.storageBastionFootprintHalfD * ws)
      case .setbackCurtainTower:
         return (AtmosphereConstants.setbackTowerFootprintHalf * ws, AtmosphereConstants.setbackTowerFootprintHalf * ws)
      }
   }

   // MARK: - Matrix & Projection Math (Metal Right-Handed NDC z in [0, 1])

   /// Builds a right-handed perspective projection matrix mapping view space to Metal NDC `z in [0, 1]`.
   public static func perspectiveMetal(
      fovRadians: Float,
      aspect: Float,
      nearZ: Float,
      farZ: Float
   ) -> simd_float4x4 {
      let safeAspect = max(ProjectionConstants.minAspect, aspect)
      let ys = 1.0 / tan(fovRadians * ProjectionConstants.half)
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
      let spanDiag = hypot(
         max(ProjectionConstants.minScreenDimension, span.virtualWidth),
         max(ProjectionConstants.minScreenDimension, span.virtualHeight)
      )
      let diagRatio = max(1.0, spanDiag / ProjectionConstants.zoomBaselineDiagonal)
      let aspectSpan = span.virtualWidth / max(1.0, span.referenceHeight)
      let aspectBonus = ProjectionConstants.zoomAspectWeight * max(0.0, aspectSpan - ProjectionConstants.zoomAspectBaseline)
      return min(
         ProjectionConstants.zoomMaxFactor,
         max(1.0, 1.0 + ProjectionConstants.zoomDiagWeight * log2(diagRatio) + aspectBonus)
      )
   }

   /// Returns a camera pose pulled back along the view ray according to the total display canvas size.
   public static func zoomedCameraPose(_ pose: CameraPose, for span: DisplaySpanViewport) -> CameraPose {
      let zoomOut = canvasZoomOutFactor(for: span)
      guard zoomOut > ProjectionConstants.zoomNoOpThreshold else {
         return pose
      }
      let zoomedEye = pose.target + (pose.eye - pose.target) * zoomOut
      return CameraPose(eye: zoomedEye, target: pose.target, fovDegrees: pose.fovDegrees)
   }

   /// Computes an adaptive pullback scale (`1.0...1.55`) based on the horizontal bounding radius of active fleet towers
   /// so large 6–16 node clusters remain majestically framed without clipping outer rings.
   public static func clusterFramingScale(for bindings: [HeroCitadelBinding]) -> Float {
      var maxDist: Float = 0.0
      for b in bindings where !b.isSatellite {
         maxDist = max(maxDist, hypot(b.position.x, b.position.z))
      }
      let refRadius: Float = 86.0
      guard maxDist > refRadius else {
         return 1.0
      }
      let extra = (maxDist - refRadius) / 145.0
      return min(1.55, 1.0 + extra * 0.55)
   }

   /// Pulls the camera eye back smoothly along its sightline by `scale` while keeping vertical altitude gracefully lifted.
   public static func applyClusterFramingScale(_ pose: CameraPose, scale: Float) -> CameraPose {
      guard scale > ProjectionConstants.zoomNoOpThreshold else {
         return pose
      }
      let offset = pose.eye - pose.target
      let scaledOffset = SIMD3<Float>(offset.x * scale, offset.y * (1.0 + (scale - 1.0) * 0.65), offset.z * scale)
      return CameraPose(eye: pose.target + scaledOffset, target: pose.target, fovDegrees: pose.fovDegrees)
   }

   /// Builds an off-axis asymmetric right-handed perspective projection matrix for Metal NDC `z in [0, 1]`
   /// so multiple monitors render one seamless, pixel-continuous 3D panorama across bezels.
   public static func perspectiveMetalOffAxis(
      fovRadians: Float,
      span: DisplaySpanViewport,
      nearZ: Float,
      farZ: Float
   ) -> simd_float4x4 {
      let halfHeightAtNear = nearZ * tan(fovRadians * ProjectionConstants.half)
      let maxHalfWidthAtNear = nearZ * tan((Self.maxSpanHorizontalFovDegrees * ProjectionConstants.half) * ProjectionConstants.degreesToRadians)

      let unitsPerPtY = (ProjectionConstants.two * halfHeightAtNear) / max(1.0, span.referenceHeight)
      let unitsPerPtXCap = (ProjectionConstants.two * maxHalfWidthAtNear) / max(1.0, span.virtualWidth)
      let unitsPerPt = min(unitsPerPtY, unitsPerPtXCap)

      let virtualCenterX = span.virtualWidth * ProjectionConstants.half
      let virtualCenterY = span.virtualHeight * ProjectionConstants.half

      let left = (span.screenX - virtualCenterX) * unitsPerPt
      let right = (span.screenX + span.screenWidth - virtualCenterX) * unitsPerPt
      let top = (virtualCenterY - span.screenY) * unitsPerPt
      let bottom = (virtualCenterY - (span.screenY + span.screenHeight)) * unitsPerPt

      let rl = max(ProjectionConstants.minFrustumSpan, right - left)
      let tb = max(ProjectionConstants.minFrustumSpan, top - bottom)
      let zs = farZ / (nearZ - farZ)
      return simd_float4x4(
         SIMD4<Float>((ProjectionConstants.two * nearZ) / rl, 0.0, 0.0, 0.0),
         SIMD4<Float>(0.0, (ProjectionConstants.two * nearZ) / tb, 0.0, 0.0),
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
      guard clip.w > ProjectionConstants.minClipDepth else {
         return nil
      }
      let invW = 1.0 / clip.w
      let ndcX = clip.x * invW
      let ndcY = clip.y * invW
      let ndcZ = clip.z * invW
      return ProjectedScreenPoint(
         x: (ndcX * ProjectionConstants.half + ProjectionConstants.half) * viewportSize.x,
         y: (ProjectionConstants.half - ndcY * ProjectionConstants.half) * viewportSize.y,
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
      let axis = safeNormalize(SIMD3<Float>(spec.leanX, 1.0, ProjectionConstants.godRayAxisLeanZ), fallback: SIMD3<Float>(0.0, 1.0, 0.0))
      let toCam = safeNormalize(cameraPosition - spec.basePosition, fallback: SIMD3<Float>(0.0, 0.0, 1.0))
      let right = safeNormalize(simd_cross(axis, toCam), fallback: SIMD3<Float>(1.0, 0.0, 0.0))
      let fwd = safeNormalize(simd_cross(right, axis), fallback: SIMD3<Float>(0.0, 0.0, 1.0))
      let halfH = spec.height * ProjectionConstants.half
      let center = spec.basePosition + axis * halfH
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
      let phase = (elapsedSeconds / period) * ProjectionConstants.twoPiDouble
      let dx = Float(sin(phase)) * maxPx
      let dy = Float(cos(phase * ProjectionConstants.oledDriftYPhaseRatio)) * (maxPx * ProjectionConstants.oledDriftYAmplitudeRatio)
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
      let normX = Float(ProjectionConstants.halfDouble - ProjectionConstants.halfDouble * cos(t * ProjectionConstants.roamingFrequencyX))
      let normY = Float(ProjectionConstants.halfDouble + ProjectionConstants.halfDouble * cos(t * ProjectionConstants.roamingFrequencyY))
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
         t = min(ProjectionConstants.openSplineMaxParam, max(0.0, u)) * Float(n - 1)
      }

      let idx = Int(floor(t))
      let f = t - Float(idx)

      /// Resolves a spline control point index using modulo wraparound for closed loops or endpoint clamping for open curves.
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

      let term0 = p1 * ProjectionConstants.catmullTerm0Coeff
      let term1 = (-p0 + p2) * f
      let term2 = (
         p0 * ProjectionConstants.catmullQuadP0Coeff
            - p1 * ProjectionConstants.catmullQuadP1Coeff
            + p2 * ProjectionConstants.catmullQuadP2Coeff
            - p3
      ) * f2
      let term3 = (
         -p0
            + p1 * ProjectionConstants.catmullCubicCoeff
            - p2 * ProjectionConstants.catmullCubicCoeff
            + p3
      ) * f3
      return (term0 + term1 + term2 + term3) * ProjectionConstants.half
   }

   /// Sweeping cinematic flythrough eye waypoints matching Windows `MetropolisCamera.cs` for dramatic low-angle architectural framing.
   private static let flythroughEyes: [SIMD3<Float>] = [
      SIMD3<Float>(28.0, 58.0, 152.0),
      SIMD3<Float>(102.0, 52.0, 114.0),
      SIMD3<Float>(134.0, 44.0, 40.0),
      SIMD3<Float>(112.0, 48.0, -48.0),
      SIMD3<Float>(30.0, 62.0, -134.0),
      SIMD3<Float>(-80.0, 56.0, -118.0),
      SIMD3<Float>(-132.0, 46.0, 22.0),
      SIMD3<Float>(-92.0, 40.0, 102.0),
      SIMD3<Float>(-18.0, 50.0, 144.0)
   ]

   /// Look-at target waypoints paired one-to-one with `flythroughEyes`.
   private static let flythroughTargets: [SIMD3<Float>] = [
      SIMD3<Float>(-4.0, 36.0, -20.0),
      SIMD3<Float>(-2.0, 36.0, -22.0),
      SIMD3<Float>(6.0, 36.0, -22.0),
      SIMD3<Float>(8.0, 36.0, -26.0),
      SIMD3<Float>(0.0, 34.0, -24.0),
      SIMD3<Float>(-14.0, 36.0, -22.0),
      SIMD3<Float>(-24.0, 36.0, -20.0),
      SIMD3<Float>(-12.0, 36.0, -16.0),
      SIMD3<Float>(-2.0, 36.0, -18.0)
   ]

   /// Elevated canyon boulevard eye waypoints staying safely clear of all hero towers and above minimum altitude floor.
   private static let canyonEyes: [SIMD3<Float>] = [
      SIMD3<Float>(6.0, 30.0, 108.0),
      SIMD3<Float>(64.0, 30.0, 84.0),
      SIMD3<Float>(112.0, 32.0, 22.0),
      SIMD3<Float>(84.0, 34.0, -72.0),
      SIMD3<Float>(-6.0, 32.0, -116.0),
      SIMD3<Float>(-96.0, 32.0, -62.0),
      SIMD3<Float>(-108.0, 30.0, 32.0),
      SIMD3<Float>(-66.0, 30.0, 82.0)
   ]

   /// Look-at target waypoints paired one-to-one with `canyonEyes`.
   private static let canyonTargets: [SIMD3<Float>] = [
      SIMD3<Float>(-2.0, 34.0, -16.0),
      SIMD3<Float>(10.0, 34.0, -18.0),
      SIMD3<Float>(18.0, 34.0, -20.0),
      SIMD3<Float>(12.0, 32.0, -26.0),
      SIMD3<Float>(-8.0, 34.0, -24.0),
      SIMD3<Float>(-28.0, 34.0, -18.0),
      SIMD3<Float>(-24.0, 34.0, -16.0),
      SIMD3<Float>(-12.0, 34.0, -14.0)
   ]

   /// Evaluates the camera pose at `elapsedSeconds` for the active camera preset (including Apple TV Aerial styles).
   public static func cameraPose(at elapsedSeconds: Float, mode: MetropolisCameraMode) -> CameraPose {
      if mode == .autoShowcase {
         return evaluateAutoShowcasePose(at: elapsedSeconds)
      }
      return evaluateSingleCameraPose(at: elapsedSeconds, mode: mode)
   }

   /// Smoothly cross-blends across all 5 cinematic camera paths every 45 seconds with cubic Hermite transitions.
   private static func evaluateAutoShowcasePose(at elapsedSeconds: Float) -> CameraPose {
      let segmentSeconds: Float = 45.0
      let blendSeconds: Float = 5.0
      let positiveTime = max(0.0, elapsedSeconds)
      let segIndex = Int(floor(positiveTime / segmentSeconds))
      let segLocal = positiveTime - Float(segIndex) * segmentSeconds

      let showcaseOrder: [MetropolisCameraMode] = [.aerialDrift, .coastalApproach, .flythrough, .aerial, .canyon]
      let modeA = showcaseOrder[segIndex % showcaseOrder.count]
      let poseA = evaluateSingleCameraPose(at: elapsedSeconds, mode: modeA)

      let blendStart = segmentSeconds - blendSeconds
      if segLocal <= blendStart {
         return poseA
      }
      let modeB = showcaseOrder[(segIndex + 1) % showcaseOrder.count]
      let poseB = evaluateSingleCameraPose(at: elapsedSeconds, mode: modeB)
      let rawT = min(1.0, max(0.0, (segLocal - blendStart) / blendSeconds))
      let t = rawT * rawT * (3.0 - 2.0 * rawT)
      return CameraPose(
         eye: simd_mix(poseA.eye, poseB.eye, SIMD3<Float>(repeating: t)),
         target: simd_mix(poseA.target, poseB.target, SIMD3<Float>(repeating: t)),
         fovDegrees: poseA.fovDegrees + (poseB.fovDegrees - poseA.fovDegrees) * t
      )
   }

   /// Evaluates a single non-composite camera trajectory.
   private static func evaluateSingleCameraPose(at elapsedSeconds: Float, mode: MetropolisCameraMode) -> CameraPose {
      switch mode {
      case .aerial:
         let angle = (elapsedSeconds / Self.loopDurationSeconds) * CameraConstants.fullCircleRadians
         let eye = SIMD3<Float>(
            CameraConstants.aerialCenterX + sin(angle) * CameraConstants.aerialOrbitRadius,
            CameraConstants.aerialBaseY + sin(angle * CameraConstants.aerialWaveFrequency) * CameraConstants.aerialWaveAmplitudeY,
            CameraConstants.aerialCenterZ + cos(angle) * CameraConstants.aerialOrbitRadius
         )
         return CameraPose(eye: eye, target: CameraConstants.aerialTarget, fovDegrees: CameraConstants.aerialFovDegrees)

      case .canyon:
         let wrapped = elapsedSeconds.truncatingRemainder(dividingBy: CameraConstants.canyonLoopSeconds)
         let u = (wrapped < 0.0 ? wrapped + CameraConstants.canyonLoopSeconds : wrapped) / CameraConstants.canyonLoopSeconds
         let eye = catmullRom(points: Self.canyonEyes, u: u, closed: true)
         let target = catmullRom(points: Self.canyonTargets, u: u, closed: true)
         return CameraPose(eye: eye, target: target, fovDegrees: CameraConstants.canyonFovDegrees)

      case .aerialDrift:
         let driftLoop: Float = 96.0
         let driftEyes: [SIMD3<Float>] = [
            SIMD3<Float>(-188.0, 66.0, 126.0),
            SIMD3<Float>(-108.0, 74.0, 152.0),
            SIMD3<Float>(-12.0, 78.0, 166.0),
            SIMD3<Float>(94.0, 72.0, 150.0),
            SIMD3<Float>(186.0, 62.0, 118.0),
            SIMD3<Float>(164.0, 84.0, -46.0),
            SIMD3<Float>(68.0, 92.0, -158.0),
            SIMD3<Float>(-74.0, 88.0, -152.0),
            SIMD3<Float>(-174.0, 74.0, -38.0)
         ]
         let driftTargets: [SIMD3<Float>] = [
            SIMD3<Float>(-16.0, 34.0, -18.0),
            SIMD3<Float>(-6.0, 36.0, -20.0),
            SIMD3<Float>(0.0, 38.0, -20.0),
            SIMD3<Float>(8.0, 36.0, -22.0),
            SIMD3<Float>(14.0, 34.0, -20.0),
            SIMD3<Float>(4.0, 36.0, -22.0),
            SIMD3<Float>(-4.0, 34.0, -22.0),
            SIMD3<Float>(-12.0, 36.0, -20.0),
            SIMD3<Float>(-18.0, 34.0, -18.0)
         ]
         let wrapped = elapsedSeconds.truncatingRemainder(dividingBy: driftLoop)
         let u = (wrapped < 0.0 ? wrapped + driftLoop : wrapped) / driftLoop
         return CameraPose(
            eye: catmullRom(points: driftEyes, u: u, closed: true),
            target: catmullRom(points: driftTargets, u: u, closed: true),
            fovDegrees: 34.0
         )

      case .coastalApproach:
         let coastalLoop: Float = 88.0
         let coastalEyes: [SIMD3<Float>] = [
            SIMD3<Float>(-42.0, 19.0, 224.0),
            SIMD3<Float>(-14.0, 22.0, 168.0),
            SIMD3<Float>(18.0, 29.0, 124.0),
            SIMD3<Float>(74.0, 44.0, 98.0),
            SIMD3<Float>(124.0, 54.0, 44.0),
            SIMD3<Float>(92.0, 48.0, -68.0),
            SIMD3<Float>(-34.0, 52.0, -124.0),
            SIMD3<Float>(-126.0, 36.0, 32.0),
            SIMD3<Float>(-98.0, 24.0, 164.0)
         ]
         let coastalTargets: [SIMD3<Float>] = [
            SIMD3<Float>(-4.0, 32.0, -18.0),
            SIMD3<Float>(-2.0, 34.0, -20.0),
            SIMD3<Float>(2.0, 38.0, -22.0),
            SIMD3<Float>(4.0, 36.0, -20.0),
            SIMD3<Float>(0.0, 34.0, -22.0),
            SIMD3<Float>(-6.0, 34.0, -24.0),
            SIMD3<Float>(-10.0, 34.0, -20.0),
            SIMD3<Float>(-14.0, 32.0, -18.0),
            SIMD3<Float>(-8.0, 32.0, -18.0)
         ]
         let wrapped = elapsedSeconds.truncatingRemainder(dividingBy: coastalLoop)
         let u = (wrapped < 0.0 ? wrapped + coastalLoop : wrapped) / coastalLoop
         let eye = catmullRom(points: coastalEyes, u: u, closed: true)
         let target = catmullRom(points: coastalTargets, u: u, closed: true)
         let lowFactor = min(1.0, max(0.0, (44.0 - eye.y) / 24.0))
         return CameraPose(eye: eye, target: target, fovDegrees: 36.0 + lowFactor * 5.0)

      case .flythrough, .autoShowcase:
         let wrapped = elapsedSeconds.truncatingRemainder(dividingBy: Self.loopDurationSeconds)
         let u = (wrapped < 0.0 ? wrapped + Self.loopDurationSeconds : wrapped) / Self.loopDurationSeconds
         let eye = catmullRom(points: Self.flythroughEyes, u: u, closed: true)
         let target = catmullRom(points: Self.flythroughTargets, u: u, closed: true)
         let canyonBlend = min(1.0, max(0.0, (CameraConstants.flythroughBlendCeilingY - eye.y) / CameraConstants.flythroughBlendSpanY))
         return CameraPose(
            eye: eye,
            target: target,
            fovDegrees: CameraConstants.flythroughBaseFovDegrees + canyonBlend * CameraConstants.flythroughCanyonFovGain
         )
      }
   }

   // MARK: - Dynamic Telemetry-to-Hero Citadel Mapping

   /// Base slot index (`10`) reserved for fixed satellite water parcels (`10..16`).
   public static let satelliteSlotBaseIndex: Int = HardwareScaleConstants.satelliteSlotBase

   /// Fixed world-space anchor coordinates for the 7 outer-ring satellite water parcels.
   public static var satelliteAnchorPositions: [SIMD3<Float>] {
      HardwareScaleConstants.satelliteOffsets
   }

   /// Multiplier encoding satellite parcel index (`1..7`) into ribbon `laneType` without altering the 48-byte stride.
   public static let satelliteRouteLaneStride: Float = 10.0

   /// Logarithmic hardware scaling weights, baseline tower dimensions, and satellite pavilion layout constants.
   private enum HardwareScaleConstants {
      static let fallbackHeightScale: Float = 0.62
      static let fallbackFootprintScale: Float = 0.78
      static let minValidRamGb: Double = 1.0
      static let minValidVramGb: Double = 0.5
      static let defaultRamGb: Double = 32.0
      static let minRamGb: Double = 4.0
      static let maxRamGb: Double = 1_024.0
      static let referenceRamGb: Float = 64.0
      static let ramLogDivisor: Float = 2.0
      static let minCpuCores = 2
      static let maxCpuCores = 256
      static let referenceCpuCores: Float = 16.0
      static let cpuLogDivisor: Float = 2.0
      static let cpuFallbackRamRatio: Float = 0.6
      static let minVramGb: Double = 2.0
      static let maxVramGb: Double = 256.0
      static let referenceVramGb: Float = 16.0
      static let vramLogDivisor: Float = 2.5
      static let vramPresenceBonus: Float = 0.12
      static let gpuUnknownVramNorm: Float = 0.10
      static let noGpuPenaltyNorm: Float = -0.35
      static let ramCapacityWeight: Float = 0.44
      static let cpuCapacityWeight: Float = 0.34
      static let gpuCapacityWeight: Float = 0.22
      static let heightCapacityGain: Float = 0.52
      static let minHeightScale: Float = 0.52
      static let maxHeightScale: Float = 1.55
      static let footprintRamWeight: Float = 0.20
      static let footprintCpuWeight: Float = 0.12
      static let footprintGpuWeight: Float = 0.08
      static let minFootprintScale: Float = 0.68
      static let maxFootprintScale: Float = 1.38

      static let baseTowerHeight: Float = 62.0
      static let quantizationPrecision: Float = 10.0
      static let minSpireExtension: Float = 8.0
      static let baseSpireExtension: Float = 13.5
      static let maxPercent: Double = 100.0
      static let darkHorseCrimsonThreshold: Float = 0.75
      static let offlineShaderRole: Float = 5.0
      static let localShaderRole: Float = 1.0
      static let llmShaderRole: Float = 4.0

      static let satelliteSlotBase = 100
      static let maxSatelliteThreads = 6
      static let satelliteMinHeight: Float = 22.0
      static let satelliteMaxHeight: Float = 36.0
      static let satelliteSubagentHeightStep: Float = 4.5
      static let satelliteSpireOffset: Float = 4.5
      static let satelliteDefaultLoad: Float = 0.55
      static let llmPavilionHeight: Float = 26.0
      static let llmPavilionSpireTop: Float = 31.0
      static let llmPavilionLoad: Float = 0.45
      static let minWidthScale: Float = 0.65
      static let maxWidthScale: Float = 1.45
      static let minNetArrayLinkGbps: Float = 0.5
      static let ramActivityLogDivisor: Float = 9.5
      static let netActivityLogDivisor: Float = 9.0
      static let ssdActivityLogDivisor: Float = 10.5
      static let hddActivityLogDivisor: Float = 8.0
      static let specQuantizeRamStepGb: Float = 16.0
      static let specQuantizeStorageStepGb: Float = 256.0
      static let specQuantizeNetScale: Float = 2.0

      static let satelliteOffsets: [SIMD3<Float>] = [
         SIMD3<Float>(-30.0, 0.0, 16.0),
         SIMD3<Float>(30.0, 0.0, 16.0),
         SIMD3<Float>(-28.0, 0.0, -34.0),
         SIMD3<Float>(28.0, 0.0, -34.0),
         SIMD3<Float>(0.0, 0.0, -40.0),
         SIMD3<Float>(38.0, 0.0, -8.0),
         SIMD3<Float>(-38.0, 0.0, -6.0)
      ]
   }

   /// Fixed world-space water parcel anchor positions for the 7 organic satellite pavilions (`parcelIdx` 0..6).
   public static let satelliteAnchors: [SIMD3<Float>] = HardwareScaleConstants.satelliteOffsets

   /// Computes logarithmic architectural height and footprint scales from machine hardware specs (RAM, CPU cores, GPU VRAM).
   public static func computeHardwareScale(for node: NodeTelemetry?) -> (heightScale: Float, footprintScale: Float) {
      guard let node else {
         return (HardwareScaleConstants.fallbackHeightScale, HardwareScaleConstants.fallbackFootprintScale)
      }
      let hasSpecs = node.ramTotalGb > HardwareScaleConstants.minValidRamGb
         || (node.cpuCores ?? 0) > 0
         || (node.gpuVramGb ?? 0.0) > HardwareScaleConstants.minValidVramGb
      if !hasSpecs {
         return (HardwareScaleConstants.fallbackHeightScale, HardwareScaleConstants.fallbackFootprintScale)
      }

      let rawRam = node.ramTotalGb > HardwareScaleConstants.minValidRamGb ? node.ramTotalGb : HardwareScaleConstants.defaultRamGb
      let ramGb = Float(min(HardwareScaleConstants.maxRamGb, max(HardwareScaleConstants.minRamGb, rawRam)))
      let ramNorm = (log2(ramGb) - log2(HardwareScaleConstants.referenceRamGb)) / HardwareScaleConstants.ramLogDivisor

      let cpuNorm: Float
      if let cores = node.cpuCores, cores > 0 {
         let clampedCores = Float(min(HardwareScaleConstants.maxCpuCores, max(HardwareScaleConstants.minCpuCores, cores)))
         cpuNorm = (log2(clampedCores) - log2(HardwareScaleConstants.referenceCpuCores)) / HardwareScaleConstants.cpuLogDivisor
      } else {
         cpuNorm = ramNorm * HardwareScaleConstants.cpuFallbackRamRatio
      }

      let gpuNorm: Float
      if let vram = node.gpuVramGb, vram > HardwareScaleConstants.minValidVramGb {
         let clampedVram = Float(min(HardwareScaleConstants.maxVramGb, max(HardwareScaleConstants.minVramGb, vram)))
         gpuNorm = ((log2(clampedVram) - log2(HardwareScaleConstants.referenceVramGb)) / HardwareScaleConstants.vramLogDivisor)
            + HardwareScaleConstants.vramPresenceBonus
      } else if node.gpuPercent != nil {
         gpuNorm = HardwareScaleConstants.gpuUnknownVramNorm
      } else {
         gpuNorm = HardwareScaleConstants.noGpuPenaltyNorm
      }

      let capacityScore = (ramNorm * HardwareScaleConstants.ramCapacityWeight)
         + (cpuNorm * HardwareScaleConstants.cpuCapacityWeight)
         + (gpuNorm * HardwareScaleConstants.gpuCapacityWeight)
      let heightScale = min(
         HardwareScaleConstants.maxHeightScale,
         max(HardwareScaleConstants.minHeightScale, 1.0 + capacityScore * HardwareScaleConstants.heightCapacityGain)
      )
      let footprintScale = min(
         HardwareScaleConstants.maxFootprintScale,
         max(
            HardwareScaleConstants.minFootprintScale,
            1.0
               + (ramNorm * HardwareScaleConstants.footprintRamWeight)
               + (cpuNorm * HardwareScaleConstants.footprintCpuWeight)
               + (gpuNorm * HardwareScaleConstants.footprintGpuWeight)
         )
      )
      return (heightScale, footprintScale)
   }

   /// Selects an architectural silhouette archetype purely from each host's reported hardware specs and a deterministic FNV-1a ID tie-breaker.
   public static func resolveBuildingStyle(for node: NodeTelemetry, isLocal: Bool) -> BuildingStyle {
      if isLocal {
         return .flagshipCitadel
      }
      if (node.hddTotalGb ?? 0.0) >= 4_096.0 {
         return .storageBastion
      }
      if (node.gpuVramGb ?? 0.0) >= 16.0 {
         return .computeMonolith
      }
      if (node.cpuCores ?? 0) >= 24 && node.ramTotalGb >= 64.0 {
         return .gatewayFortress
      }
      if node.ramTotalGb > 0.0 && node.ramTotalGb <= 32.0 && (node.gpuVramGb ?? 0.0) < 12.0 {
         return .crystallineSpire
      }
      let key = (node.id.isEmpty ? node.label : node.id).lowercased()
      let hash = fnv1aHash(key)
      let fallbacks: [BuildingStyle] = [.setbackCurtainTower, .crystallineSpire, .gatewayFortress, .computeMonolith, .storageBastion]
      return fallbacks[Int(hash % UInt32(fallbacks.count))]
   }

   /// Computes a deterministic 32-bit FNV-1a hash of `text` matching Windows `MetropolisSceneBuilder.ComputeFnv1aHash`.
   private static func fnv1aHash(_ text: String) -> UInt32 {
      var hash: UInt32 = 2_166_136_261
      for byte in text.utf8 {
         hash ^= UInt32(byte)
         hash = hash &* 16_777_619
      }
      return hash
   }

   /// Dynamically maps a live `VigiliaSnapshot` strictly to real fleet nodes (local host + up to 15 remote `snapshot.peers`)
   /// plus real active T3 workstreams / LLM service pavilions — ZERO visual-filler or phantom placeholder towers.
   public static func bindHeroCitadels(
      from snapshot: VigiliaSnapshot,
      lifecycleManager: SatelliteLifecycleManager? = nil
   ) -> [HeroCitadelBinding] {
      var bindings: [HeroCitadelBinding] = []

      let local = snapshot.localNode
      let localAnchor = Self.fleetAnchors[0]
      let localScale = computeHardwareScale(for: local)
      let localHeight = (HardwareScaleConstants.baseTowerHeight * localScale.heightScale * HardwareScaleConstants.quantizationPrecision).rounded()
         / HardwareScaleConstants.quantizationPrecision
      let localRadius = (HeroCitadelBinding.defaultRadius * localScale.footprintScale * HardwareScaleConstants.quantizationPrecision).rounded()
         / HardwareScaleConstants.quantizationPrecision
      let localSpire = localHeight + max(HardwareScaleConstants.minSpireExtension, HardwareScaleConstants.baseSpireExtension * localScale.heightScale)
      let localLoad = Float(min(HardwareScaleConstants.maxPercent, max(0.0, local.peakLoadPercent)) / HardwareScaleConstants.maxPercent)
      let localHw = extractHardwareTelemetry(for: local)
      let localStyle = resolveBuildingStyle(for: local, isLocal: true)
      bindings.append(
         HeroCitadelBinding(
            slotIndex: 0,
            buildingStyle: localStyle,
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
            isBottlenecked: local.isBottlenecked,
            cpuLoad: localHw.cpuLoad,
            gpuLoad: localHw.gpuLoad,
            hasGpu: localHw.hasGpu,
            ramLoad: localHw.ramLoad,
            ramActivity: localHw.ramActivity,
            ramTotalGb: localHw.ramTotalGb,
            netLinkGbps: localHw.netLinkGbps,
            netRxActivity: localHw.netRxActivity,
            netTxActivity: localHw.netTxActivity,
            netActivity: localHw.netActivity,
            ssdTotalGb: localHw.ssdTotalGb,
            ssdUsedLoad: localHw.ssdUsedLoad,
            ssdActivity: localHw.ssdActivity,
            hddTotalGb: localHw.hddTotalGb,
            hddUsedLoad: localHw.hddUsedLoad,
            hddActivity: localHw.hddActivity
         )
      )

      let maxPeers = min(snapshot.peers.count, Self.fleetAnchors.count - 1)
      for pIdx in 0..<maxPeers {
         let node = snapshot.peers[pIdx]
         let anchor = Self.fleetAnchors[pIdx + 1]
         let peerScale = computeHardwareScale(for: node)
         let peerHeight = (HardwareScaleConstants.baseTowerHeight * peerScale.heightScale * HardwareScaleConstants.quantizationPrecision).rounded()
            / HardwareScaleConstants.quantizationPrecision
         let peerRadius = (HeroCitadelBinding.defaultRadius * peerScale.footprintScale * HardwareScaleConstants.quantizationPrecision).rounded()
            / HardwareScaleConstants.quantizationPrecision
         let peerSpire = peerHeight + max(HardwareScaleConstants.minSpireExtension, HardwareScaleConstants.baseSpireExtension * peerScale.heightScale)
         let offline = node.status == .offline
         let standby = node.status == .t3LinkedNoTelemetry
         let bottleneck = node.isBottlenecked
         let load: Float = (offline || standby)
            ? 0.0
            : Float(min(HardwareScaleConstants.maxPercent, max(0.0, node.peakLoadPercent)) / HardwareScaleConstants.maxPercent)
         let tone: HeroCitadelTone
         if offline {
            tone = .offline
         } else if bottleneck {
            tone = .crimson
         } else if standby {
            tone = (pIdx == 0) ? .accent : anchor.defaultTone
         } else if pIdx == 0 {
            tone = load >= HardwareScaleConstants.darkHorseCrimsonThreshold ? .crimson : .amber
         } else {
            tone = anchor.defaultTone
         }
         let peerHw = (offline || standby) ? HardwareTelemetrySample.zero : extractHardwareTelemetry(for: node)
         let peerStyle = resolveBuildingStyle(for: node, isLocal: false)
         bindings.append(
            HeroCitadelBinding(
               slotIndex: anchor.slotIndex,
               buildingStyle: peerStyle,
               shaderRole: offline ? HardwareScaleConstants.offlineShaderRole : anchor.shaderRole,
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
               isBottlenecked: bottleneck,
               cpuLoad: peerHw.cpuLoad,
               gpuLoad: peerHw.gpuLoad,
               hasGpu: peerHw.hasGpu,
               ramLoad: peerHw.ramLoad,
               ramActivity: peerHw.ramActivity,
               ramTotalGb: peerHw.ramTotalGb,
               netLinkGbps: peerHw.netLinkGbps,
               netRxActivity: peerHw.netRxActivity,
               netTxActivity: peerHw.netTxActivity,
               netActivity: peerHw.netActivity,
               ssdTotalGb: peerHw.ssdTotalGb,
               ssdUsedLoad: peerHw.ssdUsedLoad,
               ssdActivity: peerHw.ssdActivity,
               hddTotalGb: peerHw.hddTotalGb,
               hddUsedLoad: peerHw.hddUsedLoad,
               hddActivity: peerHw.hddActivity
            )
         )
      }

      if let lifecycleManager {
         lifecycleManager.appendParcelBindings(to: &bindings, redacted: snapshot.redacted)
         return bindings
      }

      var satIdx = 0
      for thread in snapshot.mission.activeThreads.prefix(HardwareScaleConstants.maxSatelliteThreads) {
         guard satIdx < HardwareScaleConstants.satelliteOffsets.count else { break }
         let subCount = max(0, thread.activeSubagents)
         let height = min(
            HardwareScaleConstants.satelliteMaxHeight,
            max(
               HardwareScaleConstants.satelliteMinHeight,
               HardwareScaleConstants.satelliteMinHeight + Float(subCount) * HardwareScaleConstants.satelliteSubagentHeightStep
            )
         )
         let label = snapshot.redacted ? "WORK-0\(satIdx + 1)" : thread.project.uppercased()
         let summary = subCount > 0 ? "\(subCount) SUB · \(thread.status.uppercased())" : thread.status.uppercased()
         bindings.append(
            HeroCitadelBinding(
               slotIndex: HardwareScaleConstants.satelliteSlotBase + satIdx,
               shaderRole: HardwareScaleConstants.localShaderRole,
               position: HardwareScaleConstants.satelliteOffsets[satIdx],
               height: height,
               spireTop: height + HardwareScaleConstants.satelliteSpireOffset,
               displayName: label,
               metricsSummary: summary,
               tone: .accent,
               normalizedLoad: HardwareScaleConstants.satelliteDefaultLoad,
               isOffline: false,
               isStandby: false,
               isBottlenecked: false
            )
         )
         satIdx += 1
      }

      if snapshot.mission.headlineSource == .llm, satIdx < HardwareScaleConstants.satelliteOffsets.count {
         bindings.append(
            HeroCitadelBinding(
               slotIndex: HardwareScaleConstants.satelliteSlotBase + satIdx,
               shaderRole: HardwareScaleConstants.llmShaderRole,
               position: HardwareScaleConstants.satelliteOffsets[satIdx],
               height: HardwareScaleConstants.llmPavilionHeight,
               spireTop: HardwareScaleConstants.llmPavilionSpireTop,
               displayName: snapshot.redacted ? "SVC-LLM" : "LOCAL LLM",
               metricsSummary: "DIGEST ENGINE",
               tone: .amber,
               normalizedLoad: HardwareScaleConstants.llmPavilionLoad,
               isOffline: false,
               isStandby: false,
               isBottlenecked: false
            )
         )
      }

      return bindings
   }

   /// Normalized per-host hardware telemetry extracted from a `NodeTelemetry` payload.
   private struct HardwareTelemetrySample: Sendable {
      let cpuLoad: Float
      let gpuLoad: Float
      let hasGpu: Bool
      let ramLoad: Float
      let ramActivity: Float
      let ramTotalGb: Float
      let netLinkGbps: Float
      let netRxActivity: Float
      let netTxActivity: Float
      let netActivity: Float
      let ssdTotalGb: Float
      let ssdUsedLoad: Float
      let ssdActivity: Float
      let hddTotalGb: Float
      let hddUsedLoad: Float
      let hddActivity: Float

      /// Zero-valued telemetry sample used for offline or standby nodes.
      static let zero = HardwareTelemetrySample(
         cpuLoad: 0.0, gpuLoad: 0.0, hasGpu: false, ramLoad: 0.0, ramActivity: 0.0, ramTotalGb: 0.0,
         netLinkGbps: 0.0, netRxActivity: 0.0, netTxActivity: 0.0, netActivity: 0.0,
         ssdTotalGb: 0.0, ssdUsedLoad: 0.0, ssdActivity: 0.0, hddTotalGb: 0.0, hddUsedLoad: 0.0, hddActivity: 0.0
      )
   }

   /// Extracts honest normalized CPU, GPU, memory, directional network RX/TX, SSD, and HDD telemetry without fabricating absent hardware.
   private static func extractHardwareTelemetry(for node: NodeTelemetry) -> HardwareTelemetrySample {
      let maxPct = Float(HardwareScaleConstants.maxPercent)
      let cpuLoad = min(1.0, max(0.0, Float(node.cpuPercent) / maxPct))
      let hasGpu = node.gpuPercent != nil
      let gpuLoad = min(1.0, max(0.0, Float(node.gpuPercent ?? node.cpuPercent) / maxPct))
      let ramLoad = min(1.0, max(0.0, Float(node.ramPercent) / maxPct))
      let ramActivity = min(1.0, max(0.0, log2(1.0 + max(0.0, Float(node.ramActivityMbps ?? 0.0))) / HardwareScaleConstants.ramActivityLogDivisor))
      let ramTotalGb = max(0.0, Float(node.ramTotalGb))
      let netLinkGbps = max(0.0, Float(node.netLinkGbps ?? 0.0))
      let netRxActivity = min(1.0, max(0.0, log2(1.0 + max(0.0, Float(node.netRxMbps ?? 0.0))) / HardwareScaleConstants.netActivityLogDivisor))
      let netTxActivity = min(1.0, max(0.0, log2(1.0 + max(0.0, Float(node.netTxMbps ?? 0.0))) / HardwareScaleConstants.netActivityLogDivisor))
      let netActivity = max(netRxActivity, netTxActivity)
      let ssdTotalGb = max(0.0, Float(node.ssdTotalGb ?? 0.0))
      let ssdUsedLoad: Float = ssdTotalGb > 0.0 ? min(1.0, max(0.0, Float(node.ssdUsedPercent ?? 0.0) / maxPct)) : 0.0
      let ssdActivity: Float = ssdTotalGb > 0.0 ? min(1.0, max(0.0, log2(1.0 + max(0.0, Float(node.ssdIoMbps ?? 0.0))) / HardwareScaleConstants.ssdActivityLogDivisor)) : 0.0
      let hddTotalGb = max(0.0, Float(node.hddTotalGb ?? 0.0))
      let hddUsedLoad: Float = hddTotalGb > 0.0 ? min(1.0, max(0.0, Float(node.hddUsedPercent ?? 0.0) / maxPct)) : 0.0
      let hddActivity: Float = hddTotalGb > 0.0 ? min(1.0, max(0.0, log2(1.0 + max(0.0, Float(node.hddIoMbps ?? 0.0))) / HardwareScaleConstants.hddActivityLogDivisor)) : 0.0

      return HardwareTelemetrySample(
         cpuLoad: cpuLoad,
         gpuLoad: gpuLoad,
         hasGpu: hasGpu,
         ramLoad: ramLoad,
         ramActivity: ramActivity,
         ramTotalGb: ramTotalGb,
         netLinkGbps: netLinkGbps,
         netRxActivity: netRxActivity,
         netTxActivity: netTxActivity,
         netActivity: netActivity,
         ssdTotalGb: ssdTotalGb,
         ssdUsedLoad: ssdUsedLoad,
         ssdActivity: ssdActivity,
         hddTotalGb: hddTotalGb,
         hddUsedLoad: hddUsedLoad,
         hddActivity: hddActivity
      )
   }

   /// Formats a concise single-line CPU/GPU/RAM/agent metrics string for a hero citadel callout.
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
   public static func buildDynamicWorldGeometry(from bindings: [HeroCitadelBinding], showInternetMoon: Bool = true) -> MetropolisGeometryPack {
      var cityBuilder = CityMeshBuilder()
      var buildingCount = 0

      for binding in bindings {
         buildingCount += 1
         let ws = max(
            HardwareScaleConstants.minWidthScale,
            min(HardwareScaleConstants.maxWidthScale, binding.radius / HeroCitadelBinding.defaultRadius)
         )
         if binding.isOffline {
            appendSteelLattice(to: &cityBuilder, id: Float(binding.slotIndex + 1), role: binding.shaderRole, cx: binding.position.x, cz: binding.position.z, h0: binding.height, ws: ws)
         } else if binding.isSatellite {
            appendWorkloadPavilion(to: &cityBuilder, binding: binding)
         } else {
            appendFleetCitadel(to: &cityBuilder, binding: binding, ws: ws)
         }
      }

      let routes = buildEntityRoutes(from: bindings, showInternetMoon: showInternetMoon)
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

   /// Stable topology signature used by `MetropolisRenderer` to rebuild dynamic buffers whenever architectural structure changes.
   public static func topologySignature(for bindings: [HeroCitadelBinding]) -> String {
      let scale = HardwareScaleConstants.quantizationPrecision
      return bindings.map { b in
         let isActive = !b.isOffline && !b.isStandby
         let netTiers = isActive && hasNetworkArray(b) ? computeNetworkArrayTiers(netLinkGbps: b.netLinkGbps) : 0
         let ramBlades = isActive && hasMemoryWing(b) ? computeMemoryBladeCount(ramTotalGb: b.ramTotalGb) : 0
         let hasSsd = isActive && b.ssdTotalGb > 0.0 ? 1 : 0
         let hddSilos = isActive && b.hddTotalGb > 0.0 ? (b.hddTotalGb >= HardwareWingConstants.hddTwinThresholdGb ? 2 : 1) : 0
         let ramTier = Int((b.ramTotalGb / HardwareScaleConstants.specQuantizeRamStepGb).rounded())
         let netTier = Int((b.netLinkGbps * HardwareScaleConstants.specQuantizeNetScale).rounded())
         let ssdTier = Int((b.ssdTotalGb / HardwareScaleConstants.specQuantizeStorageStepGb).rounded())
         let hddTier = Int((b.hddTotalGb / HardwareScaleConstants.specQuantizeStorageStepGb).rounded())
         return "\(b.slotIndex):\(b.buildingStyle.rawValue):\(b.isOffline ? 0 : 1):\(b.isStandby ? 1 : 0):\(Int((b.height * scale).rounded())):\(Int((b.radius * scale).rounded())):\(netTiers):\(ramBlades):\(ramTier):\(netTier):\(hasSsd):\(ssdTier):\(hddSilos):\(hddTier)"
      }.joined(separator: ";")
   }

   /// Shader architectural part type discriminators matching `MetropolisShaders.metal` and Windows `MetropolisSceneBuilder.cs`.
   private enum PartType {
      static let wall: Float = 0.0
      static let roofOrTrim: Float = 1.0
      static let spire: Float = 2.0
      static let glowFin: Float = 3.0
      static let steelLattice: Float = 4.0
      static let mechanicalCore: Float = 5.0
      static let networkArray: Float = 6.0
      static let memoryWing: Float = 7.0
      static let ssdVault: Float = 8.0
      static let hddSilo: Float = 9.0
      static let foundation: Float = 10.0
   }

   /// Concrete/granite battered seawall foundation dimensions matching Windows `MetropolisSceneBuilder.cs`.
   private enum FoundationConstants {
      static let baseY: Float = -3.4
      static let ledgeY: Float = 4.15
      static let ledgeHeight: Float = 0.48
      static let topY: Float = 6.2
      static let copingHeight: Float = 0.32
      static let bottomOutset: Float = 2.75
      static let waterlineOutset: Float = 2.10
      static let ledgeOutset: Float = 2.38
      static let terraceOutset: Float = 1.30
      static let copingOutset: Float = 1.50
      static let wingLedgeY: Float = 3.80
      static let wingTopY: Float = 5.2
      static let wingBottomOutset: Float = 1.95
      static let wingWaterlineOutset: Float = 1.45
      static let wingTerraceOutset: Float = 0.90
      static let latticeTopY: Float = 4.8
      static let minTierBodyHeight: Float = 2.0
   }

   /// Proportions and layout constants for architectural Network, Memory, SSD, and HDD hardware subsystem wings.
   private enum HardwareWingConstants {
      static let wallOverlap: Float = 0.65
      static let netOffsetZ: Float = 2.20
      static let netLinkLogSpan: Float = 4.6
      static let netMinHeight: Float = 6.5
      static let netHeightSpan: Float = 6.8
      static let netMastWidth: Float = 0.56
      static let netBaseDishSize: Float = 3.2
      static let netDishStepTaper: Float = 0.42
      static let netDishMinSize: Float = 1.4
      static let netDishThickness: Float = 0.48
      static let netMinTiers: Float = 2.0
      static let netTierSpan: Float = 3.0
      static let netDishUvSpan: Float = 0.08
      static let netFinOffset: Float = 1.55
      static let netFinWidth: Float = 0.30
      static let netFinDepth: Float = 0.95
      static let netFinHeightRatio: Float = 0.78

      static let memMinRamGb: Float = 8.0
      static let memMinRamLog: Float = 3.0
      static let memRamLogSpan: Float = 6.0
      static let memMinHeightRatio: Float = 0.38
      static let memHeightRatioSpan: Float = 0.28
      static let memBaseWidth: Float = 3.1
      static let memWidthSpan: Float = 1.2
      static let memDepth: Float = 6.6
      static let memBladeCountBase: Float = 3.0
      static let memBladeCountSpan: Float = 3.0
      static let memBladeWidth: Float = 0.42
      static let memBladeOutset: Float = 0.22
      static let memCapWidthRatio: Float = 0.88
      static let memCapDepthRatio: Float = 0.92
      static let memCapHeight: Float = 1.15

      static let ssdMinGb: Float = 256.0
      static let ssdMinLog: Float = 8.0
      static let ssdLogSpan: Float = 6.0
      static let ssdMinHeightRatio: Float = 0.30
      static let ssdHeightRatioSpan: Float = 0.26
      static let ssdBaseWidth: Float = 3.2
      static let ssdWidthSpan: Float = 1.1
      static let ssdPodDepth: Float = 3.1
      static let ssdPodOffsetZ: Float = 2.15
      static let ssdSecondaryWidthRatio: Float = 0.92
      static let ssdSecondaryHeightRatio: Float = 0.78
      static let ssdCollarHeight: Float = 0.55
      static let ssdCollarOutset: Float = 0.28
      static let ssdCollarMidRatio: Float = 0.52

      static let hddMinGb: Float = 1_024.0
      static let hddMinLog: Float = 10.0
      static let hddLogSpan: Float = 6.0
      static let hddTwinThresholdGb: Float = 8_192.0
      static let hddMinHeightRatio: Float = 0.32
      static let hddHeightRatioSpan: Float = 0.30
      static let hddBaseRadius: Float = 2.35
      static let hddRadiusSpan: Float = 0.75
      static let hddTwinOffsetX: Float = 2.75
      static let hddTwinSecondScale: Float = 0.84
      static let hddBandHeight: Float = 0.58
      static let hddBandOutset: Float = 0.24
      static let hddBandFractions: [Float] = [0.28, 0.58, 0.86]
      static let hddBandTopClearance: Float = 0.12
      static let hddSides = 8
   }

   /// Shared geometry descriptor for a host's +X Memory Bank Wing.
   private struct MemoryWingGeom: Sendable {
      let centerX: Float
      let centerZ: Float
      let width: Float
      let height: Float
      let depth: Float
      let bladeCount: Int
   }

   /// Shared geometry descriptor for a host's -X SSD/NVMe Vault Pods.
   private struct SsdVaultGeom: Sendable {
      let centerX: Float
      let podWidth: Float
      let podDepth: Float
      let zOffset: Float
      let primaryHeight: Float
      let secondaryHeight: Float
   }

   /// Shared geometry descriptor for a host's rear -Z HDD Archive Silo array.
   private struct HddSiloGeom: Sendable {
      let isTwin: Bool
      let centerZ: Float
      let radius: Float
      let height: Float
      let twinOffsetX: Float
   }

   /// Returns whether the host reports real network link speed or live RX/TX traffic warranting a rooftop comms array.
   private static func hasNetworkArray(_ binding: HeroCitadelBinding) -> Bool {
      binding.netLinkGbps > 0.0 || binding.netRxActivity > 0.0 || binding.netTxActivity > 0.0
   }

   /// Returns whether the host reports real installed RAM capacity warranting a +X Memory Bank Wing.
   private static func hasMemoryWing(_ binding: HeroCitadelBinding) -> Bool {
      binding.ramTotalGb > 0.0
   }

   /// Computes the discrete dish tier count of the rooftop network comms array from link speed in Gbps.
   private static func computeNetworkArrayTiers(netLinkGbps: Float) -> Int {
      let linkNorm = min(1.0, max(0.0, log2(max(HardwareScaleConstants.minNetArrayLinkGbps, netLinkGbps)) / HardwareWingConstants.netLinkLogSpan))
      return Int((HardwareWingConstants.netMinTiers + linkNorm * HardwareWingConstants.netTierSpan).rounded())
   }

   /// Computes the discrete DIMM-blade count on the +X Memory Bank Wing from total RAM in GiB.
   private static func computeMemoryBladeCount(ramTotalGb: Float) -> Int {
      let ramScale = min(1.0, max(0.0, (log2(max(HardwareWingConstants.memMinRamGb, ramTotalGb)) - HardwareWingConstants.memMinRamLog) / HardwareWingConstants.memRamLogSpan))
      return Int((HardwareWingConstants.memBladeCountBase + ramScale * HardwareWingConstants.memBladeCountSpan).rounded())
   }

   /// Computes shared geometry parameters for the +X Memory Bank Wing used by both mesh generation and ocean footprints.
   private static func computeMemoryWingGeometry(binding: HeroCitadelBinding, baseHalfW: Float, ws: Float) -> MemoryWingGeom {
      let ramScale = min(1.0, max(0.0, (log2(max(HardwareWingConstants.memMinRamGb, binding.ramTotalGb)) - HardwareWingConstants.memMinRamLog) / HardwareWingConstants.memRamLogSpan))
      let wingH = binding.height * (HardwareWingConstants.memMinHeightRatio + ramScale * HardwareWingConstants.memHeightRatioSpan)
      let wingW = (HardwareWingConstants.memBaseWidth + ramScale * HardwareWingConstants.memWidthSpan) * ws
      let wingD = HardwareWingConstants.memDepth * ws
      let cx = binding.position.x + baseHalfW + wingW * ProjectionConstants.half - HardwareWingConstants.wallOverlap
      let blades = computeMemoryBladeCount(ramTotalGb: binding.ramTotalGb)
      return MemoryWingGeom(centerX: cx, centerZ: binding.position.z, width: wingW, height: wingH, depth: wingD, bladeCount: blades)
   }

   /// Computes shared geometry parameters for the -X SSD/NVMe Vault Pods used by both mesh generation and ocean footprints.
   private static func computeSsdVaultGeometry(binding: HeroCitadelBinding, baseHalfW: Float, ws: Float) -> SsdVaultGeom {
      let ssdScale = min(1.0, max(0.0, (log2(max(HardwareWingConstants.ssdMinGb, binding.ssdTotalGb)) - HardwareWingConstants.ssdMinLog) / HardwareWingConstants.ssdLogSpan))
      let primaryH = binding.height * (HardwareWingConstants.ssdMinHeightRatio + ssdScale * HardwareWingConstants.ssdHeightRatioSpan)
      let secondaryH = primaryH * HardwareWingConstants.ssdSecondaryHeightRatio
      let podW = (HardwareWingConstants.ssdBaseWidth + ssdScale * HardwareWingConstants.ssdWidthSpan) * ws
      let podD = HardwareWingConstants.ssdPodDepth * ws
      let cx = binding.position.x - baseHalfW - podW * ProjectionConstants.half + HardwareWingConstants.wallOverlap
      let zOff = HardwareWingConstants.ssdPodOffsetZ * ws
      return SsdVaultGeom(centerX: cx, podWidth: podW, podDepth: podD, zOffset: zOff, primaryHeight: primaryH, secondaryHeight: secondaryH)
   }

   /// Computes shared geometry parameters for rear -Z HDD Archive Silos used by both mesh generation and ocean footprints.
   private static func computeHddSiloGeometry(binding: HeroCitadelBinding, baseHalfD: Float, ws: Float) -> HddSiloGeom {
      let hddScale = min(1.0, max(0.0, (log2(max(HardwareWingConstants.hddMinGb, binding.hddTotalGb)) - HardwareWingConstants.hddMinLog) / HardwareWingConstants.hddLogSpan))
      let siloH = binding.height * (HardwareWingConstants.hddMinHeightRatio + hddScale * HardwareWingConstants.hddHeightRatioSpan)
      let siloR = (HardwareWingConstants.hddBaseRadius + hddScale * HardwareWingConstants.hddRadiusSpan) * ws
      let cz = binding.position.z - baseHalfD - siloR + HardwareWingConstants.wallOverlap
      let isTwin = binding.hddTotalGb >= HardwareWingConstants.hddTwinThresholdGb
      return HddSiloGeom(isTwin: isTwin, centerZ: cz, radius: siloR, height: siloH, twinOffsetX: HardwareWingConstants.hddTwinOffsetX * ws)
   }

   /// Elevation and half-extent specification for one horizontal tier of an offline steel lattice tower.
   private struct LatticeLevel: Sendable {
      let elevation: Float
      let halfExtent: Float
   }

   /// Cross-sectional `(right, up)` offset for one strand inside a 3-strand parabolic optical conduit.
   private struct StrandOffset: Sendable {
      let right: Float
      let up: Float
   }

   /// Dimensions and proportions for generic peer towers, workload pavilions, and offline steel lattice masts.
   private enum BuildingConstants {
      static let fallbackCitadelRefHeight: Float = 64.0
      static let fallbackBaseBottomWidth: Float = 14.4
      static let fallbackBaseTopWidth: Float = 11.4
      static let fallbackBaseHeight: Float = 26.0
      static let fallbackCollarWidth: Float = 11.8
      static let fallbackCollarHeight: Float = 0.7
      static let fallbackShaftY: Float = 26.7
      static let fallbackShaftWidth: Float = 10.6
      static let fallbackShaftHeight: Float = 28.6
      static let fallbackCrownY: Float = 55.3
      static let fallbackCrownWidth: Float = 7.4
      static let fallbackCrownHeight: Float = 8.7
      static let fallbackSpireWidth: Float = 0.22
      static let fallbackSpireHeight: Float = 11.0

      static let pavilionIdBase = 40
      static let pavilionLowerHeightRatio: Float = 0.56
      static let pavilionMechBandHeight: Float = 1.6
      static let pavilionMinUpperHeight: Float = 4.0
      static let pavilionLowerFootprint: Float = 8.6
      static let pavilionMechFootprint: Float = 8.0
      static let pavilionUpperFootprint: Float = 7.0
      static let pavilionLowerPilasterHalf: Float = 4.3
      static let pavilionLowerPilasterSize: Float = 0.56
      static let pavilionUpperPilasterHalf: Float = 3.5
      static let pavilionUpperPilasterSize: Float = 0.44
      static let pavilionRoofCoreFootprint: Float = 3.6
      static let pavilionRoofCoreHeight: Float = 2.2
      static let pavilionSpireWidth: Float = 0.16
      static let pavilionSpireHeight: Float = 5.2
      static let pilasterMinHeight: Float = 0.1
      static let pilasterWallOutset: Float = 0.04

      static let latticeRefHeight: Float = 64.0
      static let latticeBaseWidth: Float = 12.0
      static let latticeBaseHeight: Float = 2.5
      static let latticeCornerCount = 4
      static let latticeLegMinRadius: Float = 0.16
      static let latticeDarthLegMinRadius: Float = 0.18
      static let latticeLegBaseRadius: Float = 0.36
      static let latticeLegTaperStep: Float = 0.025
      static let latticeBraceMinRadius: Float = 0.10
      static let latticeDarthBraceMinRadius: Float = 0.11
      static let latticeBraceBaseRadius: Float = 0.21
      static let latticeBraceTaperStep: Float = 0.012
      static let latticeDiagBraceRatio: Float = 0.85
      static let latticePlatformY: Float = 53.0
      static let latticePlatformWidth: Float = 5.2
      static let latticePlatformHeight: Float = 0.65
      static let latticeCrossarmY: Float = 60.0
      static let latticeCrossarmLongSpan: Float = 7.2
      static let latticeCrossarmThickness: Float = 1.5
      static let latticeCrossarmHeight: Float = 0.55
      static let latticeCrossarmWingOffset: Float = 2.175
      static let latticeCrossarmWingDepth: Float = 2.85
      static let latticeMastWidth: Float = 0.34
      static let latticeDarthMastWidth: Float = 0.36
      static let latticeMastHeight: Float = 3.2
      static let darthSlotId: Float = 5.0
      static let darthCenterX: Float = 122.0
      static let darthCenterZ: Float = -64.0

      static let latticeLevels: [LatticeLevel] = [
         LatticeLevel(elevation: 2.5, halfExtent: 5.5),
         LatticeLevel(elevation: 12.5, halfExtent: 4.3),
         LatticeLevel(elevation: 23.0, halfExtent: 3.2),
         LatticeLevel(elevation: 33.5, halfExtent: 2.4),
         LatticeLevel(elevation: 44.0, halfExtent: 1.75),
         LatticeLevel(elevation: 53.0, halfExtent: 1.3),
         LatticeLevel(elevation: 60.0, halfExtent: 0.95),
         LatticeLevel(elevation: 64.0, halfExtent: 0.65)
      ]
   }

   /// Route spline geometry, Bezier curve control, and ribbon taper constants for active entity links.
   private enum RouteConstants {
      static let lanePrimary: Float = 0.0
      static let laneSecondary: Float = 1.0
      static let laneAmberOrCongested: Float = 2.0
      static let workstationSlotIndex = 0
      static let darkHorseSlotIndex = 1
      static let groguSlotIndex = 2
      static let loreSlotIndex = 3

      static let satStartHeightRatio: Float = 0.48
      static let satStartHeightCap: Float = 22.0
      static let satEndHeightRatio: Float = 0.68
      static let satArchHeight: Float = 6.5
      static let satWidth: Float = 2.65

      static let primaryStartHeightRatio: Float = 0.58
      static let primaryEndHeightRatio: Float = 0.62
      static let primaryArchHeight: Float = 11.5
      static let primaryStandbyWidth: Float = 2.45
      static let primaryActiveWidth: Float = 3.45

      static let auxStartHeightRatio: Float = 0.36
      static let auxEndHeightRatio: Float = 0.40
      static let auxArchHeight: Float = 7.0
      static let auxWidth: Float = 2.95

      static let maxPeerMeshLinks = 2
      static let meshHeightRatio: Float = 0.50
      static let meshArchHeight: Float = 10.0
      static let meshWidth: Float = 2.75

      static let satelliteDockOffset: Float = 4.4
      static let citadelDockRadiusRatio: Float = 0.85
      static let auxSwayOffset: Float = 4.5
      static let defaultSwayOffset: Float = -2.2
      static let controlSpanRatio: Float = 0.30
      static let secondarySwayRatio: Float = 0.6
      static let secondaryArchRatio: Float = 0.92
      static let softLinkSegments = 64
      static let bezierCubicCoeff: Float = 3.0
      static let bezierDerivMidCoeff: Float = 6.0

      static let ribbonTaperEdgeSpan: Float = 0.14
      static let smoothstepCoeffA: Float = 3.0
      static let smoothstepCoeffB: Float = 2.0
      static let ribbonTaperBase: Float = 0.45
      static let ribbonTaperGain: Float = 0.55
      static let ribbonQuadStride = 2
      static let ribbonCrossAngles: [Float] = [0.0, Float.pi * 0.5]
   }

   /// Appends the hardware-driven architectural silhouette matching `binding.buildingStyle` at `binding.position`.
   private static func appendFleetCitadel(to mb: inout CityMeshBuilder, binding: HeroCitadelBinding, ws: Float) {
      let id = Float(binding.slotIndex + 1)
      let role = binding.shaderRole
      let cx = binding.position.x
      let cz = binding.position.z
      let h0 = binding.height

      switch binding.buildingStyle {
      case .flagshipCitadel:
         appendWorkstationCitadel(to: &mb, id: id, role: role, cx: cx, cz: cz, h0: h0, ws: ws)
      case .computeMonolith:
         appendDarkHorseCitadel(to: &mb, id: id, role: role, cx: cx, cz: cz, h0: h0, ws: ws)
      case .crystallineSpire:
         appendGroguCitadel(to: &mb, id: id, role: role, cx: cx, cz: cz, h0: h0, ws: ws)
      case .gatewayFortress:
         appendLoreCitadel(to: &mb, id: id, role: role, cx: cx, cz: cz, h0: h0, ws: ws)
      case .storageBastion:
         appendStorageBastionCitadel(to: &mb, id: id, role: role, cx: cx, cz: cz, h0: h0, ws: ws)
      case .setbackCurtainTower:
         appendSetbackCurtainTower(to: &mb, id: id, role: role, cx: cx, cz: cz, h0: h0, ws: ws)
      }

      if !binding.isStandby {
         appendHardwareSubsystemWings(to: &mb, binding: binding, ws: ws)
      }
   }

   /// Attaches architectural Network Comms Array, Memory Bank Wing, SSD Vault Pods, and optional HDD Archive Silos scaled to reported host capabilities.
   private static func appendHardwareSubsystemWings(to mb: inout CityMeshBuilder, binding: HeroCitadelBinding, ws: Float) {
      let id = Float(binding.slotIndex + 1)
      let role = binding.shaderRole
      let (baseHalfW, baseHalfD) = resolveTowerFootprintHalfExtents(style: binding.buildingStyle, isOffline: false, ws: ws)

      if hasNetworkArray(binding) {
         appendNetworkCommsArray(to: &mb, binding: binding, id: id, role: role, ws: ws)
      }
      if hasMemoryWing(binding) {
         appendMemoryBankWing(to: &mb, binding: binding, baseHalfW: baseHalfW, id: id, role: role, ws: ws)
      }
      if binding.ssdTotalGb > 0.0 {
         appendSsdVaultPods(to: &mb, binding: binding, baseHalfW: baseHalfW, id: id, role: role, ws: ws)
      }
      if binding.hddTotalGb > 0.0 {
         appendHddArchiveSilos(to: &mb, binding: binding, baseHalfD: baseHalfD, id: id, role: role, ws: ws)
      }
   }

   /// Appends a realistic rooftop telecom equipment penthouse, slender structural broadcast mast,
   /// and compact matte microwave drum radomes & cellular panels scaled by reported link capability in Gbps.
   private static func appendNetworkCommsArray(to mb: inout CityMeshBuilder, binding: HeroCitadelBinding, id: Float, role: Float, ws: Float) {
      let linkNorm = min(1.0, max(0.0, log2(max(HardwareScaleConstants.minNetArrayLinkGbps, binding.netLinkGbps)) / HardwareWingConstants.netLinkLogSpan))
      let clampedWs = min(HardwareScaleConstants.maxWidthScale, max(HardwareScaleConstants.minWidthScale, ws))
      let arrayH = (HardwareWingConstants.netMinHeight + linkNorm * HardwareWingConstants.netHeightSpan) * clampedWs
      let cx = binding.position.x
      let cz = binding.position.z + HardwareWingConstants.netOffsetZ * ws
      let baseY = binding.height

      // Dark architectural rooftop telecom penthouse enclosure + parapet cap
      let pentW = (2.6 + linkNorm * 0.8) * ws
      let pentD: Float = 2.3 * ws
      let pentH: Float = 2.1 * clampedWs
      mb.addBox(cx: cx, y0: baseY, cz: cz, w: pentW, h: pentH, d: pentD, bldId: id, role: role, towerH: binding.height, partType: PartType.mechanicalCore, roofType: PartType.roofOrTrim)
      mb.addBox(cx: cx, y0: baseY + pentH, cz: cz, w: pentW + 0.24 * ws, h: 0.32, d: pentD + 0.24 * ws, bldId: id, role: role, towerH: binding.height, partType: PartType.roofOrTrim, roofType: PartType.roofOrTrim)

      // Slender dark-steel structural broadcast mast + pinnacle aviation tip
      let mastBaseY = baseY + pentH + 0.32
      let mastW: Float = 0.28 * clampedWs
      mb.addBox(cx: cx, y0: mastBaseY, cz: cz, w: mastW, h: arrayH, d: mastW, bldId: id, role: role, towerH: binding.height, partType: PartType.roofOrTrim, roofType: PartType.roofOrTrim)
      mb.addNormalizedBox(
         cx: cx, y0: mastBaseY + arrayH * 0.88, cz: cz,
         w: mastW * 0.72, h: arrayH * 0.14, d: mastW * 0.72,
         bldId: id, role: role, towerH: binding.height, partType: PartType.networkArray, roofType: PartType.networkArray,
         vMin: 0.88, vMax: 1.0
      )

      let tiers = computeNetworkArrayTiers(netLinkGbps: binding.netLinkGbps)
      for t in 0..<tiers {
         let vFrac = (Float(t) + 0.85) / (Float(tiers) + 0.65)
         let mountY = mastBaseY + vFrac * arrayH * 0.76
         let collarSpan = max(0.95, 1.55 - Float(t) * 0.14) * ws
         mb.addBox(cx: cx, y0: mountY, cz: cz, w: collarSpan, h: 0.22, d: collarSpan, bldId: id, role: role, towerH: binding.height, partType: PartType.roofOrTrim, roofType: PartType.roofOrTrim)

         let panelOffset = collarSpan * ProjectionConstants.half + 0.14 * ws
         let panelW: Float = 0.24 * clampedWs
         let panelH = max(1.05, 1.55 - Float(t) * 0.12) * clampedWs
         let panelD: Float = 0.42 * clampedWs
         let vTop = min(0.86, vFrac + HardwareWingConstants.netDishUvSpan)
         mb.addNormalizedBox(
            cx: cx + panelOffset, y0: mountY - panelH * 0.30, cz: cz,
            w: panelW, h: panelH, d: panelD,
            bldId: id, role: role, towerH: binding.height, partType: PartType.networkArray, roofType: PartType.roofOrTrim,
            vMin: vFrac, vMax: vTop
         )
         mb.addNormalizedBox(
            cx: cx - panelOffset, y0: mountY - panelH * 0.30, cz: cz,
            w: panelW, h: panelH, d: panelD,
            bldId: id, role: role, towerH: binding.height, partType: PartType.networkArray, roofType: PartType.roofOrTrim,
            vMin: vFrac, vMax: vTop
         )

         if t % 2 == 0 {
            let drumR = max(0.38, 0.56 - Float(t) * 0.05) * clampedWs
            mb.addNormalizedBox(
               cx: cx, y0: mountY - drumR * 0.5, cz: cz + panelOffset + drumR * 0.35,
               w: drumR * 1.5, h: drumR * 1.5, d: drumR * 0.85,
               bldId: id, role: role, towerH: binding.height, partType: PartType.networkArray, roofType: PartType.roofOrTrim,
               vMin: vFrac, vMax: vTop
            )
         }
      }
   }

   /// Emits a monumental two-tier battered concrete/granite seawall foundation extending well below wave troughs
   /// up to a dry plinth terrace so glass curtain walls never enter the ocean directly.
   private static func appendSeawallFoundationPlinth(
      to mb: inout CityMeshBuilder,
      cx: Float,
      cz: Float,
      bodyWidth: Float,
      bodyDepth: Float,
      topY: Float,
      ledgeY: Float,
      bottomOutset: Float,
      waterlineOutset: Float,
      terraceOutset: Float,
      id: Float,
      role: Float,
      towerH: Float
   ) {
      let lowerH = ledgeY - FoundationConstants.baseY
      mb.addTaperedBox(
         cx: cx, y0: FoundationConstants.baseY, cz: cz,
         w0: bodyWidth + bottomOutset * 2.0, d0: bodyDepth + bottomOutset * 2.0,
         w1: bodyWidth + waterlineOutset * 2.0, d1: bodyDepth + waterlineOutset * 2.0,
         h: lowerH,
         bldId: id, role: role, towerH: towerH, partType: PartType.foundation, roofType: PartType.foundation
      )

      let ledgeOutset = waterlineOutset + (FoundationConstants.ledgeOutset - FoundationConstants.waterlineOutset)
      mb.addBox(
         cx: cx, y0: ledgeY, cz: cz,
         w: bodyWidth + ledgeOutset * 2.0, h: FoundationConstants.ledgeHeight, d: bodyDepth + ledgeOutset * 2.0,
         bldId: id, role: role, towerH: towerH, partType: PartType.foundation, roofType: PartType.foundation
      )

      let upperBaseY = ledgeY + FoundationConstants.ledgeHeight
      let upperH = max(0.45, topY - upperBaseY)
      mb.addBox(
         cx: cx, y0: upperBaseY, cz: cz,
         w: bodyWidth + terraceOutset * 2.0, h: upperH, d: bodyDepth + terraceOutset * 2.0,
         bldId: id, role: role, towerH: towerH, partType: PartType.foundation, roofType: PartType.foundation
      )

      let copingOutset = terraceOutset + (FoundationConstants.copingOutset - FoundationConstants.terraceOutset)
      mb.addBox(
         cx: cx, y0: topY - FoundationConstants.copingHeight, cz: cz,
         w: bodyWidth + copingOutset * 2.0, h: FoundationConstants.copingHeight, d: bodyDepth + copingOutset * 2.0,
         bldId: id, role: role, towerH: towerH, partType: PartType.foundation, roofType: PartType.foundation
      )
   }

   /// Appends the +X side stepped architectural Memory Bank Annex seated on a battered concrete seawall plinth,
   /// with smoked-glass curtain walls, mid-height mechanical floor, vertical piers, and rooftop chiller penthouse.
   private static func appendMemoryBankWing(to mb: inout CityMeshBuilder, binding: HeroCitadelBinding, baseHalfW: Float, id: Float, role: Float, ws: Float) {
      let geom = computeMemoryWingGeometry(binding: binding, baseHalfW: baseHalfW, ws: ws)
      appendSeawallFoundationPlinth(
         to: &mb, cx: geom.centerX, cz: geom.centerZ, bodyWidth: geom.width, bodyDepth: geom.depth,
         topY: FoundationConstants.wingTopY, ledgeY: FoundationConstants.wingLedgeY,
         bottomOutset: FoundationConstants.wingBottomOutset * ws,
         waterlineOutset: FoundationConstants.wingWaterlineOutset * ws,
         terraceOutset: FoundationConstants.wingTerraceOutset * ws,
         id: id, role: role, towerH: binding.height
      )
      let bodyH = max(FoundationConstants.minTierBodyHeight, geom.height - FoundationConstants.wingTopY)
      let mechY = FoundationConstants.wingTopY + bodyH * 0.54
      let mechH = min(1.45, bodyH * 0.08)

      mb.addNormalizedBox(
         cx: geom.centerX, y0: FoundationConstants.wingTopY, cz: geom.centerZ,
         w: geom.width, h: bodyH, d: geom.depth,
         bldId: id, role: role, towerH: binding.height, partType: PartType.memoryWing, roofType: PartType.roofOrTrim,
         vMin: 0.0, vMax: 1.0
      )
      mb.addBox(
         cx: geom.centerX, y0: mechY, cz: geom.centerZ,
         w: geom.width + 0.14 * ws, h: mechH, d: geom.depth + 0.14 * ws,
         bldId: id, role: role, towerH: binding.height, partType: PartType.mechanicalCore, roofType: PartType.roofOrTrim
      )
      mb.addBox(
         cx: geom.centerX, y0: geom.height, cz: geom.centerZ,
         w: geom.width + 0.18 * ws, h: 0.42, d: geom.depth + 0.18 * ws,
         bldId: id, role: role, towerH: binding.height, partType: PartType.roofOrTrim, roofType: PartType.roofOrTrim
      )
      mb.addBox(
         cx: geom.centerX, y0: geom.height + 0.42, cz: geom.centerZ,
         w: geom.width * 0.72, h: HardwareWingConstants.memCapHeight * 1.35, d: geom.depth * 0.76,
         bldId: id, role: role, towerH: binding.height, partType: PartType.mechanicalCore, roofType: PartType.roofOrTrim
      )

      let bladeX = geom.centerX + geom.width * ProjectionConstants.half + HardwareWingConstants.memBladeOutset * 0.38
      let bladeW = max(0.24, HardwareWingConstants.memBladeWidth * 0.72 * ws)
      for b in 0..<geom.bladeCount {
         let t: Float = geom.bladeCount > 1 ? (Float(b) / Float(geom.bladeCount - 1)) - ProjectionConstants.half : 0.0
         let bz = geom.centerZ + t * (geom.depth - bladeW)
         mb.addBox(
            cx: bladeX, y0: FoundationConstants.wingTopY, cz: bz,
            w: HardwareWingConstants.memBladeOutset * 0.85 + bladeW, h: bodyH, d: bladeW,
            bldId: id, role: role, towerH: binding.height, partType: PartType.roofOrTrim, roofType: PartType.roofOrTrim
         )
      }
   }

   /// Appends the -X side twin staggered architectural SSD/NVMe Data-Vault Annexes seated on battered concrete seawall plinths,
   /// with smoked-glass facades, structural corner pilasters, mid-level mechanical floors, and rooftop chiller penthouses.
   private static func appendSsdVaultPods(to mb: inout CityMeshBuilder, binding: HeroCitadelBinding, baseHalfW: Float, id: Float, role: Float, ws: Float) {
      let geom = computeSsdVaultGeometry(binding: binding, baseHalfW: baseHalfW, ws: ws)
      let primaryZ = binding.position.z + geom.zOffset
      let secondaryZ = binding.position.z - geom.zOffset
      let secW = geom.podWidth * HardwareWingConstants.ssdSecondaryWidthRatio
      let spanD = geom.zOffset * 2.0 + geom.podDepth

      appendSeawallFoundationPlinth(
         to: &mb, cx: geom.centerX, cz: binding.position.z, bodyWidth: geom.podWidth, bodyDepth: spanD,
         topY: FoundationConstants.wingTopY, ledgeY: FoundationConstants.wingLedgeY,
         bottomOutset: FoundationConstants.wingBottomOutset * ws,
         waterlineOutset: FoundationConstants.wingWaterlineOutset * ws,
         terraceOutset: FoundationConstants.wingTerraceOutset * ws,
         id: id, role: role, towerH: binding.height
      )
      let primaryBodyH = max(FoundationConstants.minTierBodyHeight, geom.primaryHeight - FoundationConstants.wingTopY)
      let secondaryBodyH = max(FoundationConstants.minTierBodyHeight, geom.secondaryHeight - FoundationConstants.wingTopY)

      mb.addNormalizedBox(
         cx: geom.centerX, y0: FoundationConstants.wingTopY, cz: primaryZ,
         w: geom.podWidth, h: primaryBodyH, d: geom.podDepth,
         bldId: id, role: role, towerH: binding.height, partType: PartType.ssdVault, roofType: PartType.roofOrTrim,
         vMin: 0.0, vMax: 1.0
      )
      mb.addNormalizedBox(
         cx: geom.centerX, y0: FoundationConstants.wingTopY, cz: secondaryZ,
         w: secW, h: secondaryBodyH, d: geom.podDepth,
         bldId: id, role: role, towerH: binding.height, partType: PartType.ssdVault, roofType: PartType.roofOrTrim,
         vMin: 0.0, vMax: 1.0
      )

      let collarW = geom.podWidth + HardwareWingConstants.ssdCollarOutset * ws
      let collarD = geom.podDepth + HardwareWingConstants.ssdCollarOutset * ws
      mb.addBox(
         cx: geom.centerX, y0: FoundationConstants.wingTopY + primaryBodyH * HardwareWingConstants.ssdCollarMidRatio, cz: primaryZ,
         w: collarW, h: HardwareWingConstants.ssdCollarHeight * 1.45, d: collarD,
         bldId: id, role: role, towerH: binding.height, partType: PartType.mechanicalCore, roofType: PartType.roofOrTrim
      )
      mb.addBox(
         cx: geom.centerX, y0: geom.primaryHeight, cz: primaryZ,
         w: collarW, h: HardwareWingConstants.ssdCollarHeight, d: collarD,
         bldId: id, role: role, towerH: binding.height, partType: PartType.roofOrTrim, roofType: PartType.roofOrTrim
      )
      mb.addBox(
         cx: geom.centerX, y0: geom.primaryHeight + HardwareWingConstants.ssdCollarHeight, cz: primaryZ,
         w: geom.podWidth * 0.68, h: 1.35, d: geom.podDepth * 0.68,
         bldId: id, role: role, towerH: binding.height, partType: PartType.mechanicalCore, roofType: PartType.roofOrTrim
      )
      mb.addBox(
         cx: geom.centerX, y0: geom.secondaryHeight, cz: secondaryZ,
         w: collarW * HardwareWingConstants.ssdSecondaryWidthRatio, h: HardwareWingConstants.ssdCollarHeight, d: collarD,
         bldId: id, role: role, towerH: binding.height, partType: PartType.roofOrTrim, roofType: PartType.roofOrTrim
      )
      mb.addBox(
         cx: geom.centerX, y0: geom.secondaryHeight + HardwareWingConstants.ssdCollarHeight, cz: secondaryZ,
         w: secW * 0.66, h: 1.10, d: geom.podDepth * 0.66,
         bldId: id, role: role, towerH: binding.height, partType: PartType.mechanicalCore, roofType: PartType.roofOrTrim
      )

      appendProudCornerPilasters(
         to: &mb, cx: geom.centerX, cz: primaryZ,
         wallHalfW: geom.podWidth * ProjectionConstants.half, wallHalfD: geom.podDepth * ProjectionConstants.half,
         y0: FoundationConstants.wingTopY, height: primaryBodyH, size: 0.34 * ws, bldId: id, role: role, towerH: binding.height
      )
      appendProudCornerPilasters(
         to: &mb, cx: geom.centerX, cz: secondaryZ,
         wallHalfW: secW * ProjectionConstants.half, wallHalfD: geom.podDepth * ProjectionConstants.half,
         y0: FoundationConstants.wingTopY, height: secondaryBodyH, size: 0.30 * ws, bldId: id, role: role, towerH: binding.height
      )
   }

   /// Appends one or twin rear (-Z) octagonal architectural HDD Archive Rotunda Towers banded with floor-slab rings.
   private static func appendHddArchiveSilos(to mb: inout CityMeshBuilder, binding: HeroCitadelBinding, baseHalfD: Float, id: Float, role: Float, ws: Float) {
      let geom = computeHddSiloGeometry(binding: binding, baseHalfD: baseHalfD, ws: ws)
      if geom.isTwin {
         appendSingleHddSilo(to: &mb, cx: binding.position.x - geom.twinOffsetX, cz: geom.centerZ, radius: geom.radius, height: geom.height, id: id, role: role, towerH: binding.height, ws: ws)
         appendSingleHddSilo(
            to: &mb,
            cx: binding.position.x + geom.twinOffsetX,
            cz: geom.centerZ,
            radius: geom.radius * HardwareWingConstants.hddTwinSecondScale,
            height: geom.height * HardwareWingConstants.hddTwinSecondScale,
            id: id,
            role: role,
            towerH: binding.height,
            ws: ws
         )
      } else {
         appendSingleHddSilo(to: &mb, cx: binding.position.x, cz: geom.centerZ, radius: geom.radius, height: geom.height, id: id, role: role, towerH: binding.height, ws: ws)
      }
   }

   /// Emits a single octagonal architectural HDD Archive Rotunda seated on a stepped granite sea caisson
   /// with non-coplanar floor-slab rings and recessed rooftop mechanical crown.
   private static func appendSingleHddSilo(
      to mb: inout CityMeshBuilder,
      cx: Float,
      cz: Float,
      radius: Float,
      height: Float,
      id: Float,
      role: Float,
      towerH: Float,
      ws: Float
   ) {
      let caissonLowerH = FoundationConstants.wingLedgeY - FoundationConstants.baseY
      mb.addOctagonalSilo(
         cx: cx, y0: FoundationConstants.baseY, cz: cz,
         radius: radius + FoundationConstants.wingWaterlineOutset * ws, height: caissonLowerH, sides: HardwareWingConstants.hddSides,
         bldId: id, role: role, towerH: towerH, partType: PartType.foundation, roofType: PartType.foundation
      )
      mb.addOctagonalSilo(
         cx: cx, y0: FoundationConstants.wingLedgeY, cz: cz,
         radius: radius + FoundationConstants.wingTerraceOutset * ws, height: FoundationConstants.wingTopY - FoundationConstants.wingLedgeY, sides: HardwareWingConstants.hddSides,
         bldId: id, role: role, towerH: towerH, partType: PartType.foundation, roofType: PartType.foundation
      )

      let bodyH = max(FoundationConstants.minTierBodyHeight, height - FoundationConstants.wingTopY)
      mb.addOctagonalSilo(
         cx: cx, y0: FoundationConstants.wingTopY, cz: cz,
         radius: radius, height: bodyH, sides: HardwareWingConstants.hddSides,
         bldId: id, role: role, towerH: towerH, partType: PartType.hddSilo, roofType: PartType.roofOrTrim
      )
      for frac in HardwareWingConstants.hddBandFractions {
         let by = min(height - HardwareWingConstants.hddBandHeight - HardwareWingConstants.hddBandTopClearance, height * frac)
         if by > FoundationConstants.wingTopY + 0.35 {
            mb.addOctagonalSilo(
               cx: cx, y0: by, cz: cz,
               radius: radius + HardwareWingConstants.hddBandOutset, height: HardwareWingConstants.hddBandHeight,
               sides: HardwareWingConstants.hddSides,
               bldId: id, role: role, towerH: towerH, partType: PartType.roofOrTrim, roofType: PartType.roofOrTrim
            )
         }
      }
      mb.addOctagonalSilo(
         cx: cx, y0: height, cz: cz,
         radius: radius * 0.60, height: min(1.65, height * 0.08),
         sides: HardwareWingConstants.hddSides,
         bldId: id, role: role, towerH: towerH, partType: PartType.mechanicalCore, roofType: PartType.roofOrTrim
      )
   }

   /// Appends a sleek two-tier smoked-glass workload pavilion mounted on a battered concrete sea caisson with proud pilasters and spire.
   private static func appendWorkloadPavilion(to mb: inout CityMeshBuilder, binding: HeroCitadelBinding) {
      let cx = binding.position.x
      let cz = binding.position.z
      let h0 = binding.height
      let parcelIdx = binding.satelliteParcelIndex >= 0
         ? binding.satelliteParcelIndex
         : max(0, min(SatelliteLifecycleManager.Constants.parcelCount - 1, binding.slotIndex - HardwareScaleConstants.satelliteSlotBase))
      let id = Float(50 + parcelIdx)
      let role: Float = 0.0

      appendSeawallFoundationPlinth(
         to: &mb, cx: cx, cz: cz,
         bodyWidth: BuildingConstants.pavilionLowerFootprint, bodyDepth: BuildingConstants.pavilionLowerFootprint,
         topY: FoundationConstants.wingTopY, ledgeY: FoundationConstants.wingLedgeY,
         bottomOutset: FoundationConstants.wingBottomOutset,
         waterlineOutset: FoundationConstants.wingWaterlineOutset,
         terraceOutset: FoundationConstants.wingTerraceOutset,
         id: id, role: role, towerH: h0
      )

      let lowerTopY = max(FoundationConstants.wingTopY + FoundationConstants.minTierBodyHeight, h0 * BuildingConstants.pavilionLowerHeightRatio)
      let lowerGlassH = lowerTopY - FoundationConstants.wingTopY
      let upperY = lowerTopY + BuildingConstants.pavilionMechBandHeight
      let upperH = max(BuildingConstants.pavilionMinUpperHeight, h0 - upperY)

      mb.addBox(
         cx: cx, y0: FoundationConstants.wingTopY, cz: cz,
         w: BuildingConstants.pavilionLowerFootprint, h: lowerGlassH, d: BuildingConstants.pavilionLowerFootprint,
         bldId: id, role: role, towerH: h0, partType: PartType.wall, roofType: PartType.roofOrTrim
      )
      mb.addBox(
         cx: cx, y0: lowerTopY, cz: cz,
         w: BuildingConstants.pavilionMechFootprint, h: BuildingConstants.pavilionMechBandHeight, d: BuildingConstants.pavilionMechFootprint,
         bldId: id, role: role, towerH: h0, partType: PartType.mechanicalCore, roofType: PartType.roofOrTrim
      )
      mb.addBox(
         cx: cx, y0: upperY, cz: cz,
         w: BuildingConstants.pavilionUpperFootprint, h: upperH, d: BuildingConstants.pavilionUpperFootprint,
         bldId: id, role: role, towerH: h0, partType: PartType.wall, roofType: PartType.roofOrTrim
      )
      appendProudCornerPilasters(
         to: &mb, cx: cx, cz: cz,
         wallHalfW: BuildingConstants.pavilionLowerPilasterHalf, wallHalfD: BuildingConstants.pavilionLowerPilasterHalf,
         y0: FoundationConstants.wingTopY, height: lowerGlassH, size: BuildingConstants.pavilionLowerPilasterSize,
         bldId: id, role: role, towerH: h0
      )
      appendProudCornerPilasters(
         to: &mb, cx: cx, cz: cz,
         wallHalfW: BuildingConstants.pavilionUpperPilasterHalf, wallHalfD: BuildingConstants.pavilionUpperPilasterHalf,
         y0: upperY, height: upperH, size: BuildingConstants.pavilionUpperPilasterSize,
         bldId: id, role: role, towerH: h0
      )
      mb.addBox(
         cx: cx, y0: h0, cz: cz,
         w: BuildingConstants.pavilionRoofCoreFootprint, h: BuildingConstants.pavilionRoofCoreHeight, d: BuildingConstants.pavilionRoofCoreFootprint,
         bldId: id, role: role, towerH: h0, partType: PartType.mechanicalCore, roofType: PartType.roofOrTrim
      )
      mb.addBox(
         cx: cx, y0: h0 + BuildingConstants.pavilionRoofCoreHeight, cz: cz,
         w: BuildingConstants.pavilionSpireWidth, h: BuildingConstants.pavilionSpireHeight, d: BuildingConstants.pavilionSpireWidth,
         bldId: id, role: role, towerH: h0, partType: PartType.spire, roofType: PartType.spire
      )
   }

   /// Appends four proud architectural corner pilasters positioned cleanly outside a tier's curtain-wall perimeter.
   private static func appendProudCornerPilasters(
      to mb: inout CityMeshBuilder,
      cx: Float,
      cz: Float,
      wallHalfW: Float,
      wallHalfD: Float,
      y0: Float,
      height: Float,
      size: Float,
      bldId: Float,
      role: Float,
      towerH: Float
   ) {
      guard height > BuildingConstants.pilasterMinHeight else {
         return
      }
      let px = wallHalfW + size * ProjectionConstants.half + BuildingConstants.pilasterWallOutset
      let pz = wallHalfD + size * ProjectionConstants.half + BuildingConstants.pilasterWallOutset
      for sx in CitadelSpecs.unitSigns {
         for sz in CitadelSpecs.unitSigns {
            mb.addBox(
               cx: cx + sx * px, y0: y0, cz: cz + sz * pz,
               w: size, h: height, d: size,
               bldId: bldId, role: role, towerH: towerH, partType: PartType.roofOrTrim, roofType: PartType.roofOrTrim
            )
         }
      }
   }

   /// Appends a hardware-scaled open 3D steel truss lattice tower mounted on a battered concrete marine pier for an offline peer node.
   private static func appendSteelLattice(to mb: inout CityMeshBuilder, id: Float, role: Float, cx: Float, cz: Float, h0: Float, ws: Float) {
      let scale = h0 / BuildingConstants.latticeRefHeight
      appendSeawallFoundationPlinth(
         to: &mb, cx: cx, cz: cz,
         bodyWidth: BuildingConstants.latticeBaseWidth * ws, bodyDepth: BuildingConstants.latticeBaseWidth * ws,
         topY: FoundationConstants.latticeTopY, ledgeY: FoundationConstants.ledgeY,
         bottomOutset: FoundationConstants.bottomOutset * ws,
         waterlineOutset: FoundationConstants.waterlineOutset * ws,
         terraceOutset: FoundationConstants.terraceOutset * ws,
         id: id, role: role, towerH: h0
      )
      let padH = BuildingConstants.latticeBaseHeight * 0.55
      mb.addBox(
         cx: cx, y0: FoundationConstants.latticeTopY, cz: cz,
         w: BuildingConstants.latticeBaseWidth * ws, h: padH, d: BuildingConstants.latticeBaseWidth * ws,
         bldId: id, role: role, towerH: h0, partType: PartType.steelLattice, roofType: PartType.steelLattice
      )
      let levels = BuildingConstants.latticeLevels

      /// Computes the four world-space corner vertices for a scaled horizontal lattice tier.
      func corners(for level: LatticeLevel, levelIndex: Int) -> [SIMD3<Float>] {
         let r = level.halfExtent * ws
         let y = levelIndex == 0 ? (FoundationConstants.latticeTopY + padH) : (level.elevation * scale)
         return [
            SIMD3<Float>(cx - r, y, cz - r),
            SIMD3<Float>(cx + r, y, cz - r),
            SIMD3<Float>(cx + r, y, cz + r),
            SIMD3<Float>(cx - r, y, cz + r)
         ]
      }
      for idx in 0..<(levels.count - 1) {
         let a = corners(for: levels[idx], levelIndex: idx)
         let b = corners(for: levels[idx + 1], levelIndex: idx + 1)
         let legR = max(
            BuildingConstants.latticeLegMinRadius,
            (BuildingConstants.latticeLegBaseRadius - Float(idx) * BuildingConstants.latticeLegTaperStep) * ws
         )
         let braceR = max(
            BuildingConstants.latticeBraceMinRadius,
            (BuildingConstants.latticeBraceBaseRadius - Float(idx) * BuildingConstants.latticeBraceTaperStep) * ws
         )
         let diagR = braceR * BuildingConstants.latticeDiagBraceRatio
         for c in 0..<BuildingConstants.latticeCornerCount {
            let nextC = (c + 1) % BuildingConstants.latticeCornerCount
            mb.addBeam(from: a[c], to: b[c], radius: legR, bldId: id, role: role, towerH: h0, partType: PartType.steelLattice)
            mb.addBeam(from: b[c], to: b[nextC], radius: braceR, bldId: id, role: role, towerH: h0, partType: PartType.steelLattice)
            mb.addBeam(from: a[c], to: b[nextC], radius: diagR, bldId: id, role: role, towerH: h0, partType: PartType.steelLattice)
            mb.addBeam(from: a[nextC], to: b[c], radius: diagR, bldId: id, role: role, towerH: h0, partType: PartType.steelLattice)
         }
      }
      mb.addBox(
         cx: cx, y0: BuildingConstants.latticePlatformY * scale, cz: cz,
         w: BuildingConstants.latticePlatformWidth * ws, h: BuildingConstants.latticePlatformHeight * scale, d: BuildingConstants.latticePlatformWidth * ws,
         bldId: id, role: role, towerH: h0, partType: PartType.steelLattice, roofType: PartType.steelLattice
      )
      mb.addBox(
         cx: cx, y0: BuildingConstants.latticeRefHeight * scale, cz: cz,
         w: BuildingConstants.latticeMastWidth, h: BuildingConstants.latticeMastHeight * scale, d: BuildingConstants.latticeMastWidth,
         bldId: id, role: role, towerH: h0, partType: PartType.steelLattice, roofType: PartType.steelLattice
      )
   }

   /// Builds arched gossamer optical link routes connecting the local host, active peers, active workload pavilions, and optional skyward Internet Moon uplinks.
   private static func buildEntityRoutes(from bindings: [HeroCitadelBinding], showInternetMoon: Bool = true) -> [SampledRoute] {
      guard !bindings.isEmpty else {
         return []
      }
      var routes: [SampledRoute] = []
      if bindings.count > 1 && !bindings[0].isOffline {
         let local = bindings[0]
         var activePeers: [HeroCitadelBinding] = []

         for idx in 1..<bindings.count {
            let target = bindings[idx]
            if target.isOffline {
               continue
            }
            if target.isSatellite {
               let baseLane: Float = target.tone == .amber ? RouteConstants.laneAmberOrCongested : RouteConstants.lanePrimary
               let parcelIdx = target.satelliteParcelIndex >= 0
                  ? target.satelliteParcelIndex
                  : max(0, min(SatelliteLifecycleManager.Constants.parcelCount - 1, target.slotIndex - HardwareScaleConstants.satelliteSlotBase))
               let encodedLane = baseLane + Self.satelliteRouteLaneStride * Float(parcelIdx + 1)
               routes.append(
                  sampleSoftLinkRoute(
                     from: local,
                     to: target,
                     startY: min(local.height * RouteConstants.satStartHeightRatio, RouteConstants.satStartHeightCap),
                     endY: target.height * RouteConstants.satEndHeightRatio,
                     archHeight: RouteConstants.satArchHeight,
                     width: RouteConstants.satWidth,
                     laneType: encodedLane,
                     congested: false,
                     tag: "sat"
                  )
               )
            } else {
               activePeers.append(target)
               let laneType: Float = (target.isBottlenecked || target.tone == .crimson || target.tone == .amber)
                  ? RouteConstants.laneAmberOrCongested
                  : (target.tone == .secondary ? RouteConstants.laneSecondary : RouteConstants.lanePrimary)
               let isCongested = target.isBottlenecked || target.slotIndex == RouteConstants.darkHorseSlotIndex
               routes.append(
                  sampleSoftLinkRoute(
                     from: local,
                     to: target,
                     startY: local.height * RouteConstants.primaryStartHeightRatio,
                     endY: target.height * RouteConstants.primaryEndHeightRatio,
                     archHeight: RouteConstants.primaryArchHeight,
                     width: target.isStandby ? RouteConstants.primaryStandbyWidth : RouteConstants.primaryActiveWidth,
                     laneType: laneType,
                     congested: isCongested,
                     tag: "primary"
                  )
               )
               if !target.isStandby {
                  routes.append(
                     sampleSoftLinkRoute(
                        from: local,
                        to: target,
                        startY: local.height * RouteConstants.auxStartHeightRatio,
                        endY: target.height * RouteConstants.auxEndHeightRatio,
                        archHeight: RouteConstants.auxArchHeight,
                        width: RouteConstants.auxWidth,
                        laneType: laneType,
                        congested: isCongested,
                        tag: "aux"
                     )
                  )
               }
            }
         }

         if activePeers.count >= RouteConstants.maxPeerMeshLinks {
            for idx in 0..<(activePeers.count - 1) {
               let a = activePeers[idx]
               let b = activePeers[idx + 1]
               if a.isStandby || b.isStandby {
                  continue
               }
               let congested = a.isBottlenecked || b.isBottlenecked
               routes.append(
                  sampleSoftLinkRoute(
                     from: a,
                     to: b,
                     startY: a.height * RouteConstants.meshHeightRatio,
                     endY: b.height * RouteConstants.meshHeightRatio,
                     archHeight: RouteConstants.meshArchHeight,
                     width: RouteConstants.meshWidth,
                     laneType: congested ? RouteConstants.laneAmberOrCongested : RouteConstants.laneSecondary,
                     congested: congested,
                     tag: "mesh"
                  )
               )
            }
         }
      }

      if showInternetMoon {
         appendInternetUplinkRoutes(to: &routes, bindings: bindings)
      }
      return routes
   }

   /// Appends sweeping skyward gossamer optical wisps curving from active online fleet towers into the cloud-veiled Internet Moon.
   private static func appendInternetUplinkRoutes(to routes: inout [SampledRoute], bindings: [HeroCitadelBinding]) {
      let maxUplinkTowers = 6
      let primaryWidth: Float = 4.20
      let peerWidth: Float = 3.40
      var uplinkCount = 0

      for binding in bindings where uplinkCount < maxUplinkTowers {
         let isLocal = binding.slotIndex == RouteConstants.workstationSlotIndex
         if binding.isSatellite || binding.isOffline || (!isLocal && binding.isStandby) {
            continue
         }
         let laneType: Float
         if isLocal {
            laneType = RouteConstants.lanePrimary
         } else if binding.isBottlenecked || binding.tone == .crimson || binding.tone == .amber {
            laneType = RouteConstants.laneAmberOrCongested
         } else if binding.tone == .secondary {
            laneType = RouteConstants.laneSecondary
         } else {
            laneType = RouteConstants.lanePrimary
         }
         let spreadIdx = Float(uplinkCount) - Float(maxUplinkTowers - 1) * ProjectionConstants.half
         routes.append(
            sampleInternetUplinkArc(
               name: "link-internet-\(binding.slotIndex)-a",
               from: binding,
               spreadIndex: spreadIdx,
               swaySign: (uplinkCount % 2 == 0) ? -1.0 : 1.0,
               width: isLocal ? primaryWidth : peerWidth,
               laneType: laneType
            )
         )
         if isLocal {
            routes.append(
               sampleInternetUplinkArc(
                  name: "link-internet-0-b",
                  from: binding,
                  spreadIndex: spreadIdx + 0.65,
                  swaySign: 1.0,
                  width: peerWidth,
                  laneType: RouteConstants.laneSecondary
               )
            )
         }
         uplinkCount += 1
      }
   }

   /// Samples a 64-segment skyward cubic Bezier wisp climbing from a tower's rooftop crown into the Internet Moon halo.
   private static func sampleInternetUplinkArc(
      name: String,
      from: HeroCitadelBinding,
      spreadIndex: Float,
      swaySign: Float,
      width: Float,
      laneType: Float
   ) -> SampledRoute {
      let p0 = SIMD3<Float>(from.position.x, from.height * 0.92, from.position.z)
      let p3 = SIMD3<Float>(
         Self.internetMoonWorldPos.x + spreadIndex * 5.5,
         Self.internetMoonWorldPos.y + abs(spreadIndex) * 4.0 * 0.4,
         Self.internetMoonWorldPos.z
      )
      let chord = p3 - p0
      let dir = safeNormalize(chord, fallback: SIMD3<Float>(0.0, 0.0, -1.0))
      let side = safeNormalize(simd_cross(dir, SIMD3<Float>(0.0, 1.0, 0.0)), fallback: SIMD3<Float>(1.0, 0.0, 0.0))
      let initialLift: Float = 58.0
      let midSway: Float = 28.0
      let p1 = p0 + chord * 0.24 + SIMD3<Float>(0.0, initialLift + abs(spreadIndex) * 5.0, 0.0) + side * (swaySign * midSway)
      let p2 = p0 + chord * 0.68 + SIMD3<Float>(0.0, initialLift * 0.55, 0.0) + side * (swaySign * midSway * 0.45)

      let segs = RouteConstants.softLinkSegments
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
         let inv2 = inv * inv
         let u2 = u * u
         let p = (inv2 * inv) * p0
            + (RouteConstants.bezierCubicCoeff * inv2 * u) * p1
            + (RouteConstants.bezierCubicCoeff * inv * u2) * p2
            + (u2 * u) * p3
         let dt = (RouteConstants.bezierCubicCoeff * inv2) * (p1 - p0)
            + (RouteConstants.bezierDerivMidCoeff * inv * u) * (p2 - p1)
            + (RouteConstants.bezierCubicCoeff * u2) * (p3 - p2)
         let tan = safeNormalize(dt, fallback: dir)
         let right = safeNormalize(simd_cross(tan, SIMD3<Float>(0.0, 1.0, 0.0)), fallback: SIMD3<Float>(1.0, 0.0, 0.0))
         if i > 0 {
            totalLen += simd_length(p - positions[i - 1])
         }
         positions.append(p)
         tangents.append(tan)
         rights.append(right)
      }

      return SampledRoute(
         name: name,
         isConduit: true,
         isClosed: false,
         width: width,
         laneType: laneType,
         isCongested: false,
         positions: positions,
         tangents: tangents,
         rights: rights,
         totalLength: totalLen
      )
   }

   /// Samples a 64-segment cubic Bezier optical link arc between two bound entities with subtle lateral sway and parabolic lift.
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
      let startOff: Float = from.slotIndex >= HardwareScaleConstants.satelliteSlotBase
         ? RouteConstants.satelliteDockOffset
         : from.radius * RouteConstants.citadelDockRadiusRatio
      let endOff: Float = to.slotIndex >= HardwareScaleConstants.satelliteSlotBase
         ? RouteConstants.satelliteDockOffset
         : to.radius * RouteConstants.citadelDockRadiusRatio
      let p0 = SIMD3<Float>(from.position.x + horizDir.x * startOff, startY, from.position.z + horizDir.z * startOff)
      let p3 = SIMD3<Float>(to.position.x - horizDir.x * endOff, endY, to.position.z - horizDir.z * endOff)
      let span = simd_length(p3 - p0)
      let side = safeNormalize(simd_cross(horizDir, SIMD3<Float>(0.0, 1.0, 0.0)), fallback: SIMD3<Float>(0.0, 0.0, 1.0))
      let sway: Float = tag == "aux" ? RouteConstants.auxSwayOffset : RouteConstants.defaultSwayOffset
      let p1 = p0 + horizDir * (span * RouteConstants.controlSpanRatio) + side * sway + SIMD3<Float>(0.0, archHeight, 0.0)
      let p2 = p3
         - horizDir * (span * RouteConstants.controlSpanRatio)
         + side * (sway * RouteConstants.secondarySwayRatio)
         + SIMD3<Float>(0.0, archHeight * RouteConstants.secondaryArchRatio, 0.0)

      let segs = RouteConstants.softLinkSegments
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
         let inv2 = inv * inv
         let u2 = u * u
         let pTerm0: SIMD3<Float> = (inv2 * inv) * p0
         let pTerm1: SIMD3<Float> = (RouteConstants.bezierCubicCoeff * inv2 * u) * p1
         let pTerm2: SIMD3<Float> = (RouteConstants.bezierCubicCoeff * inv * u2) * p2
         let pTerm3: SIMD3<Float> = (u2 * u) * p3
         let p: SIMD3<Float> = pTerm0 + pTerm1 + pTerm2 + pTerm3
         let dTerm0: SIMD3<Float> = (RouteConstants.bezierCubicCoeff * inv2) * (p1 - p0)
         let dTerm1: SIMD3<Float> = (RouteConstants.bezierDerivMidCoeff * inv * u) * (p2 - p1)
         let dTerm2: SIMD3<Float> = (RouteConstants.bezierCubicCoeff * u2) * (p3 - p2)
         let dt: SIMD3<Float> = dTerm0 + dTerm1 + dTerm2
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

   /// Extrudes crossed, softly tapered translucent ribbon quads along every active `SampledRoute`.
   private static func buildTransparentConnectionGeometry(from routes: [SampledRoute]) -> (
      ribbonVertices: [HighwayRibbonVertex],
      ribbonIndices: [UInt32]
   ) {
      var ribbonVertices: [HighwayRibbonVertex] = []
      var ribbonIndices: [UInt32] = []

      for route in routes {
         let segs = route.positions.count - 1
         let halfW = route.width * ProjectionConstants.half
         let congestedFloat: Float = route.isCongested ? 1.0 : 0.0
         for angle in RouteConstants.ribbonCrossAngles {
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
               let tIn = min(1.0, max(0.0, u / RouteConstants.ribbonTaperEdgeSpan))
               let tOut = min(1.0, max(0.0, (1.0 - u) / RouteConstants.ribbonTaperEdgeSpan))
               let sIn = tIn * tIn * (RouteConstants.smoothstepCoeffA - RouteConstants.smoothstepCoeffB * tIn)
               let sOut = tOut * tOut * (RouteConstants.smoothstepCoeffA - RouteConstants.smoothstepCoeffB * tOut)
               let taper = RouteConstants.ribbonTaperBase + RouteConstants.ribbonTaperGain * min(sIn, sOut)
               let axis = (r * ca + up * sa) * (halfW * taper)

               ribbonVertices.append(HighwayRibbonVertex(position: p - axis, routeU: u, uvAcross: 0.0, arcLength: accDist, laneType: route.laneType, congested: congestedFloat, isConduit: 1.0))
               ribbonVertices.append(HighwayRibbonVertex(position: p + axis, routeU: u, uvAcross: 1.0, arcLength: accDist, laneType: route.laneType, congested: congestedFloat, isConduit: 1.0))
            }

            for i in 0..<segs {
               let a = baseV + UInt32(i * RouteConstants.ribbonQuadStride)
               ribbonIndices.append(contentsOf: [a, a + 1, a + 3, a, a + 3, a + 2])
            }
         }
      }

      return (ribbonVertices, ribbonIndices)
   }

   // MARK: - Packet Fleet & Live Bottleneck Congestion Physics

   /// Packet spawning weights, burst grouping, streak geometry, congestion deceleration, and thermal hue constants.
   private enum PacketConstants {
      static let fleetSeed: UInt32 = 990_042
      static let weightExpressway: Float = 3.2
      static let weightEastViaduct: Float = 2.6
      static let weightCongested: Float = 2.3
      static let weightViaduct: Float = 1.9
      static let weightConduit: Float = 1.35

      static let conduitTrackCount = 3
      static let busTrackCount = 5
      static let busTrackFractions: [Float] = [-0.80, -0.40, 0.0, 0.40, 0.80]
      static let congestedForwardProbability: Float = 0.84
      static let conduitReverseTrackIndex = 2
      static let busForwardTrackCutoff = 3
      static let burstStride = 5
      static let burstSlotCutoff = 2
      static let burstGroupSize = 6
      static let burstPhaseMultiplier: Float = 0.193
      static let burstSubPhaseStep: Float = 0.011

      static let laneTypePrimaryThreshold: Float = 0.5
      static let laneTypeSecondaryThreshold: Float = 1.5
      static let laneColorsPrimary: [Int] = [0, 3, 1, 0, 2]
      static let laneColorsSecondary: [Int] = [1, 0, 3, 2, 0]
      static let laneColorsAmber: [Int] = [0, 2, 3, 2, 0]

      static let speedBase: Float = 0.048
      static let speedRange: Float = 0.056
      static let burstSpeedBoost: Float = 1.28
      static let referenceRouteLength: Float = 160.0
      static let minRouteLength: Float = 70.0
      static let busYLift: Float = 0.14

      static let conduitBurstLenBase: Float = 10.5
      static let conduitBurstLenRange: Float = 8.0
      static let conduitNormalLenBase: Float = 6.8
      static let conduitNormalLenRange: Float = 6.2
      static let busBurstLenBase: Float = 10.0
      static let busBurstLenRange: Float = 9.5
      static let busNormalLenBase: Float = 6.0
      static let busNormalLenRange: Float = 7.2

      static let conduitBurstWidthBase: Float = 0.42
      static let conduitBurstWidthRange: Float = 0.22
      static let conduitNormalWidthBase: Float = 0.34
      static let conduitNormalWidthRange: Float = 0.18
      static let busBurstWidthBase: Float = 0.46
      static let busBurstWidthRange: Float = 0.24
      static let busNormalWidthBase: Float = 0.36
      static let busNormalWidthRange: Float = 0.20

      static let burstBrightnessBase: Float = 0.92
      static let burstBrightnessRange: Float = 0.45
      static let normalBrightnessBase: Float = 0.62
      static let normalBrightnessRange: Float = 0.38

      static let defaultScratchWidth: Float = 0.12
      static let spikeSpeedGain: Float = 0.75
      static let nightSpeedReduction: Float = 0.25
      static let spikeBottleneckGain: Float = 0.45
      static let activeCongestionEpsilon: Float = 0.01
      static let congestionStartU: Float = 0.45
      static let congestionSpanU: Float = 0.55
      static let congestionExponentBase: Float = 0.92
      static let congestionExponentSpikeGain: Float = 0.75
      static let congestionCurvePower: Float = 0.80
      static let congestionIntensityGain: Float = 1.20
      static let congestionMinLengthScale: Float = 0.40
      static let congestionLengthShrink: Float = 0.54

      static let conduitDockZoneSpan: Float = 0.08
      static let conduitPinchBase: Float = 0.55
      static let conduitPinchGain: Float = 0.45

      static let colorTypePrimary = 0
      static let colorTypeSecondary = 1
      static let colorTypeAmber = 2
      static let colorTypeBright = 3

      static let hotAmberGreenScale: Float = 0.85
      static let hotAmberBlueScale: Float = 0.35
      static let blazingCrimsonRedScale: Float = 1.48
      static let blazingCrimsonGreenScale: Float = 0.65
      static let blazingCrimsonBlueScale: Float = 0.32
      static let thermalMixGain: Float = 1.25

      static let conduitEdgeFadeMargin: Float = 0.06
      static let busEdgeFadeMargin: Float = 0.04
      static let baseBoostMultiplier: Float = 1.30
      static let spikeBoostGain: Float = 0.65
      static let congestionBoostGain: Float = 0.95
      static let nightBoostReduction: Float = 0.18
      static let spikeLengthGain: Float = 0.25
      static let congestionWidthGain: Float = 0.32
   }

   /// Parallel 3-strand cross-sectional offsets `(right, up)` for taut parabolic inter-node optical bundles.
   private static let conduitStrandOffsets: [StrandOffset] = [
      StrandOffset(right: 0.0, up: 0.24),
      StrandOffset(right: -0.34, up: -0.14),
      StrandOffset(right: 0.34, up: -0.14)
   ]

   /// Creates the deterministic packet fleet distributed across all suspended optical bus channels and parabolic conduits.
   public static func buildPacketFleet(routes: [SampledRoute]) -> [PacketAgentSpec] {
      guard !routes.isEmpty else {
         return []
      }
      var rand = Mulberry32(seed: PacketConstants.fleetSeed)
      let weights: [Float] = routes.map { route in
         if route.name == "grand-expressway" { return PacketConstants.weightExpressway }
         if route.name == "east-viaduct" { return PacketConstants.weightEastViaduct }
         if route.isCongested { return PacketConstants.weightCongested }
         if !route.isConduit { return PacketConstants.weightViaduct }
         return PacketConstants.weightConduit
      }
      let totalWeight = weights.reduce(0.0, +)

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
         let trackIdx = route.isConduit
            ? (idx % PacketConstants.conduitTrackCount)
            : (idx % PacketConstants.busTrackCount)
         let direction: Float = route.isCongested
            ? (rand.nextFloat() < PacketConstants.congestedForwardProbability ? 1.0 : -1.0)
            : (route.isConduit
               ? (trackIdx == PacketConstants.conduitReverseTrackIndex ? -1.0 : 1.0)
               : (trackIdx < PacketConstants.busForwardTrackCutoff ? 1.0 : -1.0))

         let isBurst = (idx % PacketConstants.burstStride) < PacketConstants.burstSlotCutoff
         let burstGroup = Float(idx / PacketConstants.burstGroupSize)
         let basePhase = isBurst
            ? (burstGroup * PacketConstants.burstPhaseMultiplier).truncatingRemainder(dividingBy: 1.0)
               + Float(idx % PacketConstants.burstGroupSize) * PacketConstants.burstSubPhaseStep
            : rand.nextFloat()

         let colorType: Int
         let colorIndex = trackIdx % PacketConstants.busTrackCount
         if route.laneType < PacketConstants.laneTypePrimaryThreshold {
            colorType = PacketConstants.laneColorsPrimary[colorIndex]
         } else if route.laneType < PacketConstants.laneTypeSecondaryThreshold {
            colorType = PacketConstants.laneColorsSecondary[colorIndex]
         } else {
            colorType = PacketConstants.laneColorsAmber[colorIndex]
         }

         let normalizedSpeed = (PacketConstants.speedBase + rand.nextFloat() * PacketConstants.speedRange)
            * (isBurst ? PacketConstants.burstSpeedBoost : 1.0)
            * (PacketConstants.referenceRouteLength / max(PacketConstants.minRouteLength, route.totalLength))

         let laneOffset: Float
         let yLift: Float
         if route.isConduit {
            let strand = Self.conduitStrandOffsets[trackIdx]
            laneOffset = strand.right
            yLift = strand.up
         } else {
            laneOffset = PacketConstants.busTrackFractions[trackIdx] * (route.width * ProjectionConstants.half)
            yLift = PacketConstants.busYLift
         }

         // Razor-thin, elongated long-exposure optical light-trails
         let pktLen: Float = route.isConduit
            ? (isBurst
               ? (PacketConstants.conduitBurstLenBase + rand.nextFloat() * PacketConstants.conduitBurstLenRange)
               : (PacketConstants.conduitNormalLenBase + rand.nextFloat() * PacketConstants.conduitNormalLenRange))
            : (isBurst
               ? (PacketConstants.busBurstLenBase + rand.nextFloat() * PacketConstants.busBurstLenRange)
               : (PacketConstants.busNormalLenBase + rand.nextFloat() * PacketConstants.busNormalLenRange))
         let pktWidth: Float = route.isConduit
            ? (isBurst
               ? (PacketConstants.conduitBurstWidthBase + rand.nextFloat() * PacketConstants.conduitBurstWidthRange)
               : (PacketConstants.conduitNormalWidthBase + rand.nextFloat() * PacketConstants.conduitNormalWidthRange))
            : (isBurst
               ? (PacketConstants.busBurstWidthBase + rand.nextFloat() * PacketConstants.busBurstWidthRange)
               : (PacketConstants.busNormalWidthBase + rand.nextFloat() * PacketConstants.busNormalWidthRange))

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
               brightness: isBurst
                  ? (PacketConstants.burstBrightnessBase + rand.nextFloat() * PacketConstants.burstBrightnessRange)
                  : (PacketConstants.normalBrightnessBase + rand.nextFloat() * PacketConstants.normalBrightnessRange)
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
               width: PacketConstants.defaultScratchWidth,
               color: palette.primary,
               boost: 1.0
            ),
            count: fleet.count
         )
      }

      let speedMultiplier = (1.0 + spikeAmp * PacketConstants.spikeSpeedGain) * (1.0 - nightFactor * PacketConstants.nightSpeedReduction)
      let activeBottleneck = min(1.0, max(0.0, bottleneckIntensity + spikeAmp * PacketConstants.spikeBottleneckGain))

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
         if spec.isCongestedRoute && spec.direction > 0.0 && activeBottleneck > PacketConstants.activeCongestionEpsilon {
            if rawU > PacketConstants.congestionStartU {
               let k = (rawU - PacketConstants.congestionStartU) / PacketConstants.congestionSpanU
               let exponent = 1.0
                  + (PacketConstants.congestionExponentBase + spikeAmp * PacketConstants.congestionExponentSpikeGain) * activeBottleneck
               u = PacketConstants.congestionStartU + PacketConstants.congestionSpanU * (1.0 - pow(1.0 - k, exponent))
               congestion = min(1.0, pow(k, PacketConstants.congestionCurvePower) * activeBottleneck * PacketConstants.congestionIntensityGain)
               lengthScale = max(PacketConstants.congestionMinLengthScale, 1.0 - congestion * PacketConstants.congestionLengthShrink)
            }
         }

         let sample = route.sample(at: u)
         let worldPos: SIMD3<Float>
         if route.isConduit {
            let up = safeNormalize(simd_cross(sample.right, sample.tangent), fallback: SIMD3<Float>(0.0, 1.0, 0.0))
            let dockIn = min(1.0, max(0.0, u / PacketConstants.conduitDockZoneSpan))
            let dockOut = min(1.0, max(0.0, (1.0 - u) / PacketConstants.conduitDockZoneSpan))
            let sIn = dockIn * dockIn * (RouteConstants.smoothstepCoeffA - RouteConstants.smoothstepCoeffB * dockIn)
            let sOut = dockOut * dockOut * (RouteConstants.smoothstepCoeffA - RouteConstants.smoothstepCoeffB * dockOut)
            let pinch = PacketConstants.conduitPinchBase + PacketConstants.conduitPinchGain * min(sIn, sOut)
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
         case PacketConstants.colorTypePrimary:
            color = palette.primary
         case PacketConstants.colorTypeSecondary:
            color = palette.secondary
         case PacketConstants.colorTypeAmber:
            color = palette.amber
         case PacketConstants.colorTypeBright:
            color = palette.bright
         default:
            color = palette.crimson
         }

         if congestion > PacketConstants.activeCongestionEpsilon {
            let hotAmber = SIMD3<Float>(
               max(palette.amber.x, 1.0),
               palette.amber.y * PacketConstants.hotAmberGreenScale,
               palette.amber.z * PacketConstants.hotAmberBlueScale
            )
            let blazingCrimson = SIMD3<Float>(
               palette.crimson.x * PacketConstants.blazingCrimsonRedScale,
               palette.crimson.y * PacketConstants.blazingCrimsonGreenScale,
               palette.crimson.z * PacketConstants.blazingCrimsonBlueScale
            )
            let thermal = simd_mix(hotAmber, blazingCrimson, SIMD3<Float>(repeating: min(1.0, congestion * PacketConstants.thermalMixGain)))
            color = simd_mix(color, thermal, SIMD3<Float>(repeating: congestion))
         }

         // Closed orbital rings stay continuously lit; docked/horizon routes taper cleanly at ends
         let edgeFade: Float
         if route.isClosed {
            edgeFade = 1.0
         } else {
            let margin: Float = route.isConduit ? PacketConstants.conduitEdgeFadeMargin : PacketConstants.busEdgeFadeMargin
            let tIn = min(1.0, max(0.0, u / margin))
            let tOut = min(1.0, max(0.0, (1.0 - u) / margin))
            let smoothIn = tIn * tIn * (RouteConstants.smoothstepCoeffA - RouteConstants.smoothstepCoeffB * tIn)
            let smoothOut = tOut * tOut * (RouteConstants.smoothstepCoeffA - RouteConstants.smoothstepCoeffB * tOut)
            edgeFade = smoothIn * smoothOut
         }

         let boost = spec.brightness
            * edgeFade
            * (PacketConstants.baseBoostMultiplier + spikeAmp * PacketConstants.spikeBoostGain + congestion * PacketConstants.congestionBoostGain)
            * (1.0 - nightFactor * PacketConstants.nightBoostReduction)

         output[idx] = PacketInstance(
            position: worldPos,
            length: spec.length * lengthScale * (1.0 + spikeAmp * PacketConstants.spikeLengthGain),
            tangent: sample.tangent * spec.direction,
            width: spec.width * (1.0 + congestion * PacketConstants.congestionWidthGain),
            color: color,
            boost: boost
         )
      }
   }

   // MARK: - Private Hero Citadels & Route Builders

   /// Declarative specification for an axis-aligned architectural box tier scaled by `(ws, hs)`.
   private struct BoxTierSpec: Sendable {
      let offsetX: Float
      let baseY: Float
      let offsetZ: Float
      let width: Float
      let height: Float
      let depth: Float
      let partType: Float
      let roofType: Float
   }

   /// Declarative specification for a tapered architectural tier scaled by `(ws, hs)`.
   private struct TaperedTierSpec: Sendable {
      let baseY: Float
      let bottomWidth: Float
      let topWidth: Float
      let height: Float
      let partType: Float
      let roofType: Float
   }

   /// Declarative specification for four symmetric corner pilasters scaled by `(ws, hs)`.
   private struct CornerPilasterSpec: Sendable {
      let cornerOffset: Float
      let baseY: Float
      let width: Float
      let height: Float
   }

   /// Declarative architectural geometry tables matching Windows `MetropolisSceneBuilder.cs` (with mechanical louver cores and zero garish neon collars).
   private enum CitadelSpecs {
      static let unitSigns: [Float] = [-1.0, 1.0]

      // Primary flagship tower (role 1.0)
      static let wsId: Float = 1.0
      static let wsRefHeight: Float = 82.5
      static let wsCoveFaceScale: Float = 6.4
      static let wsCoveFaceOffset: Float = 0.16
      static let wsCoveOffsets: [Float] = [-2.5, 2.5]
      static let wsCoveY: Float = 15.2
      static let wsCoveWidth: Float = 0.20
      static let wsCoveHeight: Float = 30.4
      static let wsCoveDepth: Float = 0.22
      static let wsCrownCapWidth: Float = 2.2
      static let wsCrownCapHeight: Float = 2.6
      static let wsSpirePrimaryOffsetX: Float = -1.6
      static let wsSpirePrimaryOffsetZ: Float = 0.5
      static let wsSpirePrimaryWidth: Float = 0.22
      static let wsSpirePrimaryHeight: Float = 13.5
      static let wsSpireSecondaryOffsetX: Float = 1.7
      static let wsSpireSecondaryOffsetZ: Float = -0.5
      static let wsSpireSecondaryWidth: Float = 0.18
      static let wsSpireSecondaryHeight: Float = 10.2

      static let wsTiers: [BoxTierSpec] = [
         BoxTierSpec(offsetX: 0.0, baseY: 0.0, offsetZ: 0.0, width: 16.0, height: 14.0, depth: 16.0, partType: PartType.wall, roofType: PartType.roofOrTrim),
         BoxTierSpec(offsetX: 0.0, baseY: 14.0, offsetZ: 0.0, width: 16.6, height: 0.8, depth: 16.6, partType: PartType.roofOrTrim, roofType: PartType.roofOrTrim),
         BoxTierSpec(offsetX: 0.0, baseY: 14.8, offsetZ: 0.0, width: 12.8, height: 31.2, depth: 12.8, partType: PartType.wall, roofType: PartType.roofOrTrim),
         BoxTierSpec(offsetX: 0.0, baseY: 46.0, offsetZ: 0.0, width: 12.0, height: 2.4, depth: 12.0, partType: PartType.mechanicalCore, roofType: PartType.roofOrTrim),
         BoxTierSpec(offsetX: 0.0, baseY: 48.4, offsetZ: 0.0, width: 12.6, height: 0.7, depth: 12.6, partType: PartType.roofOrTrim, roofType: PartType.roofOrTrim),
         BoxTierSpec(offsetX: 0.0, baseY: 49.1, offsetZ: 0.0, width: 10.2, height: 17.4, depth: 10.2, partType: PartType.wall, roofType: PartType.roofOrTrim),
         BoxTierSpec(offsetX: 0.0, baseY: 66.5, offsetZ: 0.0, width: 9.4, height: 2.0, depth: 9.4, partType: PartType.mechanicalCore, roofType: PartType.roofOrTrim),
         BoxTierSpec(offsetX: 0.0, baseY: 68.5, offsetZ: 0.0, width: 8.0, height: 9.5, depth: 8.0, partType: PartType.wall, roofType: PartType.roofOrTrim),
         BoxTierSpec(offsetX: 0.0, baseY: 78.0, offsetZ: 0.0, width: 5.8, height: 4.5, depth: 5.8, partType: PartType.roofOrTrim, roofType: PartType.roofOrTrim)
      ]

      static let wsPilasters: [CornerPilasterSpec] = [
         CornerPilasterSpec(cornerOffset: 8.0, baseY: 0.0, width: 1.15, height: 14.0),
         CornerPilasterSpec(cornerOffset: 6.4, baseY: 14.8, width: 0.98, height: 31.2),
         CornerPilasterSpec(cornerOffset: 5.1, baseY: 49.1, width: 0.78, height: 17.4)
      ]

      // Compute monolith bastion (role 2.0) — mechanical louver band, zero 80's neon collar
      static let dhId: Float = 2.0
      static let dhRefHeight: Float = 68.0
      static let dhSpirePrimaryOffsetX: Float = -1.8
      static let dhSpirePrimaryOffsetZ: Float = 0.7
      static let dhSpirePrimaryWidth: Float = 0.22
      static let dhSpirePrimaryHeight: Float = 13.5
      static let dhSpireSecondaryOffsetX: Float = 2.0
      static let dhSpireSecondaryOffsetZ: Float = -0.9
      static let dhSpireSecondaryWidth: Float = 0.18
      static let dhSpireSecondaryHeight: Float = 9.6

      static let dhTaperedTiers: [TaperedTierSpec] = [
         TaperedTierSpec(baseY: 0.0, bottomWidth: 16.0, topWidth: 13.6, height: 18.0, partType: PartType.wall, roofType: PartType.roofOrTrim),
         TaperedTierSpec(baseY: 19.2, bottomWidth: 13.4, topWidth: 11.4, height: 33.3, partType: PartType.wall, roofType: PartType.roofOrTrim)
      ]

      static let dhBoxTiers: [BoxTierSpec] = [
         BoxTierSpec(offsetX: 0.0, baseY: 18.0, offsetZ: 0.0, width: 14.0, height: 1.2, depth: 14.0, partType: PartType.roofOrTrim, roofType: PartType.roofOrTrim),
         BoxTierSpec(offsetX: 0.0, baseY: 52.5, offsetZ: 0.0, width: 11.0, height: 2.2, depth: 11.0, partType: PartType.mechanicalCore, roofType: PartType.roofOrTrim),
         BoxTierSpec(offsetX: 0.0, baseY: 54.7, offsetZ: 0.0, width: 12.0, height: 0.8, depth: 12.0, partType: PartType.roofOrTrim, roofType: PartType.roofOrTrim),
         BoxTierSpec(offsetX: 0.0, baseY: 55.5, offsetZ: 0.0, width: 11.2, height: 8.0, depth: 11.2, partType: PartType.wall, roofType: PartType.roofOrTrim),
         BoxTierSpec(offsetX: 0.0, baseY: 63.5, offsetZ: 0.0, width: 8.6, height: 4.5, depth: 8.6, partType: PartType.roofOrTrim, roofType: PartType.roofOrTrim)
      ]

      static let dhPilasters: [CornerPilasterSpec] = [
         CornerPilasterSpec(cornerOffset: 5.6, baseY: 55.5, width: 0.78, height: 8.0)
      ]

      // Crystalline stepped spire (role 3.0)
      static let grId: Float = 3.0
      static let grRefHeight: Float = 64.5
      static let grBaseTier = TaperedTierSpec(baseY: 0.0, bottomWidth: 14.8, topWidth: 12.0, height: 22.0, partType: PartType.wall, roofType: PartType.roofOrTrim)
      static let grSpireWidth: Float = 0.22
      static let grSpireHeight: Float = 13.5

      static let grBoxTiers: [BoxTierSpec] = [
         BoxTierSpec(offsetX: 0.0, baseY: 22.0, offsetZ: 0.0, width: 12.4, height: 0.8, depth: 12.4, partType: PartType.roofOrTrim, roofType: PartType.roofOrTrim),
         BoxTierSpec(offsetX: 0.0, baseY: 22.8, offsetZ: 0.0, width: 11.6, height: 28.7, depth: 11.6, partType: PartType.wall, roofType: PartType.roofOrTrim),
         BoxTierSpec(offsetX: 0.0, baseY: 51.5, offsetZ: 0.0, width: 10.6, height: 1.9, depth: 10.6, partType: PartType.mechanicalCore, roofType: PartType.roofOrTrim),
         BoxTierSpec(offsetX: 0.0, baseY: 53.4, offsetZ: 0.0, width: 9.4, height: 8.1, depth: 9.4, partType: PartType.wall, roofType: PartType.roofOrTrim),
         BoxTierSpec(offsetX: 0.0, baseY: 61.5, offsetZ: 0.0, width: 6.4, height: 3.0, depth: 6.4, partType: PartType.roofOrTrim, roofType: PartType.roofOrTrim)
      ]

      static let grPilasters: [CornerPilasterSpec] = [
         CornerPilasterSpec(cornerOffset: 5.8, baseY: 22.8, width: 0.88, height: 28.7)
      ]

      // Tri-wing gateway hub (role 4.0) — crisp architectural curtain walls, zero vertical neon fins
      static let lrId: Float = 4.0
      static let lrRefHeight: Float = 62.2
      static let lrSpirePrimaryOffsetX: Float = -1.3
      static let lrSpirePrimaryWidth: Float = 0.22
      static let lrSpirePrimaryHeight: Float = 12.8
      static let lrSpireSecondaryOffsetX: Float = 1.7
      static let lrSpireSecondaryWidth: Float = 0.18
      static let lrSpireSecondaryHeight: Float = 9.0

      static let lrBoxTiers: [BoxTierSpec] = [
         BoxTierSpec(offsetX: 0.0, baseY: 0.0, offsetZ: 0.0, width: 16.4, height: 16.0, depth: 12.2, partType: PartType.wall, roofType: PartType.roofOrTrim),
         BoxTierSpec(offsetX: 0.0, baseY: 16.0, offsetZ: 0.0, width: 16.8, height: 0.7, depth: 12.6, partType: PartType.roofOrTrim, roofType: PartType.roofOrTrim),
         BoxTierSpec(offsetX: -5.0, baseY: 16.7, offsetZ: 0.0, width: 5.4, height: 41.3, depth: 9.8, partType: PartType.wall, roofType: PartType.roofOrTrim),
         BoxTierSpec(offsetX: 0.0, baseY: 16.7, offsetZ: 0.0, width: 4.4, height: 41.3, depth: 8.2, partType: PartType.wall, roofType: PartType.roofOrTrim),
         BoxTierSpec(offsetX: 5.0, baseY: 16.7, offsetZ: 0.0, width: 5.4, height: 41.3, depth: 9.8, partType: PartType.wall, roofType: PartType.roofOrTrim),
         BoxTierSpec(offsetX: 0.0, baseY: 58.0, offsetZ: 0.0, width: 12.8, height: 4.2, depth: 8.4, partType: PartType.roofOrTrim, roofType: PartType.roofOrTrim)
      ]
   }

   /// Normalizes vector `v`, returning `fallback` when its magnitude is below `ProjectionConstants.normalizeEpsilon`.
   private static func safeNormalize(_ v: SIMD3<Float>, fallback: SIMD3<Float>) -> SIMD3<Float> {
      let len = simd_length(v)
      return len > ProjectionConstants.normalizeEpsilon ? (v / len) : fallback
   }

   /// Appends the stepped flagship citadel seated on a battered concrete seawall foundation with proud corner pilasters, coves, and twin spires.
   private static func appendWorkstationCitadel(to mb: inout CityMeshBuilder, id: Float, role: Float, cx: Float, cz: Float, h0: Float, ws: Float) {
      let hs: Float = h0 / CitadelSpecs.wsRefHeight

      for tier in CitadelSpecs.wsTiers {
         var baseY = tier.baseY * hs
         var tierH = tier.height * hs
         if tier.baseY <= ProjectionConstants.normalizeEpsilon && tier.partType == PartType.wall {
            appendSeawallFoundationPlinth(
               to: &mb, cx: cx + tier.offsetX * ws, cz: cz + tier.offsetZ * ws,
               bodyWidth: tier.width * ws, bodyDepth: tier.depth * ws,
               topY: FoundationConstants.topY, ledgeY: FoundationConstants.ledgeY,
               bottomOutset: FoundationConstants.bottomOutset * ws,
               waterlineOutset: FoundationConstants.waterlineOutset * ws,
               terraceOutset: FoundationConstants.terraceOutset * ws,
               id: id, role: role, towerH: h0
            )
            let topY = baseY + tierH
            baseY = FoundationConstants.topY
            tierH = max(FoundationConstants.minTierBodyHeight, topY - FoundationConstants.topY)
         }
         mb.addBox(
            cx: cx + tier.offsetX * ws, y0: baseY, cz: cz + tier.offsetZ * ws,
            w: tier.width * ws, h: tierH, d: tier.depth * ws,
            bldId: id, role: role, towerH: h0, partType: tier.partType, roofType: tier.roofType
         )
      }

      for pilaster in CitadelSpecs.wsPilasters {
         var baseY = pilaster.baseY * hs
         var pilH = pilaster.height * hs
         if pilaster.baseY <= ProjectionConstants.normalizeEpsilon {
            let topY = baseY + pilH
            baseY = FoundationConstants.topY
            pilH = max(BuildingConstants.pilasterMinHeight, topY - FoundationConstants.topY)
         }
         appendProudCornerPilasters(
            to: &mb, cx: cx, cz: cz,
            wallHalfW: pilaster.cornerOffset * ws, wallHalfD: pilaster.cornerOffset * ws,
            y0: baseY, height: pilH, size: pilaster.width * ws,
            bldId: id, role: role, towerH: h0
         )
      }

      let coveFace = CitadelSpecs.wsCoveFaceScale * ws + CitadelSpecs.wsCoveFaceOffset
      for rawOff in CitadelSpecs.wsCoveOffsets {
         let off = rawOff * ws
         mb.addBox(cx: cx + off, y0: CitadelSpecs.wsCoveY * hs, cz: cz + coveFace, w: CitadelSpecs.wsCoveWidth, h: CitadelSpecs.wsCoveHeight * hs, d: CitadelSpecs.wsCoveDepth, bldId: id, role: role, towerH: h0, partType: PartType.glowFin, roofType: PartType.roofOrTrim)
         mb.addBox(cx: cx + off, y0: CitadelSpecs.wsCoveY * hs, cz: cz - coveFace, w: CitadelSpecs.wsCoveWidth, h: CitadelSpecs.wsCoveHeight * hs, d: CitadelSpecs.wsCoveDepth, bldId: id, role: role, towerH: h0, partType: PartType.glowFin, roofType: PartType.roofOrTrim)
         mb.addBox(cx: cx + coveFace, y0: CitadelSpecs.wsCoveY * hs, cz: cz + off, w: CitadelSpecs.wsCoveDepth, h: CitadelSpecs.wsCoveHeight * hs, d: CitadelSpecs.wsCoveWidth, bldId: id, role: role, towerH: h0, partType: PartType.glowFin, roofType: PartType.roofOrTrim)
         mb.addBox(cx: cx - coveFace, y0: CitadelSpecs.wsCoveY * hs, cz: cz + off, w: CitadelSpecs.wsCoveDepth, h: CitadelSpecs.wsCoveHeight * hs, d: CitadelSpecs.wsCoveWidth, bldId: id, role: role, towerH: h0, partType: PartType.glowFin, roofType: PartType.roofOrTrim)
      }

      mb.addBox(
         cx: cx, y0: h0, cz: cz,
         w: CitadelSpecs.wsCrownCapWidth * ws, h: CitadelSpecs.wsCrownCapHeight * hs, d: CitadelSpecs.wsCrownCapWidth * ws,
         bldId: id, role: role, towerH: h0, partType: PartType.mechanicalCore, roofType: PartType.roofOrTrim
      )
      mb.addBox(
         cx: cx + CitadelSpecs.wsSpirePrimaryOffsetX * ws, y0: h0, cz: cz + CitadelSpecs.wsSpirePrimaryOffsetZ * ws,
         w: CitadelSpecs.wsSpirePrimaryWidth, h: CitadelSpecs.wsSpirePrimaryHeight * hs, d: CitadelSpecs.wsSpirePrimaryWidth,
         bldId: id, role: role, towerH: h0, partType: PartType.spire, roofType: PartType.spire
      )
      mb.addBox(
         cx: cx + CitadelSpecs.wsSpireSecondaryOffsetX * ws, y0: h0, cz: cz + CitadelSpecs.wsSpireSecondaryOffsetZ * ws,
         w: CitadelSpecs.wsSpireSecondaryWidth, h: CitadelSpecs.wsSpireSecondaryHeight * hs, d: CitadelSpecs.wsSpireSecondaryWidth,
         bldId: id, role: role, towerH: h0, partType: PartType.spire, roofType: PartType.spire
      )
   }

   /// Appends the tapered compute monolith citadel seated on a battered concrete seawall foundation with louver band, pilasters, and dual spires.
   private static func appendDarkHorseCitadel(to mb: inout CityMeshBuilder, id: Float, role: Float, cx: Float, cz: Float, h0: Float, ws: Float) {
      let hs: Float = h0 / CitadelSpecs.dhRefHeight

      for tier in CitadelSpecs.dhTaperedTiers {
         var baseY = tier.baseY * hs
         var tierH = tier.height * hs
         if tier.baseY <= ProjectionConstants.normalizeEpsilon && tier.partType == PartType.wall {
            appendSeawallFoundationPlinth(
               to: &mb, cx: cx, cz: cz,
               bodyWidth: tier.bottomWidth * ws, bodyDepth: tier.bottomWidth * ws,
               topY: FoundationConstants.topY, ledgeY: FoundationConstants.ledgeY,
               bottomOutset: FoundationConstants.bottomOutset * ws,
               waterlineOutset: FoundationConstants.waterlineOutset * ws,
               terraceOutset: FoundationConstants.terraceOutset * ws,
               id: id, role: role, towerH: h0
            )
            let topY = baseY + tierH
            baseY = FoundationConstants.topY
            tierH = max(FoundationConstants.minTierBodyHeight, topY - FoundationConstants.topY)
         }
         mb.addTaperedBox(
            cx: cx, y0: baseY, cz: cz,
            w0: tier.bottomWidth * ws, d0: tier.bottomWidth * ws,
            w1: tier.topWidth * ws, d1: tier.topWidth * ws,
            h: tierH,
            bldId: id, role: role, towerH: h0, partType: tier.partType, roofType: tier.roofType
         )
      }
      for tier in CitadelSpecs.dhBoxTiers {
         mb.addBox(
            cx: cx + tier.offsetX * ws, y0: tier.baseY * hs, cz: cz + tier.offsetZ * ws,
            w: tier.width * ws, h: tier.height * hs, d: tier.depth * ws,
            bldId: id, role: role, towerH: h0, partType: tier.partType, roofType: tier.roofType
         )
      }
      for pilaster in CitadelSpecs.dhPilasters {
         appendProudCornerPilasters(
            to: &mb, cx: cx, cz: cz,
            wallHalfW: pilaster.cornerOffset * ws, wallHalfD: pilaster.cornerOffset * ws,
            y0: pilaster.baseY * hs, height: pilaster.height * hs, size: pilaster.width * ws,
            bldId: id, role: role, towerH: h0
         )
      }

      mb.addBox(
         cx: cx + CitadelSpecs.dhSpirePrimaryOffsetX * ws, y0: h0, cz: cz + CitadelSpecs.dhSpirePrimaryOffsetZ * ws,
         w: CitadelSpecs.dhSpirePrimaryWidth, h: CitadelSpecs.dhSpirePrimaryHeight * hs, d: CitadelSpecs.dhSpirePrimaryWidth,
         bldId: id, role: role, towerH: h0, partType: PartType.spire, roofType: PartType.spire
      )
      mb.addBox(
         cx: cx + CitadelSpecs.dhSpireSecondaryOffsetX * ws, y0: h0, cz: cz + CitadelSpecs.dhSpireSecondaryOffsetZ * ws,
         w: CitadelSpecs.dhSpireSecondaryWidth, h: CitadelSpecs.dhSpireSecondaryHeight * hs, d: CitadelSpecs.dhSpireSecondaryWidth,
         bldId: id, role: role, towerH: h0, partType: PartType.spire, roofType: PartType.spire
      )
   }

   /// Appends the stepped crystalline spire citadel seated on a battered concrete seawall foundation with tapered podium, louver core, and mast.
   private static func appendGroguCitadel(to mb: inout CityMeshBuilder, id: Float, role: Float, cx: Float, cz: Float, h0: Float, ws: Float) {
      let hs: Float = h0 / CitadelSpecs.grRefHeight

      let base = CitadelSpecs.grBaseTier
      appendSeawallFoundationPlinth(
         to: &mb, cx: cx, cz: cz,
         bodyWidth: base.bottomWidth * ws, bodyDepth: base.bottomWidth * ws,
         topY: FoundationConstants.topY, ledgeY: FoundationConstants.ledgeY,
         bottomOutset: FoundationConstants.bottomOutset * ws,
         waterlineOutset: FoundationConstants.waterlineOutset * ws,
         terraceOutset: FoundationConstants.terraceOutset * ws,
         id: id, role: role, towerH: h0
      )
      let baseGlassH = max(FoundationConstants.minTierBodyHeight, base.height * hs - FoundationConstants.topY)
      mb.addTaperedBox(
         cx: cx, y0: FoundationConstants.topY, cz: cz,
         w0: base.bottomWidth * ws, d0: base.bottomWidth * ws,
         w1: base.topWidth * ws, d1: base.topWidth * ws,
         h: baseGlassH,
         bldId: id, role: role, towerH: h0, partType: base.partType, roofType: base.roofType
      )
      for tier in CitadelSpecs.grBoxTiers {
         mb.addBox(
            cx: cx + tier.offsetX * ws, y0: tier.baseY * hs, cz: cz + tier.offsetZ * ws,
            w: tier.width * ws, h: tier.height * hs, d: tier.depth * ws,
            bldId: id, role: role, towerH: h0, partType: tier.partType, roofType: tier.roofType
         )
      }
      for pilaster in CitadelSpecs.grPilasters {
         appendProudCornerPilasters(
            to: &mb, cx: cx, cz: cz,
            wallHalfW: pilaster.cornerOffset * ws, wallHalfD: pilaster.cornerOffset * ws,
            y0: pilaster.baseY * hs, height: pilaster.height * hs, size: pilaster.width * ws,
            bldId: id, role: role, towerH: h0
         )
      }

      mb.addBox(
         cx: cx, y0: h0, cz: cz,
         w: CitadelSpecs.grSpireWidth, h: CitadelSpecs.grSpireHeight * hs, d: CitadelSpecs.grSpireWidth,
         bldId: id, role: role, towerH: h0, partType: PartType.spire, roofType: PartType.spire
      )
   }

   /// Appends the tri-wing gateway fortress citadel seated on a battered concrete seawall foundation with smoked-glass wings and offset spires.
   private static func appendLoreCitadel(to mb: inout CityMeshBuilder, id: Float, role: Float, cx: Float, cz: Float, h0: Float, ws: Float) {
      let hs: Float = h0 / CitadelSpecs.lrRefHeight

      for tier in CitadelSpecs.lrBoxTiers {
         var baseY = tier.baseY * hs
         var tierH = tier.height * hs
         if tier.baseY <= ProjectionConstants.normalizeEpsilon && tier.partType == PartType.wall {
            appendSeawallFoundationPlinth(
               to: &mb, cx: cx + tier.offsetX * ws, cz: cz + tier.offsetZ * ws,
               bodyWidth: tier.width * ws, bodyDepth: tier.depth * ws,
               topY: FoundationConstants.topY, ledgeY: FoundationConstants.ledgeY,
               bottomOutset: FoundationConstants.bottomOutset * ws,
               waterlineOutset: FoundationConstants.waterlineOutset * ws,
               terraceOutset: FoundationConstants.terraceOutset * ws,
               id: id, role: role, towerH: h0
            )
            let topY = baseY + tierH
            baseY = FoundationConstants.topY
            tierH = max(FoundationConstants.minTierBodyHeight, topY - FoundationConstants.topY)
         }
         mb.addBox(
            cx: cx + tier.offsetX * ws, y0: baseY, cz: cz + tier.offsetZ * ws,
            w: tier.width * ws, h: tierH, d: tier.depth * ws,
            bldId: id, role: role, towerH: h0, partType: tier.partType, roofType: tier.roofType
         )
      }

      mb.addBox(
         cx: cx + CitadelSpecs.lrSpirePrimaryOffsetX * ws, y0: h0, cz: cz,
         w: CitadelSpecs.lrSpirePrimaryWidth, h: CitadelSpecs.lrSpirePrimaryHeight * hs, d: CitadelSpecs.lrSpirePrimaryWidth,
         bldId: id, role: role, towerH: h0, partType: PartType.spire, roofType: PartType.spire
      )
      mb.addBox(
         cx: cx + CitadelSpecs.lrSpireSecondaryOffsetX * ws, y0: h0, cz: cz,
         w: CitadelSpecs.lrSpireSecondaryWidth, h: CitadelSpecs.lrSpireSecondaryHeight * hs, d: CitadelSpecs.lrSpireSecondaryWidth,
         bldId: id, role: role, towerH: h0, partType: PartType.spire, roofType: PartType.spire
      )
   }

   /// Appends a broad terraced storage bastion tower suited to high-capacity archive and NAS fleet hosts.
   private static func appendStorageBastionCitadel(to mb: inout CityMeshBuilder, id: Float, role: Float, cx: Float, cz: Float, h0: Float, ws: Float) {
      let hs = h0 / 64.0
      let baseW: Float = 16.8 * ws
      let baseD: Float = 14.8 * ws
      appendSeawallFoundationPlinth(
         to: &mb, cx: cx, cz: cz, bodyWidth: baseW, bodyDepth: baseD,
         topY: FoundationConstants.topY, ledgeY: FoundationConstants.ledgeY,
         bottomOutset: FoundationConstants.bottomOutset * ws,
         waterlineOutset: FoundationConstants.waterlineOutset * ws,
         terraceOutset: FoundationConstants.terraceOutset * ws,
         id: id, role: role, towerH: h0
      )
      let lowerGlassH = max(FoundationConstants.minTierBodyHeight, 22.0 * hs - FoundationConstants.topY)
      mb.addBox(cx: cx, y0: FoundationConstants.topY, cz: cz, w: baseW, h: lowerGlassH, d: baseD, bldId: id, role: role, towerH: h0, partType: PartType.wall, roofType: PartType.roofOrTrim)
      mb.addBox(cx: cx, y0: 22.0 * hs, cz: cz, w: 17.2 * ws, h: 1.4 * hs, d: 15.2 * ws, bldId: id, role: role, towerH: h0, partType: PartType.mechanicalCore, roofType: PartType.roofOrTrim)
      mb.addBox(cx: cx, y0: 23.4 * hs, cz: cz, w: 14.2 * ws, h: 24.6 * hs, d: 12.6 * ws, bldId: id, role: role, towerH: h0, partType: PartType.wall, roofType: PartType.roofOrTrim)
      mb.addBox(cx: cx, y0: 48.0 * hs, cz: cz, w: 14.6 * ws, h: 1.8 * hs, d: 13.0 * ws, bldId: id, role: role, towerH: h0, partType: PartType.mechanicalCore, roofType: PartType.roofOrTrim)
      mb.addBox(cx: cx, y0: 49.8 * hs, cz: cz, w: 10.6 * ws, h: 10.2 * hs, d: 9.6 * ws, bldId: id, role: role, towerH: h0, partType: PartType.wall, roofType: PartType.roofOrTrim)
      mb.addBox(cx: cx, y0: 60.0 * hs, cz: cz, w: 8.0 * ws, h: 4.0 * hs, d: 7.4 * ws, bldId: id, role: role, towerH: h0, partType: PartType.roofOrTrim, roofType: PartType.roofOrTrim)
      appendProudCornerPilasters(to: &mb, cx: cx, cz: cz, wallHalfW: baseW * 0.5, wallHalfD: baseD * 0.5, y0: FoundationConstants.topY, height: lowerGlassH, size: 1.05 * ws, bldId: id, role: role, towerH: h0)
      appendProudCornerPilasters(to: &mb, cx: cx, cz: cz, wallHalfW: 7.1 * ws, wallHalfD: 6.3 * ws, y0: 23.4 * hs, height: 24.6 * hs, size: 0.85 * ws, bldId: id, role: role, towerH: h0)
      mb.addBox(cx: cx - 1.4 * ws, y0: h0, cz: cz, w: 0.22, h: 11.5 * hs, d: 0.22, bldId: id, role: role, towerH: h0, partType: PartType.spire, roofType: PartType.spire)
      mb.addBox(cx: cx + 1.5 * ws, y0: h0, cz: cz, w: 0.18, h: 8.6 * hs, d: 0.18, bldId: id, role: role, towerH: h0, partType: PartType.spire, roofType: PartType.spire)
   }

   /// Appends a modern tiered setback curtain-wall skyscraper for general-purpose peer workstations.
   private static func appendSetbackCurtainTower(to mb: inout CityMeshBuilder, id: Float, role: Float, cx: Float, cz: Float, h0: Float, ws: Float) {
      let hs = h0 / 66.0
      let baseW: Float = 14.8 * ws
      appendSeawallFoundationPlinth(
         to: &mb, cx: cx, cz: cz, bodyWidth: baseW, bodyDepth: baseW,
         topY: FoundationConstants.topY, ledgeY: FoundationConstants.ledgeY,
         bottomOutset: FoundationConstants.bottomOutset * ws,
         waterlineOutset: FoundationConstants.waterlineOutset * ws,
         terraceOutset: FoundationConstants.terraceOutset * ws,
         id: id, role: role, towerH: h0
      )
      let baseGlassH = max(FoundationConstants.minTierBodyHeight, 24.0 * hs - FoundationConstants.topY)
      mb.addBox(cx: cx, y0: FoundationConstants.topY, cz: cz, w: baseW, h: baseGlassH, d: baseW, bldId: id, role: role, towerH: h0, partType: PartType.wall, roofType: PartType.roofOrTrim)
      mb.addBox(cx: cx, y0: 24.0 * hs, cz: cz, w: 15.2 * ws, h: 0.9 * hs, d: 15.2 * ws, bldId: id, role: role, towerH: h0, partType: PartType.roofOrTrim, roofType: PartType.roofOrTrim)
      mb.addBox(cx: cx, y0: 24.9 * hs, cz: cz, w: 12.2 * ws, h: 21.6 * hs, d: 12.2 * ws, bldId: id, role: role, towerH: h0, partType: PartType.wall, roofType: PartType.roofOrTrim)
      mb.addBox(cx: cx, y0: 46.5 * hs, cz: cz, w: 11.6 * ws, h: 2.0 * hs, d: 11.6 * ws, bldId: id, role: role, towerH: h0, partType: PartType.mechanicalCore, roofType: PartType.roofOrTrim)
      mb.addBox(cx: cx, y0: 48.5 * hs, cz: cz, w: 9.6 * ws, h: 13.5 * hs, d: 9.6 * ws, bldId: id, role: role, towerH: h0, partType: PartType.wall, roofType: PartType.roofOrTrim)
      mb.addBox(cx: cx, y0: 62.0 * hs, cz: cz, w: 6.8 * ws, h: 4.0 * hs, d: 6.8 * ws, bldId: id, role: role, towerH: h0, partType: PartType.roofOrTrim, roofType: PartType.roofOrTrim)
      appendProudCornerPilasters(to: &mb, cx: cx, cz: cz, wallHalfW: baseW * 0.5, wallHalfD: baseW * 0.5, y0: FoundationConstants.topY, height: baseGlassH, size: 0.92 * ws, bldId: id, role: role, towerH: h0)
      appendProudCornerPilasters(to: &mb, cx: cx, cz: cz, wallHalfW: 6.1 * ws, wallHalfD: 6.1 * ws, y0: 24.9 * hs, height: 21.6 * hs, size: 0.78 * ws, bldId: id, role: role, towerH: h0)
      mb.addBox(cx: cx, y0: h0, cz: cz, w: 0.22, h: 12.2 * hs, d: 0.22, bldId: id, role: role, towerH: h0, partType: PartType.spire, roofType: PartType.spire)
   }

   /// Appends the reference unscaled Darth outer-rim steel lattice tower with split cruciform upper crossarms.
   private static func appendDarthSteelLattice(to mb: inout CityMeshBuilder) {
      let id = BuildingConstants.darthSlotId
      let role = BuildingConstants.darthSlotId
      let cx = BuildingConstants.darthCenterX
      let cz = BuildingConstants.darthCenterZ
      let h0 = BuildingConstants.latticeRefHeight
      mb.addBox(
         cx: cx, y0: 0.0, cz: cz,
         w: BuildingConstants.latticeBaseWidth, h: BuildingConstants.latticeBaseHeight, d: BuildingConstants.latticeBaseWidth,
         bldId: id, role: role, towerH: h0, partType: PartType.steelLattice, roofType: PartType.steelLattice
      )

      let levels = BuildingConstants.latticeLevels

      /// Computes the four world-space corner vertices for an unscaled Darth lattice tier.
      func corners(for level: LatticeLevel) -> [SIMD3<Float>] {
         [
            SIMD3<Float>(cx - level.halfExtent, level.elevation, cz - level.halfExtent),
            SIMD3<Float>(cx + level.halfExtent, level.elevation, cz - level.halfExtent),
            SIMD3<Float>(cx + level.halfExtent, level.elevation, cz + level.halfExtent),
            SIMD3<Float>(cx - level.halfExtent, level.elevation, cz + level.halfExtent)
         ]
      }

      for idx in 0..<(levels.count - 1) {
         let a = corners(for: levels[idx])
         let b = corners(for: levels[idx + 1])
         let legR = max(
            BuildingConstants.latticeDarthLegMinRadius,
            BuildingConstants.latticeLegBaseRadius - Float(idx) * BuildingConstants.latticeLegTaperStep
         )
         let braceR = max(
            BuildingConstants.latticeDarthBraceMinRadius,
            BuildingConstants.latticeBraceBaseRadius - Float(idx) * BuildingConstants.latticeBraceTaperStep
         )
         let diagR = braceR * BuildingConstants.latticeDiagBraceRatio
         for c in 0..<BuildingConstants.latticeCornerCount {
            let nextC = (c + 1) % BuildingConstants.latticeCornerCount
            mb.addBeam(from: a[c], to: b[c], radius: legR, bldId: id, role: role, towerH: h0, partType: PartType.steelLattice)
            mb.addBeam(from: b[c], to: b[nextC], radius: braceR, bldId: id, role: role, towerH: h0, partType: PartType.steelLattice)
            mb.addBeam(from: a[c], to: b[nextC], radius: diagR, bldId: id, role: role, towerH: h0, partType: PartType.steelLattice)
            mb.addBeam(from: a[nextC], to: b[c], radius: diagR, bldId: id, role: role, towerH: h0, partType: PartType.steelLattice)
         }
      }

      // Non-overlapping upper service platform & cruciform crossarms (split wings prevent center Z-fighting)
      mb.addBox(
         cx: cx, y0: BuildingConstants.latticePlatformY, cz: cz,
         w: BuildingConstants.latticePlatformWidth, h: BuildingConstants.latticePlatformHeight, d: BuildingConstants.latticePlatformWidth,
         bldId: id, role: role, towerH: h0, partType: PartType.steelLattice, roofType: PartType.steelLattice
      )
      mb.addBox(
         cx: cx, y0: BuildingConstants.latticeCrossarmY, cz: cz,
         w: BuildingConstants.latticeCrossarmLongSpan, h: BuildingConstants.latticeCrossarmHeight, d: BuildingConstants.latticeCrossarmThickness,
         bldId: id, role: role, towerH: h0, partType: PartType.steelLattice, roofType: PartType.steelLattice
      )
      mb.addBox(
         cx: cx, y0: BuildingConstants.latticeCrossarmY, cz: cz + BuildingConstants.latticeCrossarmWingOffset,
         w: BuildingConstants.latticeCrossarmThickness, h: BuildingConstants.latticeCrossarmHeight, d: BuildingConstants.latticeCrossarmWingDepth,
         bldId: id, role: role, towerH: h0, partType: PartType.steelLattice, roofType: PartType.steelLattice
      )
      mb.addBox(
         cx: cx, y0: BuildingConstants.latticeCrossarmY, cz: cz - BuildingConstants.latticeCrossarmWingOffset,
         w: BuildingConstants.latticeCrossarmThickness, h: BuildingConstants.latticeCrossarmHeight, d: BuildingConstants.latticeCrossarmWingDepth,
         bldId: id, role: role, towerH: h0, partType: PartType.steelLattice, roofType: PartType.steelLattice
      )
      mb.addBox(
         cx: cx, y0: BuildingConstants.latticeRefHeight, cz: cz,
         w: BuildingConstants.latticeDarthMastWidth, h: BuildingConstants.latticeMastHeight, d: BuildingConstants.latticeDarthMastWidth,
         bldId: id, role: role, towerH: h0, partType: PartType.steelLattice, roofType: PartType.steelLattice
      )
   }

   /// Reference route specification for static optical viaduct channels and parabolic inter-node conduits.
   private struct RouteSpec: Sendable {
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

   /// Reference static route definitions and tubular conduit/viaduct extrusion constants.
   private enum HighwayConstants {
      static let minConduitEndpoints = 2
      static let parabolaLiftCoeff: Float = 4.0
      static let parabolaDerivMidCoeff: Float = 2.0
      static let tangentDeltaU: Float = 0.004
      static let conduitRadialSides = 8
      static let conduitStrandRadii: [Float] = [0.18, 0.15, 0.15]
      static let conduitStrandFractions: [Float] = [0.0, 0.5, 1.0]
      static let conduitRadiusBaseFactor: Float = 0.78
      static let conduitRadiusDockGain: Float = 0.22
      static let busRibbonLift: Float = 0.08
      static let channelHeight: Float = 0.35
      static let channelTopMargin: Float = 0.24
      static let channelUndersideMargin: Float = 0.04
      static let railHeight: Float = 0.22
      static let railWidth: Float = 0.14
      static let railFlangeOut: Float = 0.06
      static let channelIdBase = 500
      static let bevelNormalDropY: Float = -0.35
      static let channelReferenceTowerHeight: Float = 22.0

      static let referenceRoutes: [RouteSpec] = [
         RouteSpec(
            name: "grand-expressway",
            isConduit: false,
            isClosed: false,
            width: 5.4,
            segments: 160,
            laneType: RouteConstants.lanePrimary,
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
         RouteSpec(
            name: "east-viaduct",
            isConduit: false,
            isClosed: false,
            width: 4.8,
            segments: 160,
            laneType: RouteConstants.laneSecondary,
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
         RouteSpec(
            name: "ws-darkhorse-viaduct",
            isConduit: false,
            isClosed: false,
            width: 4.0,
            segments: 96,
            laneType: RouteConstants.laneAmberOrCongested,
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
         RouteSpec(
            name: "rear-interchange-loop",
            isConduit: false,
            isClosed: true,
            width: 4.2,
            segments: 128,
            laneType: RouteConstants.laneSecondary,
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
         RouteSpec(
            name: "dh-lore-viaduct",
            isConduit: false,
            isClosed: false,
            width: 3.8,
            segments: 96,
            laneType: RouteConstants.laneAmberOrCongested,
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
         RouteSpec(
            name: "arc-ws-grogu-a",
            isConduit: true,
            isClosed: false,
            width: 1.1,
            segments: 80,
            laneType: RouteConstants.laneSecondary,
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
            laneType: RouteConstants.lanePrimary,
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
            laneType: RouteConstants.lanePrimary,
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
            laneType: RouteConstants.laneSecondary,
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
            laneType: RouteConstants.laneAmberOrCongested,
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
            laneType: RouteConstants.laneAmberOrCongested,
            isCongested: true,
            parabolicArchHeight: 7.5,
            points: [
               SIMD3<Float>(-8.55, 43.0, 2.0),
               SIMD3<Float>(-63.75, 35.0, -16.4)
            ]
         )
      ]
   }

   /// Samples the reference optical viaduct splines and parabolic inter-node conduits into lookup tables.
   private static func buildSampledRoutes() -> [SampledRoute] {
      return HighwayConstants.referenceRoutes.map { spec in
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

            if spec.isConduit, spec.points.count >= HighwayConstants.minConduitEndpoints {
               // Mathematically pure smooth parabolic arc (zero wobble/inflection)
               let start = spec.points[0]
               let end = spec.points[spec.points.count - 1]
               let linear = simd_mix(start, end, SIMD3<Float>(repeating: u))
               let lift = HighwayConstants.parabolaLiftCoeff * u * (1.0 - u) * spec.parabolicArchHeight
               p = SIMD3<Float>(linear.x, linear.y + lift, linear.z)

               let dLinear = end - start
               let dLift = HighwayConstants.parabolaLiftCoeff * (1.0 - HighwayConstants.parabolaDerivMidCoeff * u) * spec.parabolicArchHeight
               tan = safeNormalize(
                  SIMD3<Float>(dLinear.x, dLinear.y + dLift, dLinear.z),
                  fallback: SIMD3<Float>(0.0, 0.0, 1.0)
               )
            } else {
               let uEval = (spec.isClosed && i == spec.segments) ? 0.0 : u
               p = catmullRom(points: spec.points, u: uEval, closed: spec.isClosed)
               let uA = spec.isClosed ? (uEval - HighwayConstants.tangentDeltaU) : max(0.0, uEval - HighwayConstants.tangentDeltaU)
               let uB = spec.isClosed ? (uEval + HighwayConstants.tangentDeltaU) : min(1.0, uEval + HighwayConstants.tangentDeltaU)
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

   /// Extrudes structural optical trays, edge rails, and 3-strand tubular conduit meshes for sampled routes.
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
         let halfW = route.width * ProjectionConstants.half
         let isConduitFloat: Float = route.isConduit ? 1.0 : 0.0
         let congestedFloat: Float = route.isCongested ? 1.0 : 0.0

         if route.isConduit {
            // Taut 3-strand parallel hairline tubular optical laser bundle
            let radialSides = HighwayConstants.conduitRadialSides
            let ringStride = radialSides + 1

            for (strandIdx, strandOffset) in Self.conduitStrandOffsets.enumerated() {
               let baseRadius = HighwayConstants.conduitStrandRadii[strandIdx]
               let strandFrac = HighwayConstants.conduitStrandFractions[strandIdx]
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
                  let dockIn = min(1.0, max(0.0, u / PacketConstants.conduitDockZoneSpan))
                  let dockOut = min(1.0, max(0.0, (1.0 - u) / PacketConstants.conduitDockZoneSpan))
                  let smoothIn = dockIn * dockIn * (RouteConstants.smoothstepCoeffA - RouteConstants.smoothstepCoeffB * dockIn)
                  let smoothOut = dockOut * dockOut * (RouteConstants.smoothstepCoeffA - RouteConstants.smoothstepCoeffB * dockOut)
                  let smoothDock = min(smoothIn, smoothOut)
                  let pinch = PacketConstants.conduitPinchBase + PacketConstants.conduitPinchGain * smoothDock
                  let p = centerP + right * (strandOffset.right * pinch) + up * (strandOffset.up * pinch)
                  let radius = baseRadius * (HighwayConstants.conduitRadiusBaseFactor + HighwayConstants.conduitRadiusDockGain * smoothDock)

                  for s in 0...radialSides {
                     let theta = (Float(s) / Float(radialSides)) * AtmosphereConstants.fullCircleRadians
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
               let lift = HighwayConstants.busRibbonLift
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
               let a = baseVertex + UInt32(i * RouteConstants.ribbonQuadStride)
               ribbonIndices.append(contentsOf: [a, a + 1, a + 3, a, a + 3, a + 2])
            }
         }

         if !route.isConduit {
            // Sleek suspended brushed-titanium & dark smoked-glass optical bus channel
            let channelH = HighwayConstants.channelHeight
            let channelHW = halfW + HighwayConstants.channelTopMargin
            let undersideHW = halfW + HighwayConstants.channelUndersideMargin
            let railH = HighwayConstants.railHeight
            let railW = HighwayConstants.railWidth
            let flangeOut = HighwayConstants.railFlangeOut
            let channelId = Float(HighwayConstants.channelIdBase + routeIdx)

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

               // Razor-slim beveled optical tray
               let l0t = p0 - r0 * channelHW
               let r0t = p0 + r0 * channelHW
               let l1t = p1 - r1 * channelHW
               let r1t = p1 + r1 * channelHW
               let down = SIMD3<Float>(0.0, -channelH, 0.0)
               let l0b = p0 - r0 * undersideHW + down
               let r0b = p0 + r0 * undersideHW + down
               let l1b = p1 - r1 * undersideHW + down
               let r1b = p1 + r1 * undersideHW + down

               let leftBevelN = safeNormalize(-r0 + SIMD3<Float>(0.0, HighwayConstants.bevelNormalDropY, 0.0), fallback: -r0)
               let rightBevelN = safeNormalize(r0 + SIMD3<Float>(0.0, HighwayConstants.bevelNormalDropY, 0.0), fallback: r0)
               let channelTowerH = HighwayConstants.channelReferenceTowerHeight

               structBuilder.addQuad(l0t, r0t, r1t, l1t, normal: SIMD3<Float>(0.0, 1.0, 0.0), u0: 0.0, v0: v0, u1: 1.0, v1: v1, bldId: channelId, role: 0.0, towerH: channelTowerH, partType: PartType.roofOrTrim)
               structBuilder.addQuad(r0b, l0b, l1b, r1b, normal: SIMD3<Float>(0.0, -1.0, 0.0), u0: 0.0, v0: v0, u1: 1.0, v1: v1, bldId: channelId, role: 0.0, towerH: channelTowerH, partType: PartType.roofOrTrim)
               structBuilder.addQuad(l0b, l0t, l1t, l1b, normal: leftBevelN, u0: 0.0, v0: v0, u1: 1.0, v1: v1, bldId: channelId, role: 0.0, towerH: channelTowerH, partType: PartType.roofOrTrim)
               structBuilder.addQuad(r0t, r0b, r1b, r1t, normal: rightBevelN, u0: 0.0, v0: v0, u1: 1.0, v1: v1, bldId: channelId, role: 0.0, towerH: channelTowerH, partType: PartType.roofOrTrim)

               // Slim dark brushed-titanium edge rails framing the smoked-glass optical channel
               let upRail = SIMD3<Float>(0.0, railH, 0.0)
               for side in CitadelSpecs.unitSigns {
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
                     structBuilder.addQuad(s0InnerTop, s0OuterTop, s1OuterTop, s1InnerTop, normal: SIMD3<Float>(0.0, 1.0, 0.0), u0: 0.0, v0: v0, u1: 1.0, v1: v1, bldId: channelId, role: 0.0, towerH: channelTowerH, partType: PartType.roofOrTrim)
                     structBuilder.addQuad(s0OuterTop, s0OuterBot, s1OuterBot, s1OuterTop, normal: outN, u0: 0.0, v0: v0, u1: 1.0, v1: v1, bldId: channelId, role: 0.0, towerH: channelTowerH, partType: PartType.roofOrTrim)
                     structBuilder.addQuad(s0InnerBot, s0InnerTop, s1InnerTop, s1InnerBot, normal: inN, u0: 0.0, v0: v0, u1: 1.0, v1: v1, bldId: channelId, role: 0.0, towerH: channelTowerH, partType: PartType.roofOrTrim)
                  } else {
                     structBuilder.addQuad(s0OuterTop, s0InnerTop, s1InnerTop, s1OuterTop, normal: SIMD3<Float>(0.0, 1.0, 0.0), u0: 0.0, v0: v0, u1: 1.0, v1: v1, bldId: channelId, role: 0.0, towerH: channelTowerH, partType: PartType.roofOrTrim)
                     structBuilder.addQuad(s0OuterBot, s0OuterTop, s1OuterTop, s1OuterBot, normal: outN, u0: 0.0, v0: v0, u1: 1.0, v1: v1, bldId: channelId, role: 0.0, towerH: channelTowerH, partType: PartType.roofOrTrim)
                     structBuilder.addQuad(s0InnerTop, s0InnerBot, s1InnerBot, s1InnerTop, normal: inN, u0: 0.0, v0: v0, u1: 1.0, v1: v1, bldId: channelId, role: 0.0, towerH: channelTowerH, partType: PartType.roofOrTrim)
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
   /// Geometric epsilon, cross-section, parapet, and optical docking port constants for primitive extrusion.
   private enum Constants {
      static let half: Float = 0.5
      static let two: Float = 2.0
      static let beamMinLength: Float = 1e-4
      static let beamVerticalThreshold: Float = 0.92
      static let beamSideCount = 4
      static let parapetMaxThicknessRatio: Float = 0.25
      static let parapetMinInnerDepth: Float = 0.2
      static let partRoofOrTrim: Float = 1.0
      static let partGlowAperture: Float = 3.0

      static let portShroudOffset: Float = 0.0
      static let portShroudDepth: Float = 1.25
      static let portShroudSpanWidth: Float = 2.10
      static let portShroudHeight: Float = 1.65
      static let portBezelOffset: Float = 1.25
      static let portBezelDepth: Float = 0.45
      static let portBezelSpanWidth: Float = 1.62
      static let portBezelHeight: Float = 1.22
      static let portApertureOffset: Float = 1.70
      static let portApertureDepth: Float = 0.28
      static let portApertureSpanWidth: Float = 1.08
      static let portApertureHeight: Float = 0.78
   }

   var vertices: [CityVertex] = []
   var indices: [UInt32] = []

   /// Appends a single counter-clockwise quad (two triangles) with explicit normal, UVs, and architectural metadata.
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

   /// Appends a 5-sided architectural box (four vertical facades plus roof face) resting at base elevation `y0`.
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
      let hw = w * Constants.half
      let hd = d * Constants.half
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

   /// Appends a 5-sided box with vertical UV normalized from `vMin` at the base to `vMax` at the top for hardware fill gauges.
   mutating func addNormalizedBox(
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
      roofType: Float,
      vMin: Float,
      vMax: Float
   ) {
      let hw = w * Constants.half
      let hd = d * Constants.half
      let y1 = y0 + h
      addQuad(
         SIMD3<Float>(cx - hw, y0, cz + hd), SIMD3<Float>(cx + hw, y0, cz + hd),
         SIMD3<Float>(cx + hw, y1, cz + hd), SIMD3<Float>(cx - hw, y1, cz + hd),
         normal: SIMD3<Float>(0.0, 0.0, 1.0), u0: 0.0, v0: vMin, u1: 1.0, v1: vMax, bldId: bldId, role: role, towerH: towerH, partType: partType
      )
      addQuad(
         SIMD3<Float>(cx + hw, y0, cz - hd), SIMD3<Float>(cx - hw, y0, cz - hd),
         SIMD3<Float>(cx - hw, y1, cz - hd), SIMD3<Float>(cx + hw, y1, cz - hd),
         normal: SIMD3<Float>(0.0, 0.0, -1.0), u0: 0.0, v0: vMin, u1: 1.0, v1: vMax, bldId: bldId, role: role, towerH: towerH, partType: partType
      )
      addQuad(
         SIMD3<Float>(cx + hw, y0, cz + hd), SIMD3<Float>(cx + hw, y0, cz - hd),
         SIMD3<Float>(cx + hw, y1, cz - hd), SIMD3<Float>(cx + hw, y1, cz + hd),
         normal: SIMD3<Float>(1.0, 0.0, 0.0), u0: 0.0, v0: vMin, u1: 1.0, v1: vMax, bldId: bldId, role: role, towerH: towerH, partType: partType
      )
      addQuad(
         SIMD3<Float>(cx - hw, y0, cz - hd), SIMD3<Float>(cx - hw, y0, cz + hd),
         SIMD3<Float>(cx - hw, y1, cz + hd), SIMD3<Float>(cx - hw, y1, cz - hd),
         normal: SIMD3<Float>(-1.0, 0.0, 0.0), u0: 0.0, v0: vMin, u1: 1.0, v1: vMax, bldId: bldId, role: role, towerH: towerH, partType: partType
      )
      addQuad(
         SIMD3<Float>(cx - hw, y1, cz + hd), SIMD3<Float>(cx + hw, y1, cz + hd),
         SIMD3<Float>(cx + hw, y1, cz - hd), SIMD3<Float>(cx - hw, y1, cz - hd),
         normal: SIMD3<Float>(0.0, 1.0, 0.0), u0: 0.0, v0: vMax, u1: 1.0, v1: vMax, bldId: bldId, role: role, towerH: towerH, partType: roofType
      )
   }

   /// Appends an N-sided cylindrical archive silo with azimuth-wrapped `uv.x` and normalized bottom-to-top `uv.y` in `[0, 1]`.
   mutating func addOctagonalSilo(
      cx: Float,
      y0: Float,
      cz: Float,
      radius: Float,
      height: Float,
      sides: Int,
      bldId: Float,
      role: Float,
      towerH: Float,
      partType: Float,
      roofType: Float
   ) {
      let y1 = y0 + height
      let topCenter = SIMD3<Float>(cx, y1, cz)
      let fullCircle = Float.pi * Constants.two
      for idx in 0..<sides {
         let u0 = Float(idx) / Float(sides)
         let u1 = Float(idx + 1) / Float(sides)
         let a0 = u0 * fullCircle
         let a1 = u1 * fullCircle
         let midA = (a0 + a1) * Constants.half

         let p0 = SIMD3<Float>(cx + cos(a0) * radius, y0, cz + sin(a0) * radius)
         let p1 = SIMD3<Float>(cx + cos(a1) * radius, y0, cz + sin(a1) * radius)
         let p2 = SIMD3<Float>(p1.x, y1, p1.z)
         let p3 = SIMD3<Float>(p0.x, y1, p0.z)
         let normal = SIMD3<Float>(cos(midA), 0.0, sin(midA))
         addQuad(p1, p0, p3, p2, normal: normal, u0: u1, v0: 0.0, u1: u0, v1: 1.0, bldId: bldId, role: role, towerH: towerH, partType: partType)

         let capBase = UInt32(vertices.count)
         vertices.append(CityVertex(position: topCenter, buildingId: bldId, normal: SIMD3<Float>(0.0, 1.0, 0.0), role: role, uv: SIMD2<Float>(Constants.half, 1.0), towerHeight: towerH, partType: roofType))
         vertices.append(CityVertex(position: p2, buildingId: bldId, normal: SIMD3<Float>(0.0, 1.0, 0.0), role: role, uv: SIMD2<Float>(u1, 1.0), towerHeight: towerH, partType: roofType))
         vertices.append(CityVertex(position: p3, buildingId: bldId, normal: SIMD3<Float>(0.0, 1.0, 0.0), role: role, uv: SIMD2<Float>(u0, 1.0), towerHeight: towerH, partType: roofType))
         indices.append(contentsOf: [capBase, capBase + 1, capBase + 2])
      }
   }

   /// Appends a 5-sided frustum tapering linearly from `(w0, d0)` at `y0` to `(w1, d1)` at `y0 + h`.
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
      let hw0 = w0 * Constants.half
      let hd0 = d0 * Constants.half
      let hw1 = w1 * Constants.half
      let hd1 = d1 * Constants.half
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

   /// Extrudes a square-section structural truss beam from point `a` to point `b` with half-thickness `r`.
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
      guard len > Constants.beamMinLength else {
         return
      }
      let t = dir / len
      let up = abs(t.y) > Constants.beamVerticalThreshold ? SIMD3<Float>(1.0, 0.0, 0.0) : SIMD3<Float>(0.0, 1.0, 0.0)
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

      for i in 0..<Constants.beamSideCount {
         let nextI = (i + 1) % Constants.beamSideCount
         addQuad(ca[i], ca[nextI], cb[nextI], cb[i], normal: normals[i], u0: 0.0, v0: 0.0, u1: r * Constants.two, v1: len, bldId: bldId, role: role, towerH: towerH, partType: partType)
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
      let halfW = w * Constants.half
      let halfD = d * Constants.half
      let t = min(thickness, min(w, d) * Constants.parapetMaxThicknessRatio)
      let innerD = max(Constants.parapetMinInnerDepth, d - t * Constants.two)
      let halfT = t * Constants.half
      addBox(cx: cx, y0: y0, cz: cz + halfD - halfT, w: w, h: wallH, d: t, bldId: bldId, role: role, towerH: towerH, partType: Constants.partRoofOrTrim, roofType: Constants.partRoofOrTrim)
      addBox(cx: cx, y0: y0, cz: cz - halfD + halfT, w: w, h: wallH, d: t, bldId: bldId, role: role, towerH: towerH, partType: Constants.partRoofOrTrim, roofType: Constants.partRoofOrTrim)
      addBox(cx: cx + halfW - halfT, y0: y0, cz: cz, w: t, h: wallH, d: innerD, bldId: bldId, role: role, towerH: towerH, partType: Constants.partRoofOrTrim, roofType: Constants.partRoofOrTrim)
      addBox(cx: cx - halfW + halfT, y0: y0, cz: cz, w: t, h: wallH, d: innerD, bldId: bldId, role: role, towerH: towerH, partType: Constants.partRoofOrTrim, roofType: Constants.partRoofOrTrim)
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

      /// Appends one cantilevered box segment of the optical docking port along `outwardNormal`.
      func addPortSegment(offsetStart: Float, depth: Float, spanWidth: Float, height: Float, partType: Float) {
         let center = anchor + outwardNormal * (offsetStart + depth * Constants.half)
         let w = alongX ? depth : spanWidth
         let d = alongX ? spanWidth : depth
         addBox(
            cx: center.x,
            y0: center.y - height * Constants.half,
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

      // 1. Main cantilevered brushed-titanium housing shroud
      addPortSegment(
         offsetStart: Constants.portShroudOffset,
         depth: Constants.portShroudDepth,
         spanWidth: Constants.portShroudSpanWidth,
         height: Constants.portShroudHeight,
         partType: Constants.partRoofOrTrim
      )
      // 2. Stepped outer titanium docking collar bezel
      addPortSegment(
         offsetStart: Constants.portBezelOffset,
         depth: Constants.portBezelDepth,
         spanWidth: Constants.portBezelSpanWidth,
         height: Constants.portBezelHeight,
         partType: Constants.partRoofOrTrim
      )
      // 3. Glowing optical aperture receiver seated cleanly inside bezel
      addPortSegment(
         offsetStart: Constants.portApertureOffset,
         depth: Constants.portApertureDepth,
         spanWidth: Constants.portApertureSpanWidth,
         height: Constants.portApertureHeight,
         partType: Constants.partGlowAperture
      )
   }
}

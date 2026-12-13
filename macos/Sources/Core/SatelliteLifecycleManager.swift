import Foundation
import simd

/// Represents the current organic lifecycle phase of a satellite workload or service water parcel.
public enum SatellitePhase: Int, Sendable, Equatable {
   /// Parcel is vacant open ocean.
   case empty = 0
   /// New pavilion is surging upward out of the ocean and sea-mist fog (~5s).
   case emerging = 1
   /// Pavilion is fully surfaced, powered on, and actively serving a live thread or service.
   case active = 2
   /// Workload finished; misty conduit evaporates, rooms switch off in clusters, and callout dims.
   case powerDown = 3
   /// Darkened monolith weathers with salt-matte glass, oxidized steel, rare flickering rooms, and subtle upper-bay erosion.
   case weathering = 4
   /// Dead building develops a subtle settling tilt and slowly sinks back into the ocean waves and mist.
   case submerging = 5
   /// Parcel was reclaimed when full; decayed building accelerates into a ~3s sink before the replacement surges up.
   case evicting = 6
}

/// Describes a live active workload thread or Local LLM service requesting a satellite water parcel.
public struct SatelliteEntityRequest: Sendable, Equatable {
   /// Stable entity key (`thread:<id>` or `service:llm`).
   public let entityKey: String
   /// Project or service display name.
   public let projectName: String
   /// Live status text (`ACTIVE`, `QUEUED`, or `DIGEST ENGINE`).
   public let statusText: String
   /// Active subagent count driving smooth vertical height scaling.
   public let activeSubagents: Int
   /// True when this request represents the Local LLM service pavilion.
   public let isService: Bool

   /// Creates a `SatelliteEntityRequest`.
   public init(entityKey: String, projectName: String, statusText: String, activeSubagents: Int, isService: Bool) {
      self.entityKey = entityKey
      self.projectName = projectName
      self.statusText = statusText
      self.activeSubagents = activeSubagents
      self.isService = isService
   }
}

/// Captures the instantaneous animated GPU and HUD lifecycle parameters for a single satellite water parcel.
public struct SatelliteParcelState: Sendable, Equatable {
   /// Fixed parcel index (`0..6`).
   public let parcelIndex: Int
   /// Stable entity key occupying this parcel.
   public var entityKey: String = ""
   /// Display project or service name.
   public var projectName: String = ""
   /// True when hosting the Local LLM service.
   public var isService: Bool = false
   /// Active status label.
   public var statusText: String = "ACTIVE"
   /// Latest observed active subagent count.
   public var activeSubagents: Int = 0
   /// Canonical base mesh height (invariant across subagent height gliding).
   public var baseHeight: Float = 24.0
   /// Current organic lifecycle phase.
   public var phase: SatellitePhase = .empty
   /// True when this parcel currently hosts an emerging, active, decaying, or evicting pavilion.
   public var isOccupied: Bool { phase != .empty }
   /// Normalized emergence progress in `[0, 1]`.
   public var elevation: Float = 0.0
   /// Normalized interior illumination power level in `[0, 1]`.
   public var powerLevel: Float = 0.0
   /// Normalized weathering, oxidation, and upper-bay erosion intensity in `[0, 1]`.
   public var decayFactor: Float = 0.0
   /// Smoothly interpolated vertical height scale driven by active subagents.
   public var heightScale: Float = 1.0
   /// Target vertical height scale.
   public var targetHeightScale: Float = 1.0
   /// Temporary ocean surge-wake foam boost in `[0, 1]`.
   public var surgeWake: Float = 0.0
   /// Settling tilt angle around world X axis in radians.
   public var tiltX: Float = 0.0
   /// Settling tilt angle around world Z axis in radians.
   public var tiltZ: Float = 0.0
   /// World-space vertical sink/emergence offset.
   public var sinkOffsetY: Float = 0.0
   /// Misty inter-building conduit opacity in `[0, 1]`.
   public var linkOpacity: Float = 0.0
   /// Floating 3D callout opacity in `[0, 1]`.
   public var calloutOpacity: Float = 0.0
   /// Elapsed seconds since ocean surge emergence began.
   public var emergeElapsedSeconds: Float = 0.0
   /// Elapsed seconds since this workload completed and began decaying.
   public var decayAgeSeconds: Float = 0.0
   /// Source completion timestamp when hydrated from `recentCompleted`.
   public var completedAtStamp: String?
   /// Pending replacement request queued during accelerated ~3s eviction sink.
   public var pendingReplacement: SatelliteEntityRequest?

   /// Creates a vacant `SatelliteParcelState`.
   public init(parcelIndex: Int, baseHeight: Float) {
      self.parcelIndex = parcelIndex
      self.baseHeight = baseHeight
   }
}

/// Manages organic, zero-pop birth, smooth subagent scale gliding, re-awakening, 3-stage decay, and smooth eviction
/// across the 7 fixed satellite water parcels surrounding the Metropolis citadels (1:1 parity with Windows `SatelliteLifecycleManager`).
public final class SatelliteLifecycleManager: @unchecked Sendable {
   /// Lifecycle timing, kinematics, and visual constants shared with Windows `SatelliteLifecycleManager`.
   public enum Constants {
      /// Total fixed satellite water parcels in the outer ring.
      public static let parcelCount = 7
      /// Duration in seconds for monumental ocean emergence.
      public static let emergeDurationSeconds: Float = 16.0
      /// Duration in seconds for smooth eviction sink.
      public static let evictSinkDurationSeconds: Float = 12.0
      /// Live power-down duration (2 minutes).
      public static let livePowerDownSeconds: Float = 120.0
      /// Live weathering end mark (20 minutes).
      public static let liveWeatherEndSeconds: Float = 1_200.0
      /// Live total decay duration before full submersion (30 minutes).
      public static let liveTotalDecaySeconds: Float = 1_800.0
      /// Live misty link evaporation window (15 seconds).
      public static let liveLinkFadeSeconds: Float = 15.0
      /// Demo Mode power-down duration (proportional slow cadence).
      public static let demoPowerDownSeconds: Float = 12.0
      /// Demo Mode weathering end mark.
      public static let demoWeatherEndSeconds: Float = 75.0
      /// Demo Mode total decay duration before full submersion.
      public static let demoTotalDecaySeconds: Float = 120.0
      /// Demo Mode misty link evaporation window.
      public static let demoLinkFadeSeconds: Float = 6.0

      static let baseWorkloadHeight: Float = 24.0
      static let parcelHeightParityStep: Float = 2.5
      static let baseLlmHeight: Float = 26.0
      static let subagentScaleStep: Float = 0.14
      static let maxSubagentScaleCount = 4
      static let heightScaleSmoothRate: Float = 0.65
      static let reawakenSmoothRate: Float = 0.45
      static let submergedMarginY: Float = 4.5
      static let minTiltRadians: Float = 0.028
      static let tiltSpanRadians: Float = 0.022
      static let tiltAzimuthStep: Float = 1.93
      static let tiltAzimuthOffset: Float = 0.62
      static let powerDownResidualLight: Float = 0.08
      static let linkCondenseStartElevation: Float = 0.38
      static let linkCondenseEndElevation: Float = 0.92
      static let calloutFadeStartElevation: Float = 0.72
      static let calloutFadeEndElevation: Float = 0.98
      static let surgeWakeVelocityGain: Float = 11.0
      static let surgeWakeDecayRate: Float = 0.9
      static let activeLoadFactor: Float = 0.56
      static let llmLoadFactor: Float = 0.48
      static let workloadSpireDelta: Float = 7.0
      static let workloadSlotRadius: Float = 5.4
      static let llmSlotRadius: Float = 5.6
      static let retiredHistoryCap = 64
      static let maxFrameDtSeconds: Float = 0.5
      static let threadKeyPrefix = "thread:"
      static let llmServiceKey = "service:llm"
   }

   /// Live or accelerated demo timing thresholds.
   private struct DecayTimings {
      let powerDownSeconds: Float
      let weatherEndSeconds: Float
      let totalDecaySeconds: Float
      let linkFadeSeconds: Float
   }

   /// Current state of all 7 fixed satellite parcels.
   public private(set) var parcels: [SatelliteParcelState]

   private var retiredCompletions: [String: String] = [:]
   private let isoFormatterWithFraction: ISO8601DateFormatter
   private let isoFormatterStandard: ISO8601DateFormatter

   /// Creates a lifecycle manager initialized with 7 vacant water parcels.
   public init() {
      var list: [SatelliteParcelState] = []
      list.reserveCapacity(Constants.parcelCount)
      for idx in 0..<Constants.parcelCount {
         let baseH = Constants.baseWorkloadHeight + Float(idx % 2) * Constants.parcelHeightParityStep
         list.append(SatelliteParcelState(parcelIndex: idx, baseHeight: baseH))
      }
      self.parcels = list

      let f1 = ISO8601DateFormatter()
      f1.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
      self.isoFormatterWithFraction = f1

      let f2 = ISO8601DateFormatter()
      f2.formatOptions = [.withInternetDateTime]
      self.isoFormatterStandard = f2
   }

   /// Advances all satellite parcel lifecycles by `deltaSeconds` and reconciles against `snapshot`.
   public func update(snapshot: VigiliaSnapshot?, deltaSeconds: Float, now: Date = Date()) {
      let dt = min(Constants.maxFrameDtSeconds, max(0.0, deltaSeconds))
      let isDemo = snapshot?.demo ?? false
      let timings = isDemo
         ? DecayTimings(
            powerDownSeconds: Constants.demoPowerDownSeconds,
            weatherEndSeconds: Constants.demoWeatherEndSeconds,
            totalDecaySeconds: Constants.demoTotalDecaySeconds,
            linkFadeSeconds: Constants.demoLinkFadeSeconds
         )
         : DecayTimings(
            powerDownSeconds: Constants.livePowerDownSeconds,
            weatherEndSeconds: Constants.liveWeatherEndSeconds,
            totalDecaySeconds: Constants.liveTotalDecaySeconds,
            linkFadeSeconds: Constants.liveLinkFadeSeconds
         )

      let (activeMap, activeOrder) = collectActiveRequests(from: snapshot)
      reconcileActiveAndDecaying(activeMap: activeMap, timings: timings)
      assignNewActiveRequests(activeOrder: activeOrder)
      hydrateRecentCompleted(from: snapshot, activeMap: activeMap, now: now, timings: timings)
      advanceParcelKinematics(dt: dt, timings: timings)
   }

   /// Appends Metropolis bindings for every currently surfaced, emerging, decaying, or evicting satellite parcel.
   public func appendParcelBindings(to destination: inout [HeroCitadelBinding], redacted: Bool) {
      let anchors = MetropolisSceneMath.satelliteAnchorPositions
      for idx in 0..<min(parcels.count, anchors.count) {
         let parcel = parcels[idx]
         if parcel.phase == .empty {
            continue
         }
         destination.append(buildParcelBinding(parcel: parcel, anchor: anchors[idx], redacted: redacted))
      }
   }

   /// Collects deduplicated active thread and Local LLM requests from `snapshot`.
   private func collectActiveRequests(from snapshot: VigiliaSnapshot?) -> ([String: SatelliteEntityRequest], [SatelliteEntityRequest]) {
      var map: [String: SatelliteEntityRequest] = [:]
      var order: [SatelliteEntityRequest] = []
      guard let snapshot else {
         return (map, order)
      }

      for (idx, thread) in snapshot.mission.activeThreads.enumerated() {
         guard order.count < Constants.parcelCount else {
            break
         }
         let rawId = thread.threadId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "anon-\(idx)" : thread.threadId
         let key = Constants.threadKeyPrefix + rawId
         if map[key] != nil {
            continue
         }
         let project = thread.project.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "TASK" : thread.project.uppercased()
         let status = thread.status.caseInsensitiveCompare("running") == .orderedSame ? "ACTIVE" : "QUEUED"
         let req = SatelliteEntityRequest(
            entityKey: key,
            projectName: project,
            statusText: status,
            activeSubagents: max(0, thread.activeSubagents),
            isService: false
         )
         map[key] = req
         order.append(req)
      }

      if snapshot.mission.headlineSource == .llm, order.count < Constants.parcelCount {
         let llmReq = SatelliteEntityRequest(
            entityKey: Constants.llmServiceKey,
            projectName: "LOCAL LLM",
            statusText: "DIGEST ENGINE",
            activeSubagents: 0,
            isService: true
         )
         map[Constants.llmServiceKey] = llmReq
         order.append(llmReq)
      }

      return (map, order)
   }

   /// Updates active parcels, re-awakens resumed threads in place, and transitions completed parcels into decay.
   private func reconcileActiveAndDecaying(activeMap: [String: SatelliteEntityRequest], timings: DecayTimings) {
      for idx in 0..<parcels.count {
         if parcels[idx].phase == .empty {
            continue
         }
         if parcels[idx].phase == .evicting {
            if let pending = parcels[idx].pendingReplacement, activeMap[pending.entityKey] == nil {
               parcels[idx].pendingReplacement = nil
            }
            continue
         }

         if let activeReq = activeMap[parcels[idx].entityKey] {
            parcels[idx].projectName = activeReq.projectName
            parcels[idx].statusText = activeReq.statusText
            parcels[idx].activeSubagents = activeReq.activeSubagents
            parcels[idx].targetHeightScale = computeTargetHeightScale(subagents: activeReq.activeSubagents, isService: activeReq.isService)
            parcels[idx].decayAgeSeconds = 0.0
            parcels[idx].completedAtStamp = nil
            if parcels[idx].phase == .powerDown || parcels[idx].phase == .weathering || parcels[idx].phase == .submerging {
               parcels[idx].phase = .active
            }
         } else if parcels[idx].phase == .emerging || parcels[idx].phase == .active {
            parcels[idx].phase = .powerDown
            parcels[idx].decayAgeSeconds = parcels[idx].elevation < 0.05 ? timings.totalDecaySeconds : 0.0
         }
      }
   }

   /// Assigns newly arrived active requests to vacant parcels or starts smooth ~3s eviction on the oldest decaying parcel.
   private func assignNewActiveRequests(activeOrder: [SatelliteEntityRequest]) {
      for req in activeOrder {
         if findParcelIndex(entityKey: req.entityKey) != nil {
            continue
         }
         if let emptyIdx = findFirstEmptyParcelIndex() {
            startEmerging(at: emptyIdx, request: req)
            continue
         }
         if let victimIdx = findOldestDecayingParcelIndex() {
            parcels[victimIdx].phase = .evicting
            parcels[victimIdx].pendingReplacement = req
            parcels[victimIdx].linkOpacity = 0.0
            parcels[victimIdx].calloutOpacity = 0.0
         }
      }
   }

   /// Hydrates recently completed tasks from T3 SQLite `completedAt` timestamps so cold starts show mid-decay towers immediately.
   private func hydrateRecentCompleted(
      from snapshot: VigiliaSnapshot?,
      activeMap: [String: SatelliteEntityRequest],
      now: Date,
      timings: DecayTimings
   ) {
      guard let snapshot else {
         return
      }
      for task in snapshot.mission.recentCompleted {
         guard let ageSeconds = parseCompletedAgeSeconds(task.completedAt, now: now),
            ageSeconds >= 0.0,
            ageSeconds < timings.totalDecaySeconds
         else {
            continue
         }
         let rawId = (task.threadId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
            ? (task.threadId ?? task.title)
            : task.title
         let key = Constants.threadKeyPrefix + rawId
         if activeMap[key] != nil || findParcelIndex(entityKey: key) != nil {
            continue
         }
         if retiredCompletions[key] == task.completedAt {
            continue
         }
         guard let emptyIdx = findFirstEmptyParcelIndex() else {
            break
         }
         hydrateParcel(at: emptyIdx, entityKey: key, task: task, ageSeconds: ageSeconds, timings: timings)
      }
   }

   /// Advances parcel elevation, height glide, power level, weathering, tilt, and surge wake.
   private func advanceParcelKinematics(dt: Float, timings: DecayTimings) {
      let scaleAlpha: Float = dt > 0.0 ? 1.0 - exp(-dt * Constants.heightScaleSmoothRate) : 0.0
      for idx in 0..<parcels.count {
         if parcels[idx].phase == .empty {
            continue
         }
         let prevElevation = parcels[idx].elevation
         parcels[idx].heightScale += (parcels[idx].targetHeightScale - parcels[idx].heightScale) * scaleAlpha

         switch parcels[idx].phase {
         case .emerging:
            stepEmerging(at: idx, dt: dt)
         case .active:
            stepActiveOrReawakening(at: idx, dt: dt)
         case .powerDown, .weathering, .submerging:
            stepDecaying(at: idx, dt: dt, timings: timings)
         case .evicting:
            stepEvicting(at: idx, dt: dt)
         case .empty:
            continue
         }

         if parcels[idx].phase == .empty {
            continue
         }
         updateDerivedKinematics(at: idx, prevElevation: prevElevation, dt: dt)
      }
   }

   /// Steps a parcel through its monumental 16s quintic ease-in-out ocean emergence curve.
   private func stepEmerging(at idx: Int, dt: Float) {
      parcels[idx].emergeElapsedSeconds += dt
      let t = min(1.0, max(0.0, parcels[idx].emergeElapsedSeconds / Constants.emergeDurationSeconds))
      parcels[idx].elevation = t * t * t * (t * (6.0 * t - 15.0) + 10.0)
      parcels[idx].powerLevel = smoothStep(0.14, 0.96, t)
      parcels[idx].decayFactor = 0.0
      parcels[idx].tiltX = 0.0
      parcels[idx].tiltZ = 0.0
      parcels[idx].linkOpacity = smoothStep(Constants.linkCondenseStartElevation, Constants.linkCondenseEndElevation, parcels[idx].elevation)
      parcels[idx].calloutOpacity = smoothStep(Constants.calloutFadeStartElevation, Constants.calloutFadeEndElevation, parcels[idx].elevation)
      if t >= 1.0 {
         parcels[idx].phase = .active
         parcels[idx].elevation = 1.0
         parcels[idx].powerLevel = 1.0
         parcels[idx].linkOpacity = 1.0
         parcels[idx].calloutOpacity = 1.0
      }
   }

   /// Smoothly straightens, clears weathering, powers on, and lifts an active or re-awakening parcel.
   private func stepActiveOrReawakening(at idx: Int, dt: Float) {
      let alpha: Float = dt > 0.0 ? 1.0 - exp(-dt * Constants.reawakenSmoothRate) : 1.0
      parcels[idx].elevation += (1.0 - parcels[idx].elevation) * alpha
      parcels[idx].powerLevel += (1.0 - parcels[idx].powerLevel) * alpha
      parcels[idx].decayFactor += (0.0 - parcels[idx].decayFactor) * alpha
      parcels[idx].tiltX += (0.0 - parcels[idx].tiltX) * alpha
      parcels[idx].tiltZ += (0.0 - parcels[idx].tiltZ) * alpha
      parcels[idx].linkOpacity += (1.0 - parcels[idx].linkOpacity) * alpha
      parcels[idx].calloutOpacity += (1.0 - parcels[idx].calloutOpacity) * alpha
   }

   /// Steps a completed parcel through Power-Down, Weathering/Erosion, and Tilted Submersion.
   private func stepDecaying(at idx: Int, dt: Float, timings: DecayTimings) {
      parcels[idx].decayAgeSeconds += dt
      applyDecayCurve(at: idx, timings: timings)
      if parcels[idx].decayAgeSeconds >= timings.totalDecaySeconds || parcels[idx].elevation <= 0.001 {
         recordRetiredCompletion(parcels[idx])
         resetParcelToEmpty(at: idx)
      }
   }

   /// Accelerates an evicted decayed tower into a ~3s sink, then emerges the queued replacement.
   private func stepEvicting(at idx: Int, dt: Float) {
      let step = dt / Constants.evictSinkDurationSeconds
      parcels[idx].elevation = max(0.0, parcels[idx].elevation - step)
      parcels[idx].powerLevel = max(0.0, parcels[idx].powerLevel - step * 2.0)
      parcels[idx].linkOpacity = 0.0
      parcels[idx].calloutOpacity = 0.0
      if parcels[idx].elevation <= 0.001 {
         let nextReq = parcels[idx].pendingReplacement
         recordRetiredCompletion(parcels[idx])
         resetParcelToEmpty(at: idx)
         if let nextReq {
            startEmerging(at: idx, request: nextReq)
         }
      }
   }

   /// Maps `decayAgeSeconds` deterministically onto phase, power, weathering, tilt, and elevation.
   private func applyDecayCurve(at idx: Int, timings: DecayTimings) {
      let age = max(0.0, parcels[idx].decayAgeSeconds)
      parcels[idx].linkOpacity = 1.0 - smoothStep(0.0, timings.linkFadeSeconds, age)

      if age < timings.powerDownSeconds {
         parcels[idx].phase = .powerDown
         let p = age / timings.powerDownSeconds
         parcels[idx].elevation = 1.0
         parcels[idx].powerLevel = 1.0 - (1.0 - Constants.powerDownResidualLight) * smoothStep(0.0, 1.0, p)
         parcels[idx].decayFactor = 0.12 * p
         parcels[idx].tiltX = 0.0
         parcels[idx].tiltZ = 0.0
         parcels[idx].calloutOpacity = (1.0 - smoothStep(0.35, 1.0, p)) * 0.72
         return
      }

      parcels[idx].calloutOpacity = 0.0
      if age < timings.weatherEndSeconds {
         parcels[idx].phase = .weathering
         let w = (age - timings.powerDownSeconds) / max(1.0, timings.weatherEndSeconds - timings.powerDownSeconds)
         parcels[idx].elevation = 1.0
         parcels[idx].powerLevel = Constants.powerDownResidualLight * (1.0 - smoothStep(0.0, 0.45, w))
         parcels[idx].decayFactor = 0.12 + 0.88 * smoothStep(0.0, 1.0, w)
         applyDeterministicTilt(at: idx, progress: smoothStep(0.75, 1.0, w) * 0.25)
         return
      }

      parcels[idx].phase = .submerging
      let s = min(1.0, max(0.0, (age - timings.weatherEndSeconds) / max(1.0, timings.totalDecaySeconds - timings.weatherEndSeconds)))
      parcels[idx].powerLevel = 0.0
      parcels[idx].decayFactor = 1.0
      parcels[idx].elevation = 1.0 - smoothStep(0.0, 1.0, s)
      applyDeterministicTilt(at: idx, progress: 0.25 + 0.75 * smoothStep(0.0, 0.75, s))
   }

   /// Computes world-space `sinkOffsetY` and dynamic ocean `surgeWake` from vertical elevation velocity.
   private func updateDerivedKinematics(at idx: Int, prevElevation: Float, dt: Float) {
      let fullHeight = parcels[idx].baseHeight * parcels[idx].heightScale + Constants.submergedMarginY
      parcels[idx].sinkOffsetY = -(1.0 - parcels[idx].elevation) * fullHeight
      let isMovingPhase = parcels[idx].phase == .emerging || parcels[idx].phase == .submerging || parcels[idx].phase == .evicting
      let motionBoil: Float = isMovingPhase ? (0.28 + sin(parcels[idx].elevation * Float.pi) * 0.58) : 0.0
      if dt > 1e-4 {
         let velocity = abs(parcels[idx].elevation - prevElevation) / dt
         let targetWake = min(1.0, max(0.0, max(velocity * Constants.surgeWakeVelocityGain, motionBoil)))
         if targetWake > parcels[idx].surgeWake {
            parcels[idx].surgeWake = targetWake
         } else {
            parcels[idx].surgeWake = max(motionBoil, parcels[idx].surgeWake - dt * Constants.surgeWakeDecayRate)
         }
      } else if isMovingPhase {
         parcels[idx].surgeWake = motionBoil
      }
   }

   /// Applies deterministic small-angle settling tilt (`1.6–2.8°`) along X and Z for a sinking parcel.
   private func applyDeterministicTilt(at idx: Int, progress: Float) {
      let pIdx = parcels[idx].parcelIndex
      let maxAngle = Constants.minTiltRadians + Float((pIdx * 37) % 10) / 10.0 * Constants.tiltSpanRadians
      let azimuth = Float(pIdx) * Constants.tiltAzimuthStep + Constants.tiltAzimuthOffset
      let angle = maxAngle * min(1.0, max(0.0, progress))
      parcels[idx].tiltX = cos(azimuth) * angle
      parcels[idx].tiltZ = sin(azimuth) * angle
   }

   /// Initializes a vacant parcel for ocean surge emergence.
   private func startEmerging(at idx: Int, request: SatelliteEntityRequest) {
      let baseH = request.isService
         ? Constants.baseLlmHeight
         : Constants.baseWorkloadHeight + Float(idx % 2) * Constants.parcelHeightParityStep
      let targetScale = computeTargetHeightScale(subagents: request.activeSubagents, isService: request.isService)
      parcels[idx].entityKey = request.entityKey
      parcels[idx].projectName = request.projectName
      parcels[idx].statusText = request.statusText
      parcels[idx].activeSubagents = request.activeSubagents
      parcels[idx].isService = request.isService
      parcels[idx].baseHeight = baseH
      parcels[idx].targetHeightScale = targetScale
      parcels[idx].heightScale = targetScale
      parcels[idx].phase = .emerging
      parcels[idx].elevation = 0.0
      parcels[idx].powerLevel = 0.0
      parcels[idx].decayFactor = 0.0
      parcels[idx].surgeWake = 0.85
      parcels[idx].tiltX = 0.0
      parcels[idx].tiltZ = 0.0
      parcels[idx].linkOpacity = 0.0
      parcels[idx].calloutOpacity = 0.0
      parcels[idx].emergeElapsedSeconds = 0.0
      parcels[idx].decayAgeSeconds = 0.0
      parcels[idx].completedAtStamp = nil
      parcels[idx].pendingReplacement = nil
      parcels[idx].sinkOffsetY = -(baseH * targetScale + Constants.submergedMarginY)
   }

   /// Hydrates a vacant parcel directly into its mid-decay visual state matching `ageSeconds`.
   private func hydrateParcel(at idx: Int, entityKey: String, task: CompletedTask, ageSeconds: Float, timings: DecayTimings) {
      let baseH = Constants.baseWorkloadHeight + Float(idx % 2) * Constants.parcelHeightParityStep
      parcels[idx].entityKey = entityKey
      parcels[idx].projectName = task.project.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "TASK" : task.project.uppercased()
      parcels[idx].statusText = "DONE"
      parcels[idx].activeSubagents = 0
      parcels[idx].isService = false
      parcels[idx].baseHeight = baseH
      parcels[idx].targetHeightScale = 1.0
      parcels[idx].heightScale = 1.0
      parcels[idx].decayAgeSeconds = ageSeconds
      parcels[idx].completedAtStamp = task.completedAt
      parcels[idx].pendingReplacement = nil
      applyDecayCurve(at: idx, timings: timings)
      let fullHeight = baseH + Constants.submergedMarginY
      parcels[idx].sinkOffsetY = -(1.0 - parcels[idx].elevation) * fullHeight
      parcels[idx].surgeWake = parcels[idx].phase == .submerging ? sin(parcels[idx].elevation * Float.pi) * 0.65 : 0.0
   }

   /// Converts a parcel state into a `HeroCitadelBinding` carrying live GPU and HUD lifecycle parameters.
   private func buildParcelBinding(parcel: SatelliteParcelState, anchor: SIMD3<Float>, redacted: Bool) -> HeroCitadelBinding {
      let redactedName = parcel.isService ? "SVC-LLM" : String(format: "WORK-%02d", parcel.parcelIndex + 1)
      let label = redacted ? redactedName : parcel.projectName
      let summary = formatParcelMetrics(parcel)
      let tone: HeroCitadelTone = parcel.isService ? .amber : .accent
      let load = parcel.isService ? Constants.llmLoadFactor : Constants.activeLoadFactor * parcel.powerLevel

      return HeroCitadelBinding(
         slotIndex: MetropolisSceneMath.satelliteSlotBaseIndex + parcel.parcelIndex,
         shaderRole: parcel.isService ? 4.0 : 1.0,
         position: anchor,
         height: parcel.baseHeight,
         spireTop: parcel.baseHeight + Constants.workloadSpireDelta,
         radius: parcel.isService ? Constants.llmSlotRadius : Constants.workloadSlotRadius,
         displayName: label,
         metricsSummary: summary,
         tone: tone,
         normalizedLoad: load,
         isOffline: false,
         isStandby: false,
         isBottlenecked: false,
         satelliteParcelIndex: parcel.parcelIndex,
         lifecycleElevation: parcel.elevation,
         powerLevel: parcel.powerLevel,
         decayFactor: parcel.decayFactor,
         heightScale: parcel.heightScale,
         surgeWake: parcel.surgeWake,
         tiltX: parcel.tiltX,
         tiltZ: parcel.tiltZ,
         sinkOffsetY: parcel.sinkOffsetY,
         linkOpacity: parcel.linkOpacity,
         calloutOpacity: parcel.calloutOpacity
      )
   }

   /// Formats the floating 3D callout status string for an active or powering-down parcel.
   private func formatParcelMetrics(_ parcel: SatelliteParcelState) -> String {
      if parcel.phase == .powerDown || parcel.phase == .weathering || parcel.phase == .submerging || parcel.phase == .evicting {
         let mins = max(1, Int(ceil(parcel.decayAgeSeconds / 60.0)))
         return "DONE · \(mins)M"
      }
      if parcel.isService {
         return "DIGEST ENGINE"
      }
      return parcel.activeSubagents > 0 ? "\(parcel.activeSubagents) SUB · \(parcel.statusText)" : parcel.statusText
   }

   /// Computes the target vertical height scale multiplier for a parcel's subagent count.
   private func computeTargetHeightScale(subagents: Int, isService: Bool) -> Float {
      if isService {
         return 1.0
      }
      let clamped = min(Constants.maxSubagentScaleCount, max(0, subagents))
      return 1.0 + Float(clamped) * Constants.subagentScaleStep
   }

   /// Finds the index of any parcel currently owning or queued to own `entityKey`.
   private func findParcelIndex(entityKey: String) -> Int? {
      for idx in 0..<parcels.count {
         if parcels[idx].phase != .empty && parcels[idx].entityKey == entityKey {
            return idx
         }
         if parcels[idx].pendingReplacement?.entityKey == entityKey {
            return idx
         }
      }
      return nil
   }

   /// Finds the first vacant parcel index.
   private func findFirstEmptyParcelIndex() -> Int? {
      parcels.firstIndex { $0.phase == .empty }
   }

   /// Finds the oldest decaying parcel eligible for smooth eviction when all 7 parcels are occupied.
   private func findOldestDecayingParcelIndex() -> Int? {
      var oldestIdx: Int?
      for idx in 0..<parcels.count {
         let phase = parcels[idx].phase
         if phase == .powerDown || phase == .weathering || phase == .submerging {
            if let current = oldestIdx {
               if parcels[idx].decayAgeSeconds > parcels[current].decayAgeSeconds {
                  oldestIdx = idx
               }
            } else {
               oldestIdx = idx
            }
         }
      }
      return oldestIdx
   }

   /// Records a retired completion stamp so submerged ruins are not immediately re-hydrated.
   private func recordRetiredCompletion(_ parcel: SatelliteParcelState) {
      guard !parcel.entityKey.isEmpty, let stamp = parcel.completedAtStamp, !stamp.isEmpty else {
         return
      }
      if retiredCompletions.count >= Constants.retiredHistoryCap {
         retiredCompletions.removeAll(keepingCapacity: true)
      }
      retiredCompletions[parcel.entityKey] = stamp
   }

   /// Resets a parcel back to the vacant open-ocean state.
   private func resetParcelToEmpty(at idx: Int) {
      let baseH = Constants.baseWorkloadHeight + Float(idx % 2) * Constants.parcelHeightParityStep
      parcels[idx] = SatelliteParcelState(parcelIndex: idx, baseHeight: baseH)
   }

   /// Parses an ISO-8601 timestamp and returns elapsed seconds relative to `now`.
   private func parseCompletedAgeSeconds(_ raw: String, now: Date) -> Float? {
      let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !trimmed.isEmpty else {
         return nil
      }
      if let date = isoFormatterWithFraction.date(from: trimmed) ?? isoFormatterStandard.date(from: trimmed) {
         return Float(now.timeIntervalSince(date))
      }
      return nil
   }

   /// Evaluates cubic Hermite smoothstep between `edge0` and `edge1`.
   private func smoothStep(_ edge0: Float, _ edge1: Float, _ x: Float) -> Float {
      let span = edge1 - edge0
      if abs(span) < 1e-5 {
         return x >= edge1 ? 1.0 : 0.0
      }
      let t = min(1.0, max(0.0, (x - edge0) / span))
      return t * t * (3.0 - 2.0 * t)
   }
}

/// Performs analytic 3D ray-box visibility checks so floating building labels never bleed through closer skyscrapers.
public enum CalloutOcclusionSolver {
   private enum Constants {
      static let minRayLengthSq: Float = 1e-4
      static let minHitT: Float = 0.01
      static let maxHitT: Float = 0.985
      static let spireProbeInsetY: Float = 2.0
      static let midCrownRatio: Float = 0.88
      static let occluderRadiusPadding: Float = 0.92
      static let satelliteHalfExtent: Float = 4.3
      static let minVisibleElevation: Float = 0.15
   }

   /// Returns `true` when `bindings[targetIndex]` is occluded from `cameraEye` by another closer skyscraper.
   public static func isBuildingOccluded(cameraEye: SIMD3<Float>, bindings: [HeroCitadelBinding], targetIndex: Int) -> Bool {
      guard targetIndex >= 0, targetIndex < bindings.count else {
         return true
      }
      let target = bindings[targetIndex]
      if target.isSatellite && target.lifecycleElevation < Constants.minVisibleElevation {
         return true
      }
      let spireProbe = SIMD3<Float>(target.position.x, max(2.5, target.effectiveSpireTop - Constants.spireProbeInsetY), target.position.z)
      let crownProbe = SIMD3<Float>(target.position.x, max(2.5, target.effectiveRoofHeight * Constants.midCrownRatio), target.position.z)
      if !isRayBlocked(origin: cameraEye, destination: spireProbe, bindings: bindings, excludeIndex: targetIndex) {
         return false
      }
      return isRayBlocked(origin: cameraEye, destination: crownProbe, bindings: bindings, excludeIndex: targetIndex)
   }

   /// Tests whether the segment `origin -> destination` hits any non-excluded building bounding volume.
   private static func isRayBlocked(
      origin: SIMD3<Float>,
      destination: SIMD3<Float>,
      bindings: [HeroCitadelBinding],
      excludeIndex: Int
   ) -> Bool {
      let dir = destination - origin
      if simd_length_squared(dir) < Constants.minRayLengthSq {
         return false
      }
      for idx in 0..<bindings.count where idx != excludeIndex {
         let b = bindings[idx]
         if b.isOffline || (b.isSatellite && b.lifecycleElevation < Constants.minVisibleElevation) {
            continue
         }
         let roofY = b.effectiveRoofHeight
         if roofY <= 1.0 {
            continue
         }
         let halfExt: Float = b.isSatellite ? Constants.satelliteHalfExtent : max(4.5, b.radius * Constants.occluderRadiusPadding)
         let minBox = SIMD3<Float>(b.position.x - halfExt, 0.0, b.position.z - halfExt)
         let maxBox = SIMD3<Float>(b.position.x + halfExt, roofY, b.position.z + halfExt)
         if intersectsSegmentAabb(origin: origin, dir: dir, minBox: minBox, maxBox: maxBox) {
            return true
         }
      }
      return false
   }

   /// Performs a slab intersection test between `origin + t * dir` (`t in [0.01, 0.985]`) and an AABB.
   private static func intersectsSegmentAabb(origin: SIMD3<Float>, dir: SIMD3<Float>, minBox: SIMD3<Float>, maxBox: SIMD3<Float>) -> Bool {
      var tMin = Constants.minHitT
      var tMax = Constants.maxHitT
      if !clipAxis(origin: origin.x, dir: dir.x, minBound: minBox.x, maxBound: maxBox.x, tMin: &tMin, tMax: &tMax) {
         return false
      }
      if !clipAxis(origin: origin.y, dir: dir.y, minBound: minBox.y, maxBound: maxBox.y, tMin: &tMin, tMax: &tMax) {
         return false
      }
      return clipAxis(origin: origin.z, dir: dir.z, minBound: minBox.z, maxBound: maxBox.z, tMin: &tMin, tMax: &tMax)
   }

   /// Clips the parametric ray interval `[tMin, tMax]` against a single axis slab.
   private static func clipAxis(origin: Float, dir: Float, minBound: Float, maxBound: Float, tMin: inout Float, tMax: inout Float) -> Bool {
      if abs(dir) < 1e-6 {
         return origin >= minBound && origin <= maxBound
      }
      let invDir = 1.0 / dir
      var t0 = (minBound - origin) * invDir
      var t1 = (maxBound - origin) * invDir
      if t0 > t1 {
         swap(&t0, &t1)
      }
      tMin = max(tMin, t0)
      tMax = min(tMax, t1)
      return tMin <= tMax
   }
}

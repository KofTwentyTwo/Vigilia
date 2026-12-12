import Foundation

/// Operating mode reported by the Vigilia telemetry daemon.
public enum VigiliaMode: String, Codable, Sendable, Equatable {
   /// Active engineering operations mode with full luminance.
   case activeOps = "active_ops"
   /// Overnight standby mode with reduced luminance and completion recap.
   case nightWatch = "night_watch"
}

/// Operating system classification for a fleet node.
public enum NodeOperatingSystem: String, Codable, Sendable, Equatable {
   /// Microsoft Windows host.
   case windows
   /// Apple macOS host.
   case macos
   /// Linux host.
   case linux
   /// Unrecognized or undisclosed operating system.
   case unknown
}

/// Discovery source for a fleet node entry.
public enum NodeSource: String, Codable, Sendable, Equatable {
   /// The local machine hosting the daemon.
   case local
   /// A remote peer discovered via T3 Code environment links.
   case t3Linked = "t3_linked"
   /// A manually configured fleet peer.
   case manual
}

/// Connectivity and telemetry availability state for a fleet node.
public enum NodeStatus: String, Codable, Sendable, Equatable {
   /// Node is reachable and reporting live hardware metrics.
   case online
   /// Node is linked in T3 Code but has no active Vigilia daemon telemetry.
   case t3LinkedNoTelemetry = "t3_linked_no_telemetry"
   /// Node is unreachable or offline.
   case offline
}

/// Source used to produce the mission spotlight headline.
public enum HeadlineSource: String, Codable, Sendable, Equatable {
   /// Summarized by a local or remote language model.
   case llm
   /// Derived from deterministic template rules.
   case template
   /// Static standby message when idle.
   case standby
}

/// Action verb for an entry in the live T3 Code operations stream.
public enum OpsVerb: String, Codable, Sendable, Equatable {
   /// Source code or file edit event.
   case edit = "EDIT"
   /// Shell or command execution event.
   case exec = "EXEC"
   /// Tool invocation event.
   case tool = "TOOL"
   /// Subagent delegation or update event.
   case agent = "AGENT"
   /// Git or workflow checkpoint event.
   case checkpoint = "CHECKPOINT"
   /// Error or failure alert event.
   case err = "ERR"
}

/// Execution status of an operations stream event.
public enum OpsStatus: String, Codable, Sendable, Equatable {
   /// Operation is currently executing.
   case running
   /// Operation completed successfully.
   case ok
   /// Operation failed or raised an error.
   case failed
}

/// Live telemetry payload for a single machine in the Vigilia fleet.
public struct NodeTelemetry: Codable, Sendable, Equatable {
   /// Utilization thresholds governing fleet health and bottleneck classification.
   private enum Thresholds {
      static let bottleneckPercent: Double = 85.0
   }

   /// Stable machine identifier.
   public let id: String
   /// Human-readable display label (e.g. WORKSTATION, DARK HORSE).
   public let label: String
   /// Optional Tailscale IPv4/IPv6 address.
   public let tailscaleIp: String?
   /// Host operating system.
   public let os: NodeOperatingSystem
   /// Whether this node is the local machine running the screen saver.
   public let isLocal: Bool
   /// Discovery source for this node.
   public let source: NodeSource?
   /// Current connectivity and telemetry status.
   public let status: NodeStatus
   /// CPU utilization percentage in `[0, 100]`.
   public let cpuPercent: Double
   /// RAM utilization percentage in `[0, 100]`.
   public let ramPercent: Double
   /// RAM currently used in gigabytes.
   public let ramUsedGb: Double
   /// Total physical RAM in gigabytes.
   public let ramTotalGb: Double
   /// Optional live RAM working-set churn proxy in MB/s.
   public let ramActivityMbps: Double?
   /// Optional logical CPU core count.
   public let cpuCores: Int?
   /// Optional GPU utilization percentage in `[0, 100]`.
   public let gpuPercent: Double?
   /// Optional GPU VRAM (or unified memory budget) in gigabytes.
   public let gpuVramGb: Double?
   /// Optional live network receive throughput in MB/s.
   public let netRxMbps: Double?
   /// Optional live network transmit throughput in MB/s.
   public let netTxMbps: Double?
   /// Optional estimated aggregate network link capability in Gbps.
   public let netLinkGbps: Double?
   /// Optional total SSD/NVMe capacity in GiB.
   public let ssdTotalGb: Double?
   /// Optional SSD/NVMe utilization percentage in `[0, 100]`.
   public let ssdUsedPercent: Double?
   /// Optional live SSD/NVMe I/O throughput in MB/s.
   public let ssdIoMbps: Double?
   /// Optional total spinning HDD capacity in GiB.
   public let hddTotalGb: Double?
   /// Optional spinning HDD utilization percentage in `[0, 100]`.
   public let hddUsedPercent: Double?
   /// Optional live spinning HDD I/O throughput in MB/s.
   public let hddIoMbps: Double?
   /// Count of active T3 Code agents running on this node.
   public let activeAgents: Int
   /// Optional round-trip network latency in milliseconds.
   public let latencyMs: Int?
   /// Recent historical load samples (up to 60 values in `[0, 100]`).
   public let sparkline: [Double]
   /// Optional bottleneck or health warning text.
   public let warning: String?
   /// Optional per-node activity headline.
   public let headline: String?
   /// Optional active project name on this node.
   public let activeProject: String?
   /// Optional ISO-8601 timestamp when the node was last observed.
   public let lastSeenAt: String?

   /// Creates a `NodeTelemetry` record.
   public init(
      id: String,
      label: String,
      tailscaleIp: String? = nil,
      os: NodeOperatingSystem,
      isLocal: Bool,
      source: NodeSource? = nil,
      status: NodeStatus,
      cpuPercent: Double,
      ramPercent: Double,
      ramUsedGb: Double,
      ramTotalGb: Double,
      ramActivityMbps: Double? = nil,
      cpuCores: Int? = nil,
      gpuPercent: Double? = nil,
      gpuVramGb: Double? = nil,
      netRxMbps: Double? = nil,
      netTxMbps: Double? = nil,
      netLinkGbps: Double? = nil,
      ssdTotalGb: Double? = nil,
      ssdUsedPercent: Double? = nil,
      ssdIoMbps: Double? = nil,
      hddTotalGb: Double? = nil,
      hddUsedPercent: Double? = nil,
      hddIoMbps: Double? = nil,
      activeAgents: Int,
      latencyMs: Int? = nil,
      sparkline: [Double],
      warning: String? = nil,
      headline: String? = nil,
      activeProject: String? = nil,
      lastSeenAt: String? = nil
   ) {
      self.id = id
      self.label = label
      self.tailscaleIp = tailscaleIp
      self.os = os
      self.isLocal = isLocal
      self.source = source
      self.status = status
      self.cpuPercent = cpuPercent
      self.ramPercent = ramPercent
      self.ramUsedGb = ramUsedGb
      self.ramTotalGb = ramTotalGb
      self.ramActivityMbps = ramActivityMbps
      self.cpuCores = cpuCores
      self.gpuPercent = gpuPercent
      self.gpuVramGb = gpuVramGb
      self.netRxMbps = netRxMbps
      self.netTxMbps = netTxMbps
      self.netLinkGbps = netLinkGbps
      self.ssdTotalGb = ssdTotalGb
      self.ssdUsedPercent = ssdUsedPercent
      self.ssdIoMbps = ssdIoMbps
      self.hddTotalGb = hddTotalGb
      self.hddUsedPercent = hddUsedPercent
      self.hddIoMbps = hddIoMbps
      self.activeAgents = activeAgents
      self.latencyMs = latencyMs
      self.sparkline = sparkline
      self.warning = warning
      self.headline = headline
      self.activeProject = activeProject
      self.lastSeenAt = lastSeenAt
   }

   /// Highest observed hardware utilization across CPU, GPU, and RAM.
   public var peakLoadPercent: Double {
      max(cpuPercent, max(gpuPercent ?? 0.0, ramPercent))
   }

   /// True when this node is online and exceeds the 85% bottleneck threshold.
   public var isBottlenecked: Bool {
      status == .online && (cpuPercent >= Thresholds.bottleneckPercent || (gpuPercent ?? 0.0) >= Thresholds.bottleneckPercent)
   }

   /// Returns a redacted copy of this node suitable for Public/Redacted Mode.
   public func redacted(aliasLabel: String, aliasId: String) -> NodeTelemetry {
      let sanitizedWarning: String? = warning == nil ? nil : "HIGH LOAD"
      return NodeTelemetry(
         id: aliasId,
         label: aliasLabel,
         tailscaleIp: nil,
         os: os,
         isLocal: isLocal,
         source: source,
         status: status,
         cpuPercent: cpuPercent,
         ramPercent: ramPercent,
         ramUsedGb: ramUsedGb,
         ramTotalGb: ramTotalGb,
         ramActivityMbps: ramActivityMbps,
         cpuCores: cpuCores,
         gpuPercent: gpuPercent,
         gpuVramGb: gpuVramGb,
         netRxMbps: netRxMbps,
         netTxMbps: netTxMbps,
         netLinkGbps: netLinkGbps,
         ssdTotalGb: ssdTotalGb,
         ssdUsedPercent: ssdUsedPercent,
         ssdIoMbps: ssdIoMbps,
         hddTotalGb: hddTotalGb,
         hddUsedPercent: hddUsedPercent,
         hddIoMbps: hddIoMbps,
         activeAgents: activeAgents,
         latencyMs: latencyMs,
         sparkline: sparkline,
         warning: sanitizedWarning,
         headline: nil,
         activeProject: activeProject == nil ? nil : "WORKSPACE",
         lastSeenAt: lastSeenAt
      )
   }
}

/// Summary of an active T3 Code thread.
public struct ThreadSummary: Codable, Sendable, Equatable {
   /// Unique thread identifier.
   public let threadId: String
   /// Thread title.
   public let title: String
   /// Project repository name.
   public let project: String
   /// Active Git branch name, if available.
   public let branch: String?
   /// Thread lifecycle status string.
   public let status: String
   /// Model provider identifier.
   public let provider: String
   /// Optional model identifier.
   public let model: String?
   /// Number of active child subagents.
   public let activeSubagents: Int
   /// Optional ISO-8601 timestamp of the latest update.
   public let updatedAt: String?

   /// Creates a `ThreadSummary` record.
   public init(
      threadId: String,
      title: String,
      project: String,
      branch: String? = nil,
      status: String,
      provider: String,
      model: String? = nil,
      activeSubagents: Int,
      updatedAt: String? = nil
   ) {
      self.threadId = threadId
      self.title = title
      self.project = project
      self.branch = branch
      self.status = status
      self.provider = provider
      self.model = model
      self.activeSubagents = activeSubagents
      self.updatedAt = updatedAt
   }

   /// Returns a redacted copy with project, branch, and title scrubbed.
   public func redacted(index: Int) -> ThreadSummary {
      ThreadSummary(
         threadId: "thread-\(index + 1)",
         title: "ACTIVE ENGINEERING SESSION \(index + 1)",
         project: "WORKSPACE",
         branch: nil,
         status: status,
         provider: provider,
         model: nil,
         activeSubagents: activeSubagents,
         updatedAt: updatedAt
      )
   }
}

/// Recently finished task shown in Night Watch recap mode and used to hydrate decaying satellite parcels.
public struct CompletedTask: Codable, Sendable, Equatable {
   /// Optional T3 Code thread identifier used for stable parcel ownership across active and decaying phases.
   public let threadId: String?
   /// Completed task title.
   public let title: String
   /// Project repository name.
   public let project: String
   /// ISO-8601 completion timestamp.
   public let completedAt: String

   /// Creates a `CompletedTask` record.
   public init(threadId: String? = nil, title: String, project: String, completedAt: String) {
      self.threadId = threadId
      self.title = title
      self.project = project
      self.completedAt = completedAt
   }

   /// Returns a redacted copy of this completed task.
   public func redacted(index: Int) -> CompletedTask {
      CompletedTask(
         threadId: String(format: "completed-%02d", index + 1),
         title: "COMPLETED PIPELINE MILESTONE \(index + 1)",
         project: "WORKSPACE",
         completedAt: completedAt
      )
   }
}

/// High-level mission spotlight summary for the active fleet.
public struct MissionSpotlight: Codable, Sendable, Equatable {
   /// Concise mission spotlight headline string.
   public let headline: String
   /// Mechanism that generated the headline.
   public let headlineSource: HeadlineSource
   /// Seconds elapsed since last interactive engineering activity.
   public let idleSeconds: Int
   /// Currently active T3 Code threads.
   public let activeThreads: [ThreadSummary]
   /// Up to 3 recently completed tasks.
   public let recentCompleted: [CompletedTask]

   /// Creates a `MissionSpotlight` record.
   public init(
      headline: String,
      headlineSource: HeadlineSource,
      idleSeconds: Int,
      activeThreads: [ThreadSummary],
      recentCompleted: [CompletedTask]
   ) {
      self.headline = headline
      self.headlineSource = headlineSource
      self.idleSeconds = idleSeconds
      self.activeThreads = activeThreads
      self.recentCompleted = recentCompleted
   }

   /// Returns a redacted copy suitable for public displays.
   public func redacted() -> MissionSpotlight {
      MissionSpotlight(
         headline: "LIVE 3D MAINFRAME METROPOLIS TELEMETRY",
         headlineSource: headlineSource,
         idleSeconds: idleSeconds,
         activeThreads: activeThreads.enumerated().map { index, thread in
            thread.redacted(index: index)
         },
         recentCompleted: recentCompleted.enumerated().map { index, task in
            task.redacted(index: index)
         }
      )
   }
}

/// Single event emitted in the T3 Code operations stream.
public struct OpsEvent: Codable, Sendable, Equatable {
   /// Unique event identifier.
   public let id: String
   /// ISO-8601 event timestamp.
   public let timestamp: String
   /// Operation verb category.
   public let verb: OpsVerb
   /// Current status of the operation.
   public let status: OpsStatus
   /// Associated project identifier.
   public let project: String
   /// Concise single-line event summary.
   public let summary: String

   /// Creates an `OpsEvent` record.
   public init(
      id: String,
      timestamp: String,
      verb: OpsVerb,
      status: OpsStatus,
      project: String,
      summary: String
   ) {
      self.id = id
      self.timestamp = timestamp
      self.verb = verb
      self.status = status
      self.project = project
      self.summary = summary
   }

   /// Returns a redacted copy scrubbing repository paths, hostnames, and identifiers.
   public func redacted(index: Int) -> OpsEvent {
      let genericSummary: String
      switch verb {
      case .edit:
         genericSummary = "updating module source buffer"
      case .exec:
         genericSummary = "running build & verification suite"
      case .tool:
         genericSummary = "syncing fleet environment links"
      case .agent:
         genericSummary = "coordinating background worker pass"
      case .checkpoint:
         genericSummary = "verified pipeline checkpoint #\(index + 1)"
      case .err:
         genericSummary = "backpressure alert detected on compute tier"
      }
      return OpsEvent(
         id: "evt-\(index + 1)",
         timestamp: timestamp,
         verb: verb,
         status: status,
         project: "WORKSPACE",
         summary: genericSummary
      )
   }
}

/// Root telemetry snapshot conforming to `/protocol/snapshot.v1.schema.json`.
public struct VigiliaSnapshot: Codable, Sendable, Equatable {
   /// Current supported telemetry snapshot protocol schema version.
   public static let currentSchemaVersion = 1

   /// Deterministic placeholder node aliases used when redacting hostnames for public displays.
   private static let redactedAliases: [String] = [
      "NODE-ALPHA",
      "NODE-DELTA",
      "NODE-GAMMA",
      "NODE-BETA",
      "NODE-OMEGA"
   ]

   /// Protocol schema version (currently `1`).
   public let schemaVersion: Int
   /// ISO-8601 generation timestamp.
   public let generatedAt: String
   /// Active ops or overnight Night Watch display mode.
   public let mode: VigiliaMode
   /// Whether sensitive project, branch, and hostname fields have been redacted.
   public let redacted: Bool
   /// Whether this snapshot was synthesized by Demo Mode.
   public let demo: Bool
   /// Telemetry for the local host running the Vigilia daemon.
   public let localNode: NodeTelemetry
   /// Telemetry for discovered remote fleet peers.
   public let peers: [NodeTelemetry]
   /// Active mission spotlight summary.
   public let mission: MissionSpotlight
   /// Rolling operations stream events (newest first or chronological).
   public let opsStream: [OpsEvent]

   /// Creates a `VigiliaSnapshot` payload with the specified schema version, fleet nodes, mission spotlight, and operations stream.
   public init(
      schemaVersion: Int = VigiliaSnapshot.currentSchemaVersion,
      generatedAt: String,
      mode: VigiliaMode,
      redacted: Bool,
      demo: Bool,
      localNode: NodeTelemetry,
      peers: [NodeTelemetry],
      mission: MissionSpotlight,
      opsStream: [OpsEvent]
   ) {
      self.schemaVersion = schemaVersion
      self.generatedAt = generatedAt
      self.mode = mode
      self.redacted = redacted
      self.demo = demo
      self.localNode = localNode
      self.peers = peers
      self.mission = mission
      self.opsStream = opsStream
   }

   /// Decodes a `VigiliaSnapshot` from raw UTF-8 JSON bytes.
   public static func decodeJSON(_ data: Data) throws -> VigiliaSnapshot {
      let decoder = JSONDecoder()
      return try decoder.decode(Self.self, from: data)
   }

   /// Returns a redacted copy suitable for Public/Redacted Mode displays.
   public func redactedCopy() -> VigiliaSnapshot {
      let redactedLocal = localNode.redacted(
         aliasLabel: Self.redactedAliases[0],
         aliasId: "node-alpha"
      )
      let redactedPeers = peers.enumerated().map { index, peer in
         let aliasIndex = index + 1
         let aliasLabel: String
         if aliasIndex < Self.redactedAliases.count {
            aliasLabel = Self.redactedAliases[aliasIndex]
         } else {
            aliasLabel = String(format: "NODE-%02d", aliasIndex + 1)
         }
         return peer.redacted(
            aliasLabel: aliasLabel,
            aliasId: aliasLabel.lowercased()
         )
      }
      let redactedOps = opsStream.enumerated().map { index, event in
         event.redacted(index: index)
      }
      return VigiliaSnapshot(
         schemaVersion: schemaVersion,
         generatedAt: generatedAt,
         mode: mode,
         redacted: true,
         demo: demo,
         localNode: redactedLocal,
         peers: redactedPeers,
         mission: mission.redacted(),
         opsStream: redactedOps
      )
   }
}

import Foundation

/// Generates deterministic, smoothly animated synthetic fleet telemetry matching the Vigilia daemon & Windows fixtures.
public enum DemoSnapshotGenerator {
   /// Waveform, hardware specification, and cadence constants for deterministic synthetic telemetry generation.
   private enum Constants {
      static let sparklineSamples = 24
      static let sparklineStepRadians: Double = 0.35
      static let sparklineAmplitude: Double = 6.5
      static let maxPercent: Double = 100.0
      static let minPercent: Double = 0.0
      static let nightIdleSeconds = 1_840
      static let activeIdleSeconds = 12

      // Workstation synthetic telemetry parameters
      static let wsCpuBase: Double = 46.0
      static let wsCpuFreq: Double = 0.42
      static let wsCpuAmp: Double = 8.0
      static let wsCpuSpikeBoost: Double = 16.0
      static let wsGpuBase: Double = 58.0
      static let wsGpuFreq: Double = 0.35
      static let wsGpuAmp: Double = 9.0
      static let wsGpuSpikeBoost: Double = 14.0
      static let wsRamBase: Double = 54.0
      static let wsRamFreq: Double = 0.15
      static let wsRamAmp: Double = 2.5
      static let wsRamUsedGb: Double = 39.3
      static let wsRamTotalGb: Double = 64.0
      static let wsCpuCores = 16
      static let wsGpuVramGb: Double = 16.0
      static let wsNormalAgents = 3
      static let wsSpikeAgents = 5
      static let wsSparklineFreq: Double = 0.5

      // Dark Horse synthetic telemetry parameters
      static let dhCpuBase: Double = 74.0
      static let dhCpuFreq: Double = 0.68
      static let dhCpuAmp: Double = 7.0
      static let dhCpuSpikeBoost: Double = 18.0
      static let dhGpuBase: Double = 89.0
      static let dhGpuFreq: Double = 0.55
      static let dhGpuAmp: Double = 4.5
      static let dhGpuSpikeBoost: Double = 8.0
      static let dhRamBase: Double = 78.0
      static let dhRamFreq: Double = 0.22
      static let dhRamAmp: Double = 3.0
      static let dhRamUsedGb: Double = 87.3
      static let dhRamTotalGb: Double = 128.0
      static let dhCpuCores = 32
      static let dhGpuVramGb: Double = 96.0
      static let dhNormalAgents = 2
      static let dhSpikeAgents = 4
      static let dhNormalLatencyMs = 4
      static let dhSpikeLatencyMs = 14
      static let dhSparklineFreq: Double = 0.7
      static let dhSparklinePhaseOffset: Double = 1.0

      // Grogu synthetic telemetry parameters
      static let grCpuBase: Double = 31.0
      static let grCpuFreq: Double = 0.31
      static let grCpuPhaseOffset: Double = 1.2
      static let grCpuAmp: Double = 6.0
      static let grGpuBase: Double = 44.0
      static let grGpuFreq: Double = 0.28
      static let grGpuPhaseOffset: Double = 0.7
      static let grGpuAmp: Double = 7.0
      static let grRamBase: Double = 41.0
      static let grRamFreq: Double = 0.14
      static let grRamAmp: Double = 2.0
      static let grRamUsedGb: Double = 16.3
      static let grRamTotalGb: Double = 32.0
      static let grCpuCores = 12
      static let grGpuVramGb: Double = 24.0
      static let grActiveAgents = 1
      static let grLatencyMs = 6
      static let grSparklineFreq: Double = 0.4
      static let grSparklinePhaseOffset: Double = 2.2

      // Lore synthetic telemetry parameters
      static let lrCpuBase: Double = 48.0
      static let lrCpuFreq: Double = 0.37
      static let lrCpuPhaseOffset: Double = 2.1
      static let lrCpuAmp: Double = 8.0
      static let lrCpuSpikeBoost: Double = 9.0
      static let lrGpuBase: Double = 82.0
      static let lrGpuFreq: Double = 0.44
      static let lrGpuPhaseOffset: Double = 1.1
      static let lrGpuAmp: Double = 5.0
      static let lrGpuSpikeBoost: Double = 6.0
      static let lrRamBase: Double = 63.0
      static let lrRamFreq: Double = 0.18
      static let lrRamAmp: Double = 2.5
      static let lrRamUsedGb: Double = 92.8
      static let lrRamTotalGb: Double = 128.0
      static let lrCpuCores = 24
      static let lrGpuVramGb: Double = 24.0
      static let lrActiveAgents = 2
      static let lrLatencyMs = 9
      static let lrSparklineFreq: Double = 0.6
      static let lrSparklinePhaseOffset: Double = 3.4

      // Demo mission thread subagent counts
      static let metalThreadSubagents = 3
      static let d3d11ThreadSubagents = 2
      static let daemonThreadSubagents = 2
      static let hudThreadSubagents = 1
   }

   /// Produces an animated `VigiliaSnapshot` at `elapsedSeconds` with optional spike, Night Watch, and redaction flags.
   public static func makeSnapshot(
      elapsedSeconds: Double,
      spike: Bool = false,
      nightWatch: Bool = false,
      redacted: Bool = false
   ) -> VigiliaSnapshot {
      let wsCpu = clampPercent(
         Constants.wsCpuBase
            + sin(elapsedSeconds * Constants.wsCpuFreq) * Constants.wsCpuAmp
            + (spike ? Constants.wsCpuSpikeBoost : 0.0)
      )
      let wsGpu = clampPercent(
         Constants.wsGpuBase
            + cos(elapsedSeconds * Constants.wsGpuFreq) * Constants.wsGpuAmp
            + (spike ? Constants.wsGpuSpikeBoost : 0.0)
      )
      let wsRam = clampPercent(
         Constants.wsRamBase
            + sin(elapsedSeconds * Constants.wsRamFreq) * Constants.wsRamAmp
      )

      let dhCpu = clampPercent(
         Constants.dhCpuBase
            + sin(elapsedSeconds * Constants.dhCpuFreq) * Constants.dhCpuAmp
            + (spike ? Constants.dhCpuSpikeBoost : 0.0)
      )
      let dhGpu = clampPercent(
         Constants.dhGpuBase
            + cos(elapsedSeconds * Constants.dhGpuFreq) * Constants.dhGpuAmp
            + (spike ? Constants.dhGpuSpikeBoost : 0.0)
      )
      let dhRam = clampPercent(
         Constants.dhRamBase
            + sin(elapsedSeconds * Constants.dhRamFreq) * Constants.dhRamAmp
      )

      let grCpu = clampPercent(
         Constants.grCpuBase
            + sin(elapsedSeconds * Constants.grCpuFreq + Constants.grCpuPhaseOffset) * Constants.grCpuAmp
      )
      let grGpu = clampPercent(
         Constants.grGpuBase
            + cos(elapsedSeconds * Constants.grGpuFreq + Constants.grGpuPhaseOffset) * Constants.grGpuAmp
      )
      let grRam = clampPercent(
         Constants.grRamBase
            + sin(elapsedSeconds * Constants.grRamFreq) * Constants.grRamAmp
      )

      let lrCpu = clampPercent(
         Constants.lrCpuBase
            + sin(elapsedSeconds * Constants.lrCpuFreq + Constants.lrCpuPhaseOffset) * Constants.lrCpuAmp
            + (spike ? Constants.lrCpuSpikeBoost : 0.0)
      )
      let lrGpu = clampPercent(
         Constants.lrGpuBase
            + cos(elapsedSeconds * Constants.lrGpuFreq + Constants.lrGpuPhaseOffset) * Constants.lrGpuAmp
            + (spike ? Constants.lrGpuSpikeBoost : 0.0)
      )
      let lrRam = clampPercent(
         Constants.lrRamBase
            + sin(elapsedSeconds * Constants.lrRamFreq) * Constants.lrRamAmp
      )

      let timestamp = ISO8601DateFormatter().string(from: Date())

      let workstation = NodeTelemetry(
         id: "workstation",
         label: "WORKSTATION",
         tailscaleIp: "100.64.0.10",
         os: .macos,
         isLocal: true,
         source: .local,
         status: .online,
         cpuPercent: wsCpu,
         ramPercent: wsRam,
         ramUsedGb: Constants.wsRamUsedGb,
         ramTotalGb: Constants.wsRamTotalGb,
         cpuCores: Constants.wsCpuCores,
         gpuPercent: wsGpu,
         gpuVramGb: Constants.wsGpuVramGb,
         activeAgents: spike ? Constants.wsSpikeAgents : Constants.wsNormalAgents,
         latencyMs: 0,
         sparkline: makeSparkline(base: wsCpu, phase: elapsedSeconds * Constants.wsSparklineFreq),
         warning: nil,
         headline: "Orchestrating dual-native Metal & Direct3D pipeline",
         activeProject: "KofTwentyTwo/Vigilia",
         lastSeenAt: timestamp
      )

      let darkHorse = NodeTelemetry(
         id: "dark-horse",
         label: "DARK HORSE",
         tailscaleIp: "100.64.0.14",
         os: .windows,
         isLocal: false,
         source: .t3Linked,
         status: .online,
         cpuPercent: dhCpu,
         ramPercent: dhRam,
         ramUsedGb: Constants.dhRamUsedGb,
         ramTotalGb: Constants.dhRamTotalGb,
         cpuCores: Constants.dhCpuCores,
         gpuPercent: dhGpu,
         gpuVramGb: Constants.dhGpuVramGb,
         activeAgents: spike ? Constants.dhSpikeAgents : Constants.dhNormalAgents,
         latencyMs: spike ? Constants.dhSpikeLatencyMs : Constants.dhNormalLatencyMs,
         sparkline: makeSparkline(
            base: dhGpu,
            phase: elapsedSeconds * Constants.dhSparklineFreq + Constants.dhSparklinePhaseOffset
         ),
         warning: "BOTTLENECK",
         headline: "Compiling shader verification suite under load",
         activeProject: "KofTwentyTwo/Vigilia",
         lastSeenAt: timestamp
      )

      let grogu = NodeTelemetry(
         id: "grogu",
         label: "GROGU",
         tailscaleIp: "100.64.0.21",
         os: .macos,
         isLocal: false,
         source: .t3Linked,
         status: .online,
         cpuPercent: grCpu,
         ramPercent: grRam,
         ramUsedGb: Constants.grRamUsedGb,
         ramTotalGb: Constants.grRamTotalGb,
         cpuCores: Constants.grCpuCores,
         gpuPercent: grGpu,
         gpuVramGb: Constants.grGpuVramGb,
         activeAgents: Constants.grActiveAgents,
         latencyMs: Constants.grLatencyMs,
         sparkline: makeSparkline(
            base: grCpu,
            phase: elapsedSeconds * Constants.grSparklineFreq + Constants.grSparklinePhaseOffset
         ),
         warning: nil,
         headline: "Streaming Metal 3 frame capture metrics",
         activeProject: "KofTwentyTwo/Vigilia",
         lastSeenAt: timestamp
      )

      let lore = NodeTelemetry(
         id: "lore",
         label: "LORE",
         tailscaleIp: "100.64.0.32",
         os: .linux,
         isLocal: false,
         source: .t3Linked,
         status: .online,
         cpuPercent: lrCpu,
         ramPercent: lrRam,
         ramUsedGb: Constants.lrRamUsedGb,
         ramTotalGb: Constants.lrRamTotalGb,
         cpuCores: Constants.lrCpuCores,
         gpuPercent: lrGpu,
         gpuVramGb: Constants.lrGpuVramGb,
         activeAgents: Constants.lrActiveAgents,
         latencyMs: Constants.lrLatencyMs,
         sparkline: makeSparkline(
            base: lrGpu,
            phase: elapsedSeconds * Constants.lrSparklineFreq + Constants.lrSparklinePhaseOffset
         ),
         warning: nil,
         headline: "Routing Tailscale telemetry gateway streams",
         activeProject: "KofTwentyTwo/Vigilia",
         lastSeenAt: timestamp
      )

      let darth = NodeTelemetry(
         id: "darth",
         label: "DARTH",
         tailscaleIp: "100.64.0.48",
         os: .windows,
         isLocal: false,
         source: .manual,
         status: .offline,
         cpuPercent: 0.0,
         ramPercent: 0.0,
         ramUsedGb: 0.0,
         ramTotalGb: 0.0,
         cpuCores: nil,
         gpuPercent: nil,
         gpuVramGb: nil,
         activeAgents: 0,
         latencyMs: nil,
         sparkline: Array(repeating: 0.0, count: Constants.sparklineSamples),
         warning: "OFFLINE",
         headline: nil,
         activeProject: nil,
         lastSeenAt: nil
      )

      let mission = MissionSpotlight(
         headline: nightWatch
            ? "NIGHT WATCH · 3 RUNS COMPLETED · FLEET NOMINAL"
            : "BUILDING DUAL-NATIVE METAL & DIRECT3D 3D MAINFRAME WORLD",
         headlineSource: nightWatch ? .standby : .template,
         idleSeconds: nightWatch ? Constants.nightIdleSeconds : Constants.activeIdleSeconds,
         activeThreads: nightWatch ? [] : [
            ThreadSummary(
               threadId: "thr-vigilia-metal",
               title: "Native macOS Metal 3 Grand Metropolis Screen Saver",
               project: "Vigilia",
               branch: "feat/vigilia-macos-metal",
               status: "running",
               provider: "anthropic",
               model: "claude-opus-4",
               activeSubagents: Constants.metalThreadSubagents,
               updatedAt: timestamp
            ),
            ThreadSummary(
               threadId: "thr-vigilia-d3d11",
               title: "Windows Direct3D 11 4x MSAA + Tubular Optical Conduits",
               project: "Vigilia",
               branch: "feat/vigilia-d3d11-parity",
               status: "running",
               provider: "openai",
               model: "gpt-5-codex",
               activeSubagents: Constants.d3d11ThreadSubagents,
               updatedAt: timestamp
            ),
            ThreadSummary(
               threadId: "thr-vigilia-daemon",
               title: "Rust Telemetry Bus & Atomic Snapshot Relay",
               project: "Vigilia",
               branch: "feat/vigilia-daemon",
               status: "running",
               provider: "google",
               model: "gemini-2.5-pro",
               activeSubagents: Constants.daemonThreadSubagents,
               updatedAt: timestamp
            ),
            ThreadSummary(
               threadId: "thr-vigilia-hud",
               title: "Resolution-Independent 60% Scale CoreText Telemetry Stream",
               project: "Vigilia",
               branch: "feat/vigilia-hud-scale",
               status: "running",
               provider: "anthropic",
               model: "claude-sonnet-4",
               activeSubagents: Constants.hudThreadSubagents,
               updatedAt: timestamp
            )
         ],
         recentCompleted: [
            CompletedTask(title: "Validated Metal 3 4x MSAA HDR Bloom & Planar Reflection Pipeline", project: "Vigilia", completedAt: timestamp),
            CompletedTask(title: "Passed 142 Rust Telemetry Bus Protocol Invariants", project: "Vigilia", completedAt: timestamp),
            CompletedTask(title: "Synchronized Windows Direct3D & macOS Optical Docking Ports", project: "Vigilia", completedAt: timestamp),
            CompletedTask(title: "Verified Zero Z-Fighting Architectural Mesh & fwidth Anti-Aliasing", project: "Vigilia", completedAt: timestamp)
         ]
      )

      let opsStream: [OpsEvent] = [
         OpsEvent(id: "demo-1", timestamp: timestamp, verb: .agent, status: .running, project: "Vigilia", summary: "metal-shader-verifier :: Cook-Torrance GGX + fwidth-filtered 3D interiors"),
         OpsEvent(id: "demo-2", timestamp: timestamp, verb: .edit, status: .ok, project: "Vigilia", summary: "MetropolisShaders.metal :: tubular optical conduit sheath + feathered pulses"),
         OpsEvent(id: "demo-3", timestamp: timestamp, verb: .err, status: spike ? .failed : .running, project: "Vigilia", summary: "dark-horse.gpu == \(Int(dhGpu.rounded()))% [THERMAL BACKPRESSURE]"),
         OpsEvent(id: "demo-4", timestamp: timestamp, verb: .edit, status: .ok, project: "Vigilia", summary: "MetropolisSceneMath.swift :: 3D optical docking ports + 64-step conduits"),
         OpsEvent(id: "demo-5", timestamp: timestamp, verb: .exec, status: .ok, project: "Vigilia", summary: "cargo test --workspace --release (142 passed, 0 warnings)"),
         OpsEvent(id: "demo-6", timestamp: timestamp, verb: .tool, status: .ok, project: "Vigilia", summary: "t3_environment_links :: 4 online / 1 offline [tailscale mesh]"),
         OpsEvent(id: "demo-7", timestamp: timestamp, verb: .edit, status: .ok, project: "Vigilia", summary: "MetropolisRenderer.swift :: 4x MSAA HDR target + nearZ=2.5 depth precision"),
         OpsEvent(id: "demo-8", timestamp: timestamp, verb: .edit, status: .ok, project: "Vigilia", summary: "TextRasterizer.swift :: uiScale 60% floating telemetry & fleet strip"),
         OpsEvent(id: "demo-9", timestamp: timestamp, verb: .agent, status: .ok, project: "Vigilia", summary: "d3d11-parity-checker :: Windows & macOS PBR + HUD layouts 100% aligned"),
         OpsEvent(id: "demo-10", timestamp: timestamp, verb: .exec, status: .ok, project: "Vigilia", summary: "swift test --package-path macos (all Swift 6 strict suites green)"),
         OpsEvent(id: "demo-11", timestamp: timestamp, verb: .tool, status: .ok, project: "Vigilia", summary: "metal-capture :: half-res planar reflection + dual-stage Gaussian bloom"),
         OpsEvent(id: "demo-12", timestamp: timestamp, verb: .checkpoint, status: .ok, project: "Vigilia", summary: "9f4c2a1 [zero Z-fighting viaduct piers & non-overlapping setbacks]"),
         OpsEvent(id: "demo-13", timestamp: timestamp, verb: .exec, status: .ok, project: "Vigilia", summary: "vigilia-daemon --bind 127.0.0.1:19773 --sse-cadence 500ms"),
         OpsEvent(id: "demo-14", timestamp: timestamp, verb: .tool, status: .ok, project: "Vigilia", summary: "tailscale.status :: workstation(0ms) dark-horse(4ms) grogu(6ms) lore(9ms)"),
         OpsEvent(id: "demo-15", timestamp: timestamp, verb: .agent, status: .ok, project: "Vigilia", summary: "camera-auditor :: sweeping flythrough/aerial/canyon clearances verified"),
         OpsEvent(id: "demo-16", timestamp: timestamp, verb: .edit, status: .ok, project: "Vigilia", summary: "MetropolisShaders.metal :: softened Workstation atrium light coves"),
         OpsEvent(id: "demo-17", timestamp: timestamp, verb: .checkpoint, status: .ok, project: "Vigilia", summary: "a83e71b [anti-flicker MSAA + band-limited mullions & blinds]"),
         OpsEvent(id: "demo-18", timestamp: timestamp, verb: .exec, status: .ok, project: "Vigilia", summary: "dotnet test windows/Vigilia.sln --configuration Release (green)"),
         OpsEvent(id: "demo-19", timestamp: timestamp, verb: .tool, status: .ok, project: "Vigilia", summary: "oled-drift-guard :: active +/-6px 60s sinusoidal protection"),
         OpsEvent(id: "demo-20", timestamp: timestamp, verb: .checkpoint, status: .ok, project: "Vigilia", summary: "b12d04e [dual-native photorealistic metropolis ready for deployment]")
      ]

      let snapshot = VigiliaSnapshot(
         schemaVersion: VigiliaSnapshot.currentSchemaVersion,
         generatedAt: timestamp,
         mode: nightWatch ? .nightWatch : .activeOps,
         redacted: false,
         demo: true,
         localNode: workstation,
         peers: [darkHorse, grogu, lore, darth],
         mission: mission,
         opsStream: opsStream
      )

      return redacted ? snapshot.redactedCopy() : snapshot
   }

   /// Clamps a raw utilization percentage into the canonical `[0, 100]` range.
   private static func clampPercent(_ value: Double) -> Double {
      min(Constants.maxPercent, max(Constants.minPercent, value))
   }

   /// Synthesizes a deterministic sinusoidal sparkline series centered around `base` at the given `phase` offset.
   private static func makeSparkline(base: Double, phase: Double) -> [Double] {
      (0..<Constants.sparklineSamples).map { idx in
         let step = Double(idx) * Constants.sparklineStepRadians
         return clampPercent(base + sin(phase + step) * Constants.sparklineAmplitude)
      }
   }
}

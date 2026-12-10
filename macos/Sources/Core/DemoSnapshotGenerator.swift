import Foundation

/// Generates deterministic, smoothly animated synthetic fleet telemetry matching the Vigilia daemon & Windows fixtures.
public enum DemoSnapshotGenerator {
   private enum Constants {
      static let sparklineSamples = 24
      static let maxPercent: Double = 100.0
      static let minPercent: Double = 0.0
      static let nightIdleSeconds = 1_840
      static let activeIdleSeconds = 12
   }

   /// Produces an animated `VigiliaSnapshot` at `elapsedSeconds` with optional spike, Night Watch, and redaction flags.
   public static func makeSnapshot(
      elapsedSeconds: Double,
      spike: Bool = false,
      nightWatch: Bool = false,
      redacted: Bool = false
   ) -> VigiliaSnapshot {
      let wsCpu = clampPercent(46.0 + sin(elapsedSeconds * 0.42) * 8.0 + (spike ? 16.0 : 0.0))
      let wsGpu = clampPercent(58.0 + cos(elapsedSeconds * 0.35) * 9.0 + (spike ? 14.0 : 0.0))
      let wsRam = clampPercent(54.0 + sin(elapsedSeconds * 0.15) * 2.5)

      let dhCpu = clampPercent(74.0 + sin(elapsedSeconds * 0.68) * 7.0 + (spike ? 18.0 : 0.0))
      let dhGpu = clampPercent(89.0 + cos(elapsedSeconds * 0.55) * 4.5 + (spike ? 8.0 : 0.0))
      let dhRam = clampPercent(78.0 + sin(elapsedSeconds * 0.22) * 3.0)

      let grCpu = clampPercent(31.0 + sin(elapsedSeconds * 0.31 + 1.2) * 6.0)
      let grGpu = clampPercent(44.0 + cos(elapsedSeconds * 0.28 + 0.7) * 7.0)
      let grRam = clampPercent(41.0 + sin(elapsedSeconds * 0.14) * 2.0)

      let lrCpu = clampPercent(48.0 + sin(elapsedSeconds * 0.37 + 2.1) * 8.0 + (spike ? 9.0 : 0.0))
      let lrGpu = clampPercent(82.0 + cos(elapsedSeconds * 0.44 + 1.1) * 5.0 + (spike ? 6.0 : 0.0))
      let lrRam = clampPercent(63.0 + sin(elapsedSeconds * 0.18) * 2.5)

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
         ramUsedGb: 39.3,
         ramTotalGb: 64.0,
         cpuCores: 16,
         gpuPercent: wsGpu,
         gpuVramGb: 16.0,
         activeAgents: spike ? 5 : 3,
         latencyMs: 0,
         sparkline: makeSparkline(base: wsCpu, phase: elapsedSeconds * 0.5),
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
         ramUsedGb: 87.3,
         ramTotalGb: 128.0,
         cpuCores: 32,
         gpuPercent: dhGpu,
         gpuVramGb: 96.0,
         activeAgents: spike ? 4 : 2,
         latencyMs: spike ? 14 : 4,
         sparkline: makeSparkline(base: dhGpu, phase: elapsedSeconds * 0.7 + 1.0),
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
         ramUsedGb: 16.3,
         ramTotalGb: 32.0,
         cpuCores: 12,
         gpuPercent: grGpu,
         gpuVramGb: 24.0,
         activeAgents: 1,
         latencyMs: 6,
         sparkline: makeSparkline(base: grCpu, phase: elapsedSeconds * 0.4 + 2.2),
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
         ramUsedGb: 92.8,
         ramTotalGb: 128.0,
         cpuCores: 24,
         gpuPercent: lrGpu,
         gpuVramGb: 24.0,
         activeAgents: 2,
         latencyMs: 9,
         sparkline: makeSparkline(base: lrGpu, phase: elapsedSeconds * 0.6 + 3.4),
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
               activeSubagents: 3,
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
               activeSubagents: 2,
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
               activeSubagents: 2,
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
               activeSubagents: 1,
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
         schemaVersion: 1,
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

   private static func clampPercent(_ value: Double) -> Double {
      min(Constants.maxPercent, max(Constants.minPercent, value))
   }

   private static func makeSparkline(base: Double, phase: Double) -> [Double] {
      (0..<Constants.sparklineSamples).map { idx in
         let step = Double(idx) * 0.35
         return clampPercent(base + sin(phase + step) * 6.5)
      }
   }
}

using System.Globalization;

namespace Vigilia.Core;

/// <summary>
/// Generates deterministic synthetic <see cref="VigiliaSnapshot"/> payloads for demo and offline preview modes.
/// </summary>
public static class DemoSnapshotGenerator
{
   private const float PhaseStepPerTick = 0.25f;
   private const float SingleDecimalScale = 10f;
   private const float HighCpuWarningThreshold = 85f;
   private const float HighGpuWarningThreshold = 86f;

   private const float LocalCpuBase = 38f;
   private const float LocalCpuSinAmplitude = 18f;
   private const float LocalCpuCosFrequency = 0.37f;
   private const float LocalCpuCosAmplitude = 9f;
   private const float LocalCpuMin = 8f;
   private const float LocalCpuMax = 96f;
   private const float LocalGpuBase = 52f;
   private const float LocalGpuCosFrequency = 0.7f;
   private const float LocalGpuCosAmplitude = 22f;
   private const float LocalGpuMin = 10f;
   private const float LocalGpuMax = 94f;
   private const float LocalRamPercent = 61.4f;
   private const float LocalRamUsedGb = 39.3f;
   private const float LocalRamTotalGb = 64.0f;
   private const float LocalRamActivityBase = 145f;
   private const float LocalRamActivityAmp = 85f;
   private const int LocalCpuCores = 16;
   private const float LocalGpuVramGb = 16.0f;
   private const int LocalActiveAgents = 3;
   private const float LocalWaveBase = 44f;
   private const float LocalWaveAmplitude = 18f;
   private const float LocalNetLinkGbps = 10.0f;
   private const float LocalNetRxBase = 42f;
   private const float LocalNetRxAmp = 28f;
   private const float LocalNetTxBase = 24f;
   private const float LocalNetTxAmp = 16f;
   private const float LocalSsdTotalGb = 4096f;
   private const float LocalSsdUsedPercent = 64.2f;
   private const float LocalSsdIoBase = 340f;
   private const float LocalSsdIoAmp = 220f;
   private const float LocalHddTotalGb = 16384f;
   private const float LocalHddUsedPercent = 71.5f;
   private const float LocalHddIoBase = 48f;
   private const float LocalHddIoAmp = 32f;

   private const float DarkHorseCpuBase = 64f;
   private const float DarkHorseCpuPhaseOffset = 1.1f;
   private const float DarkHorseCpuAmplitude = 21f;
   private const float DarkHorseCpuMin = 12f;
   private const float DarkHorseCpuMax = 95f;
   private const float DarkHorseGpuBase = 78f;
   private const float DarkHorseGpuFrequency = 0.5f;
   private const float DarkHorseGpuAmplitude = 16f;
   private const float DarkHorseGpuMin = 15f;
   private const float DarkHorseGpuMax = 98f;
   private const float DarkHorseRamPercent = 68.2f;
   private const float DarkHorseRamUsedGb = 87.3f;
   private const float DarkHorseRamTotalGb = 128.0f;
   private const float DarkHorseRamActivityBase = 260f;
   private const float DarkHorseRamActivityAmp = 140f;
   private const int DarkHorseCpuCores = 32;
   private const float DarkHorseGpuVramGb = 96.0f;
   private const int DarkHorseActiveAgents = 2;
   private const int DarkHorseLatencyMs = 12;
   private const float DarkHorseWaveBase = 68f;
   private const float DarkHorseWaveAmplitude = 17f;
   private const float DarkHorseNetLinkGbps = 10.0f;
   private const float DarkHorseNetRxBase = 115f;
   private const float DarkHorseNetRxAmp = 64f;
   private const float DarkHorseNetTxBase = 82f;
   private const float DarkHorseNetTxAmp = 48f;
   private const float DarkHorseSsdTotalGb = 4096f;
   private const float DarkHorseSsdUsedPercent = 58.4f;
   private const float DarkHorseSsdIoBase = 520f;
   private const float DarkHorseSsdIoAmp = 310f;

   private const float GroguCpuBase = 29f;
   private const float GroguCpuPhaseOffset = 2.3f;
   private const float GroguCpuAmplitude = 14f;
   private const float GroguCpuMin = 5f;
   private const float GroguCpuMax = 88f;
   private const float GroguGpuBase = 44f;
   private const float GroguGpuFrequency = 0.8f;
   private const float GroguGpuAmplitude = 20f;
   private const float GroguGpuMin = 8f;
   private const float GroguGpuMax = 92f;
   private const float GroguRamPercent = 51.0f;
   private const float GroguRamUsedGb = 16.3f;
   private const float GroguRamTotalGb = 32.0f;
   private const float GroguRamActivityBase = 72f;
   private const float GroguRamActivityAmp = 44f;
   private const int GroguCpuCores = 12;
   private const float GroguGpuVramGb = 24.0f;
   private const int GroguActiveAgents = 1;
   private const int GroguLatencyMs = 9;
   private const float GroguWaveBase = 34f;
   private const float GroguWaveAmplitude = 14f;
   private const float GroguNetLinkGbps = 2.5f;
   private const float GroguNetRxBase = 18f;
   private const float GroguNetRxAmp = 12f;
   private const float GroguNetTxBase = 14f;
   private const float GroguNetTxAmp = 9f;
   private const float GroguSsdTotalGb = 2048f;
   private const float GroguSsdUsedPercent = 47.0f;
   private const float GroguSsdIoBase = 160f;
   private const float GroguSsdIoAmp = 110f;

   private const float LoreCpuBase = 48f;
   private const float LoreCpuPhaseOffset = 3.1f;
   private const float LoreCpuAmplitude = 16f;
   private const float LoreCpuMin = 10f;
   private const float LoreCpuMax = 92f;
   private const float LoreGpuBase = 82f;
   private const float LoreGpuFrequency = 0.4f;
   private const float LoreGpuAmplitude = 11f;
   private const float LoreGpuMin = 20f;
   private const float LoreGpuMax = 97f;
   private const float LoreRamPercent = 72.5f;
   private const float LoreRamUsedGb = 92.8f;
   private const float LoreRamTotalGb = 128.0f;
   private const float LoreRamActivityBase = 190f;
   private const float LoreRamActivityAmp = 110f;
   private const int LoreCpuCores = 24;
   private const float LoreGpuVramGb = 24.0f;
   private const int LoreLatencyMs = 6;
   private const float LoreWaveBase = 71f;
   private const float LoreWaveAmplitude = 12f;
   private const float LoreNetLinkGbps = 10.0f;
   private const float LoreNetRxBase = 88f;
   private const float LoreNetRxAmp = 52f;
   private const float LoreNetTxBase = 96f;
   private const float LoreNetTxAmp = 58f;
   private const float LoreSsdTotalGb = 2048f;
   private const float LoreSsdUsedPercent = 76.8f;
   private const float LoreSsdIoBase = 410f;
   private const float LoreSsdIoAmp = 240f;
   private const float LoreHddTotalGb = 24576f;
   private const float LoreHddUsedPercent = 82.0f;
   private const float LoreHddIoBase = 74f;
   private const float LoreHddIoAmp = 46f;
   private const float DemoIoFreqA = 0.9f;
   private const float DemoIoFreqB = 1.25f;
   private const float DemoIoFreqC = 0.65f;

   private const int PrimaryThreadSubagents = 2;
   private const int SecondaryThreadSubagents = 1;
   private const int OpsEventCount = 18;
   private const int OpsEventSpacingSeconds = 4;
   private const int SparklineSampleCount = 60;
   private const float SparklinePhaseStep = 0.22f;
   private const float SparklineHarmonicFrequency = 0.43f;
   private const float SparklineHarmonicAmplitudeRatio = 0.45f;
   private const float SparklineMinPercent = 4f;
   private const float SparklineMaxPercent = 99f;

   private static readonly (string Verb, string Status, string Project, string Summary)[] s_opsCatalog =
   [
      ("EDIT", "ok", "Vigilia", "windows/src/Vigilia.Windows/MetropolisShaders.cs (+142 -68)"),
      ("EXEC", "running", "Vigilia", "dotnet build Vigilia.slnx -p:Platform=x64 -warnaserror"),
      ("TOOL", "ok", "Vigilia", "read_file: protocol/palettes.json (5 themes verified)"),
      ("AGENT", "running", "Vigilia", "Principal D3D11/HLSL Graphics Pipeline Verifier"),
      ("EDIT", "ok", "Vigilia", "windows/src/Vigilia.Windows/MetropolisD3D11Renderer.cs (4x MSAA + 60% HUD)"),
      ("EXEC", "ok", "FleetWatch", "dotnet test FleetWatch.slnx --no-build (84/84 passed)"),
      ("CHECKPOINT", "ok", "Vigilia", "checkpoint (16 files · zero geometry overlaps)"),
      ("TOOL", "ok", "Vigilia", "t3_environment_links · 5 Tailscale peers synchronized"),
      ("EDIT", "ok", "Vigilia", "windows/src/Vigilia.Core/MetropolisSceneBuilder.cs (3D optical ports)"),
      ("EXEC", "ok", "Vigilia", "cargo clippy --all-targets -- -D warnings"),
      ("EDIT", "ok", "Vigilia", "daemon/src/server.rs · SSE heartbeat & backpressure guard"),
      ("TOOL", "ok", "LiteLLM", "probe_models: qwen3.8-27b-instruct healthy (142 tok/s)"),
      ("AGENT", "ok", "Vigilia", "Metal .saver bundle verifier on Dark Horse"),
      ("EXEC", "ok", "Vigilia", "cargo test --workspace (fuzz_corpus + scrubber 41/41)"),
      ("EDIT", "ok", "Vigilia", "windows/src/Vigilia.Core/MetropolisCamera.cs (near=2.5, wide splines)"),
      ("TOOL", "ok", "Vigilia", "validate_shaders: 15/15 HLSL SM5.0 shaders compiled cleanly"),
      ("EDIT", "ok", "FleetWatch", "src/FleetWatch.Daemon/Collectors/TailscaleMeshProbe.cs"),
      ("EXEC", "ok", "Vigilia", "Vigilia.exe --demo --capture d3d11-v2-ultrawide.png --width 2560"),
   ];

   /// <summary>
   /// Generates a synthetic fleet telemetry snapshot for the given simulation tick.
   /// </summary>
   /// <param name="tick">Monotonic simulation tick index.</param>
   /// <param name="redacted">Whether to apply redaction before returning the snapshot.</param>
   /// <returns>A populated demo <see cref="VigiliaSnapshot"/>.</returns>
   public static VigiliaSnapshot Generate(long tick, bool redacted = false)
   {
      string now = DateTimeOffset.UtcNow.ToString("O", CultureInfo.InvariantCulture);
      float phase = tick * PhaseStepPerTick;

      var snapshot = new VigiliaSnapshot
      {
         SchemaVersion = VigiliaSnapshot.CurrentSchemaVersion,
         GeneratedAt = now,
         Mode = "active_ops",
         Redacted = false,
         Demo = true,
         LocalNode = BuildLocalNode(tick, phase, now),
         Peers = BuildPeers(tick, phase, now),
         Mission = BuildMission(tick, now),
         OpsStream = BuildOps(tick, now),
      };

      return redacted ? snapshot.WithRedaction() : snapshot;
   }

   /// <summary>
   /// Synthesizes telemetry for the local workstation host at the given phase.
   /// </summary>
   /// <param name="tick">Current simulation tick.</param>
   /// <param name="phase">Current waveform phase in radians.</param>
   /// <param name="now">Formatted ISO-8601 UTC timestamp.</param>
   /// <returns>A synthetic local <see cref="NodeTelemetry"/> record.</returns>
   private static NodeTelemetry BuildLocalNode(long tick, float phase, string now)
   {
      float localCpu = Math.Clamp(
         LocalCpuBase + (MathF.Sin(phase) * LocalCpuSinAmplitude) + (MathF.Cos(phase * LocalCpuCosFrequency) * LocalCpuCosAmplitude),
         LocalCpuMin,
         LocalCpuMax);
      float localGpu = Math.Clamp(
         LocalGpuBase + (MathF.Cos(phase * LocalGpuCosFrequency) * LocalGpuCosAmplitude),
         LocalGpuMin,
         LocalGpuMax);
      return new NodeTelemetry
      {
         Id = "local",
         Label = "WORKSTATION",
         TailscaleIp = "100.64.0.10",
         Os = "windows",
         IsLocal = true,
         Source = "local",
         Status = "online",
         CpuPercent = Round1(localCpu),
         RamPercent = LocalRamPercent,
         RamUsedGb = LocalRamUsedGb,
         RamTotalGb = LocalRamTotalGb,
         RamActivityMbps = Round1(MathF.Max(0f, LocalRamActivityBase + (MathF.Sin(phase * DemoIoFreqC) * LocalRamActivityAmp))),
         CpuCores = LocalCpuCores,
         GpuPercent = Round1(localGpu),
         GpuVramGb = LocalGpuVramGb,
         NetRxMbps = Round1(MathF.Max(0f, LocalNetRxBase + (MathF.Sin(phase * DemoIoFreqA) * LocalNetRxAmp))),
         NetTxMbps = Round1(MathF.Max(0f, LocalNetTxBase + (MathF.Cos(phase * DemoIoFreqB) * LocalNetTxAmp))),
         NetLinkGbps = LocalNetLinkGbps,
         SsdTotalGb = LocalSsdTotalGb,
         SsdUsedPercent = LocalSsdUsedPercent,
         SsdIoMbps = Round1(MathF.Max(0f, LocalSsdIoBase + (MathF.Sin(phase * DemoIoFreqB) * LocalSsdIoAmp))),
         HddTotalGb = LocalHddTotalGb,
         HddUsedPercent = LocalHddUsedPercent,
         HddIoMbps = Round1(MathF.Max(0f, LocalHddIoBase + (MathF.Cos(phase * DemoIoFreqC) * LocalHddIoAmp))),
         ActiveAgents = LocalActiveAgents,
         LatencyMs = 0,
         Sparkline = BuildWave(tick, LocalWaveBase, LocalWaveAmplitude, 0f),
         Warning = localCpu >= HighCpuWarningThreshold ? "HIGH CPU LOAD" : null,
         Headline = "ACTIVE · Vigilia (main) · 3 agents · D3D11 Metropolis + Rust SSE",
         ActiveProject = "Vigilia",
         LastSeenAt = now,
      };
   }

   /// <summary>
   /// Synthesizes telemetry for the demo fleet of remote peers.
   /// </summary>
   /// <param name="tick">Current simulation tick.</param>
   /// <param name="phase">Current waveform phase in radians.</param>
   /// <param name="now">Formatted ISO-8601 UTC timestamp.</param>
   /// <returns>An array of synthetic peer <see cref="NodeTelemetry"/> records.</returns>
   private static NodeTelemetry[] BuildPeers(long tick, float phase, string now) =>
   [
      BuildDarkHorsePeer(tick, phase, now),
      BuildGroguPeer(tick, phase, now),
      BuildLorePeer(tick, phase, now),
      new NodeTelemetry
      {
         Id = "peer-darth",
         Label = "Darth",
         Os = "macos",
         Source = "t3_linked",
         Status = "t3_linked_no_telemetry",
         Headline = "T3-LINKED · NO TELEMETRY",
         LastSeenAt = "2026-12-08T18:10:00Z",
      },
   ];

   /// <summary>
   /// Synthesizes telemetry for the Dark Horse macOS compute peer.
   /// </summary>
   private static NodeTelemetry BuildDarkHorsePeer(long tick, float phase, string now)
   {
      float cpu = Math.Clamp(DarkHorseCpuBase + (MathF.Sin(phase + DarkHorseCpuPhaseOffset) * DarkHorseCpuAmplitude), DarkHorseCpuMin, DarkHorseCpuMax);
      float gpu = Math.Clamp(DarkHorseGpuBase + (MathF.Sin(phase * DarkHorseGpuFrequency) * DarkHorseGpuAmplitude), DarkHorseGpuMin, DarkHorseGpuMax);
      return BuildPeer(
         "peer-dark-horse",
         "Dark Horse",
         "100.83.9.85",
         "macos",
         "t3_linked",
         tick,
         cpu,
         gpu,
         DarkHorseRamPercent,
         DarkHorseRamUsedGb,
         DarkHorseRamTotalGb,
         DarkHorseCpuCores,
         DarkHorseGpuVramGb,
         DarkHorseActiveAgents,
         DarkHorseLatencyMs,
         DarkHorseWaveBase,
         DarkHorseWaveAmplitude,
         DarkHorseCpuPhaseOffset,
         "ACTIVE · Vigilia/macos · Compiling Metal shader pipelines",
         "Vigilia",
         now) with
      {
         NetRxMbps = Round1(MathF.Max(0f, DarkHorseNetRxBase + (MathF.Sin((phase * DemoIoFreqA) + DarkHorseCpuPhaseOffset) * DarkHorseNetRxAmp))),
         NetTxMbps = Round1(MathF.Max(0f, DarkHorseNetTxBase + (MathF.Cos((phase * DemoIoFreqB) + DarkHorseCpuPhaseOffset) * DarkHorseNetTxAmp))),
         NetLinkGbps = DarkHorseNetLinkGbps,
         RamActivityMbps = Round1(MathF.Max(0f, DarkHorseRamActivityBase + (MathF.Cos((phase * DemoIoFreqC) + DarkHorseCpuPhaseOffset) * DarkHorseRamActivityAmp))),
         SsdTotalGb = DarkHorseSsdTotalGb,
         SsdUsedPercent = DarkHorseSsdUsedPercent,
         SsdIoMbps = Round1(MathF.Max(0f, DarkHorseSsdIoBase + (MathF.Sin((phase * DemoIoFreqB) + DarkHorseCpuPhaseOffset) * DarkHorseSsdIoAmp))),
      };
   }

   /// <summary>
   /// Synthesizes telemetry for the Grogu macOS inference peer.
   /// </summary>
   private static NodeTelemetry BuildGroguPeer(long tick, float phase, string now)
   {
      float cpu = Math.Clamp(GroguCpuBase + (MathF.Cos(phase + GroguCpuPhaseOffset) * GroguCpuAmplitude), GroguCpuMin, GroguCpuMax);
      float gpu = Math.Clamp(GroguGpuBase + (MathF.Sin((phase * GroguGpuFrequency) + 1f) * GroguGpuAmplitude), GroguGpuMin, GroguGpuMax);
      return BuildPeer(
         "peer-grogu",
         "Grogu",
         "100.76.27.27",
         "macos",
         "t3_linked",
         tick,
         cpu,
         gpu,
         GroguRamPercent,
         GroguRamUsedGb,
         GroguRamTotalGb,
         GroguCpuCores,
         GroguGpuVramGb,
         GroguActiveAgents,
         GroguLatencyMs,
         GroguWaveBase,
         GroguWaveAmplitude,
         GroguCpuPhaseOffset,
         "ACTIVE · FleetWatch · Running local Qwen3.8 inference",
         "FleetWatch",
         now) with
      {
         NetRxMbps = Round1(MathF.Max(0f, GroguNetRxBase + (MathF.Cos((phase * DemoIoFreqA) + GroguCpuPhaseOffset) * GroguNetRxAmp))),
         NetTxMbps = Round1(MathF.Max(0f, GroguNetTxBase + (MathF.Sin((phase * DemoIoFreqB) + GroguCpuPhaseOffset) * GroguNetTxAmp))),
         NetLinkGbps = GroguNetLinkGbps,
         RamActivityMbps = Round1(MathF.Max(0f, GroguRamActivityBase + (MathF.Sin((phase * DemoIoFreqC) + GroguCpuPhaseOffset) * GroguRamActivityAmp))),
         SsdTotalGb = GroguSsdTotalGb,
         SsdUsedPercent = GroguSsdUsedPercent,
         SsdIoMbps = Round1(MathF.Max(0f, GroguSsdIoBase + (MathF.Cos((phase * DemoIoFreqB) + GroguCpuPhaseOffset) * GroguSsdIoAmp))),
      };
   }

   /// <summary>
   /// Synthesizes telemetry for the Lore Linux inference gateway peer.
   /// </summary>
   private static NodeTelemetry BuildLorePeer(long tick, float phase, string now)
   {
      float cpu = Math.Clamp(LoreCpuBase + (MathF.Sin(phase + LoreCpuPhaseOffset) * LoreCpuAmplitude), LoreCpuMin, LoreCpuMax);
      float gpu = Math.Clamp(LoreGpuBase + (MathF.Cos(phase * LoreGpuFrequency) * LoreGpuAmplitude), LoreGpuMin, LoreGpuMax);
      return BuildPeer(
         "peer-lore",
         "Lore",
         "100.110.181.33",
         "linux",
         "manual",
         tick,
         cpu,
         gpu,
         LoreRamPercent,
         LoreRamUsedGb,
         LoreRamTotalGb,
         LoreCpuCores,
         LoreGpuVramGb,
         0,
         LoreLatencyMs,
         LoreWaveBase,
         LoreWaveAmplitude,
         LoreCpuPhaseOffset,
         "INFERENCE · LiteLLM Gateway serving Qwen3.8-27B",
         "LiteLLM",
         now) with
      {
         NetRxMbps = Round1(MathF.Max(0f, LoreNetRxBase + (MathF.Sin((phase * DemoIoFreqA) + LoreCpuPhaseOffset) * LoreNetRxAmp))),
         NetTxMbps = Round1(MathF.Max(0f, LoreNetTxBase + (MathF.Cos((phase * DemoIoFreqB) + LoreCpuPhaseOffset) * LoreNetTxAmp))),
         NetLinkGbps = LoreNetLinkGbps,
         RamActivityMbps = Round1(MathF.Max(0f, LoreRamActivityBase + (MathF.Cos((phase * DemoIoFreqC) + LoreCpuPhaseOffset) * LoreRamActivityAmp))),
         SsdTotalGb = LoreSsdTotalGb,
         SsdUsedPercent = LoreSsdUsedPercent,
         SsdIoMbps = Round1(MathF.Max(0f, LoreSsdIoBase + (MathF.Sin((phase * DemoIoFreqB) + LoreCpuPhaseOffset) * LoreSsdIoAmp))),
         HddTotalGb = LoreHddTotalGb,
         HddUsedPercent = LoreHddUsedPercent,
         HddIoMbps = Round1(MathF.Max(0f, LoreHddIoBase + (MathF.Cos((phase * DemoIoFreqC) + LoreCpuPhaseOffset) * LoreHddIoAmp))),
      };
   }

   /// <summary>
   /// Constructs an online remote peer telemetry record with a synthetic sparkline history.
   /// </summary>
   private static NodeTelemetry BuildPeer(
      string id,
      string label,
      string ip,
      string os,
      string source,
      long tick,
      float cpu,
      float gpu,
      float ramPct,
      float ramUsed,
      float ramTotal,
      int cpuCores,
      float gpuVramGb,
      int agents,
      int latency,
      float waveBase,
      float waveAmp,
      float waveOffset,
      string headline,
      string project,
      string now)
   {
      return new NodeTelemetry
      {
         Id = id,
         Label = label,
         TailscaleIp = ip,
         Os = os,
         Source = source,
         Status = "online",
         CpuPercent = Round1(cpu),
         RamPercent = ramPct,
         RamUsedGb = ramUsed,
         RamTotalGb = ramTotal,
         CpuCores = cpuCores,
         GpuPercent = Round1(gpu),
         GpuVramGb = gpuVramGb,
         ActiveAgents = agents,
         LatencyMs = latency,
         Sparkline = BuildWave(tick, waveBase, waveAmp, waveOffset),
         Warning = gpu >= HighGpuWarningThreshold ? "HIGH GPU LOAD" : null,
         Headline = headline,
         ActiveProject = project,
         LastSeenAt = now,
      };
   }

   /// <summary>
   /// Builds the synthetic mission spotlight containing active demo threads and staggered completed tasks
   /// that showcase organic emergence, active scaling, weathering, erosion, and tilted submersion.
   /// </summary>
   /// <param name="tick">Current monotonic demo simulation tick.</param>
   /// <param name="now">Formatted ISO-8601 UTC timestamp.</param>
   /// <returns>A populated <see cref="MissionSpotlight"/>.</returns>
   private static MissionSpotlight BuildMission(long tick, string now)
   {
      DateTimeOffset utcNow = DateTimeOffset.UtcNow;
      return new MissionSpotlight
      {
         Headline = "Vigilia D3D11 Metropolis 4x MSAA + Live Tailscale Fleet Telemetry",
         HeadlineSource = "llm",
         IdleSeconds = 0,
         ActiveThreads = BuildDemoActiveThreads(tick, now),
         RecentCompleted = BuildDemoRecentCompleted(utcNow),
      };
   }

   /// <summary>
   /// Builds rotating active demo threads that demonstrate organic satellite birth, subagent height gliding, and cycling.
   /// </summary>
   private static List<ThreadSummary> BuildDemoActiveThreads(long tick, string now)
   {
      int cycleTick = (int)(Math.Abs(tick) % 200);
      int rotatingSubagents = (cycleTick / 32) % 3;
      var activeThreads = new List<ThreadSummary>(4)
      {
         CreateDemoThread("demo-t1", "Implement 4x MSAA PBR Glass & 3D Optical Docking Ports", "Vigilia", "main", "antigravity", "gemini-4-neon", PrimaryThreadSubagents, now),
         CreateDemoThread("demo-t2", "Verify Metal .saver shader bundle & SSE stream on Dark Horse", "Vigilia", "main", "claudeAgent", "claude-opus", SecondaryThreadSubagents + (rotatingSubagents > 0 ? 1 : 0), now),
      };

      if(cycleTick < 115)
      {
         activeThreads.Add(CreateDemoThread("demo-t3", "Tailscale mesh telemetry collector & latency histogram", "FleetWatch", "feat/mesh", "codex", "gpt-5.3-codex", rotatingSubagents, now));
      }

      if(cycleTick >= 60 && cycleTick < 165)
      {
         activeThreads.Add(CreateDemoThread("demo-t4", "Ocean Gerstner GGX glint & atmospheric mist pass", "Vigilia", "feat/realism", "antigravity", "gemini-4-neon", 1, now));
      }

      return activeThreads;
   }

   /// <summary>
   /// Creates a single running demo thread summary.
   /// </summary>
   private static ThreadSummary CreateDemoThread(
      string id,
      string title,
      string project,
      string branch,
      string provider,
      string model,
      int activeSubagents,
      string now)
   {
      return new ThreadSummary
      {
         ThreadId = id,
         Title = title,
         Project = project,
         Branch = branch,
         Status = "running",
         Provider = provider,
         Model = model,
         ActiveSubagents = activeSubagents,
         UpdatedAt = now,
      };
   }

   /// <summary>
   /// Builds staggered recently completed demo tasks to showcase power-down, salt weathering, and tilted submersion.
   /// </summary>
   private static List<CompletedTask> BuildDemoRecentCompleted(DateTimeOffset utcNow)
   {
      return
      [
         new CompletedTask
         {
            ThreadId = "demo-done-1",
            Title = "Finalize protocol/snapshot.v1.schema.json",
            Project = "Vigilia",
            CompletedAt = utcNow.AddSeconds(-8).ToString("O", CultureInfo.InvariantCulture),
         },
         new CompletedTask
         {
            ThreadId = "demo-done-2",
            Title = "Always-on secret scrubber & fuzz corpus",
            Project = "Vigilia",
            CompletedAt = utcNow.AddSeconds(-48).ToString("O", CultureInfo.InvariantCulture),
         },
         new CompletedTask
         {
            ThreadId = "demo-done-3",
            Title = "Tailscale label-to-IP peer resolver",
            Project = "FleetWatch",
            CompletedAt = utcNow.AddSeconds(-95).ToString("O", CultureInfo.InvariantCulture),
         },
      ];
   }

   /// <summary>
   /// Generates a rotating window of synthetic operations stream events for the current tick.
   /// </summary>
   /// <param name="tick">Current simulation tick.</param>
   /// <param name="now">Formatted ISO-8601 UTC timestamp for the newest event.</param>
   /// <returns>A list of synthetic <see cref="OpsEvent"/> entries.</returns>
   private static List<OpsEvent> BuildOps(long tick, string now)
   {
      DateTimeOffset baseTime = DateTimeOffset.UtcNow;
      var ops = new List<OpsEvent>(OpsEventCount);
      for(int offset = 0; offset < OpsEventCount; offset++)
      {
         int idx = (int)((Math.Abs(tick) + offset) % s_opsCatalog.Length);
         (string verb, string status, string proj, string summary) = s_opsCatalog[idx];
         string evTime = offset == 0
            ? now
            : baseTime.AddSeconds(-(offset * OpsEventSpacingSeconds)).ToString("O", CultureInfo.InvariantCulture);
         ops.Add(new OpsEvent
         {
            Id = string.Format(CultureInfo.InvariantCulture, "demo-{0}-{1}", tick, offset),
            Timestamp = evTime,
            Verb = verb,
            Status = offset == 0 ? "running" : status,
            Project = proj,
            Summary = summary,
         });
      }

      return ops;
   }

   /// <summary>
   /// Generates a 60-sample composite sinusoidal sparkline history ending at the specified tick.
   /// </summary>
   /// <param name="tick">Current simulation tick.</param>
   /// <param name="baseVal">Baseline percentage around which the sparkline oscillates.</param>
   /// <param name="amp">Primary oscillation amplitude.</param>
   /// <param name="offset">Phase offset in radians.</param>
   /// <returns>An array of 60 clamped utilization samples.</returns>
   private static float[] BuildWave(long tick, float baseVal, float amp, float offset)
   {
      float[] arr = new float[SparklineSampleCount];
      for(int i = 0; i < SparklineSampleCount; i++)
      {
         float x = ((tick - (SparklineSampleCount - i)) * SparklinePhaseStep) + offset;
         float v = baseVal
            + (MathF.Sin(x) * amp)
            + (MathF.Cos(x * SparklineHarmonicFrequency) * (amp * SparklineHarmonicAmplitudeRatio));
         arr[i] = Round1(Math.Clamp(v, SparklineMinPercent, SparklineMaxPercent));
      }

      return arr;
   }

   /// <summary>
   /// Rounds a floating-point metric value to a single decimal place.
   /// </summary>
   /// <param name="v">Value to round.</param>
   /// <returns>The value rounded to tenths.</returns>
   private static float Round1(float v) => MathF.Round(v * SingleDecimalScale) / SingleDecimalScale;
}

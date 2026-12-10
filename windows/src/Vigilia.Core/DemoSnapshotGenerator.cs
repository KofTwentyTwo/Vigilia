using System.Globalization;

namespace Vigilia.Core;

public static class DemoSnapshotGenerator
{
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

   public static VigiliaSnapshot Generate(long tick, bool redacted = false)
   {
      string now = DateTimeOffset.UtcNow.ToString("O", CultureInfo.InvariantCulture);
      float phase = tick * 0.25f;

      var snapshot = new VigiliaSnapshot
      {
         SchemaVersion = 1,
         GeneratedAt = now,
         Mode = "active_ops",
         Redacted = false,
         Demo = true,
         LocalNode = BuildLocalNode(tick, phase, now),
         Peers = BuildPeers(tick, phase, now),
         Mission = BuildMission(now),
         OpsStream = BuildOps(tick, now),
      };

      return redacted ? snapshot.WithRedaction() : snapshot;
   }

   private static NodeTelemetry BuildLocalNode(long tick, float phase, string now)
   {
      float localCpu = Math.Clamp(38f + (MathF.Sin(phase) * 18f) + (MathF.Cos(phase * 0.37f) * 9f), 8f, 96f);
      float localGpu = Math.Clamp(52f + (MathF.Cos(phase * 0.7f) * 22f), 10f, 94f);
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
         RamPercent = 61.4f,
         RamUsedGb = 39.3f,
         RamTotalGb = 64.0f,
         CpuCores = 16,
         GpuPercent = Round1(localGpu),
         GpuVramGb = 16.0f,
         ActiveAgents = 3,
         LatencyMs = 0,
         Sparkline = BuildWave(tick, 44f, 18f, 0f),
         Warning = localCpu >= 85f ? "HIGH CPU LOAD" : null,
         Headline = "ACTIVE · Vigilia (main) · 3 agents · D3D11 Metropolis + Rust SSE",
         ActiveProject = "Vigilia",
         LastSeenAt = now,
      };
   }

   private static NodeTelemetry[] BuildPeers(long tick, float phase, string now) =>
   [
      BuildPeer("peer-dark-horse", "Dark Horse", "100.83.9.85", "macos", "t3_linked", tick, Math.Clamp(64f + (MathF.Sin(phase + 1.1f) * 21f), 12f, 95f), Math.Clamp(78f + (MathF.Sin(phase * 0.5f) * 16f), 15f, 98f), 68.2f, 87.3f, 128.0f, 32, 96.0f, 2, 12, 68f, 17f, 1.1f, "ACTIVE · Vigilia/macos · Compiling Metal shader pipelines", "Vigilia", now),
      BuildPeer("peer-grogu", "Grogu", "100.76.27.27", "macos", "t3_linked", tick, Math.Clamp(29f + (MathF.Cos(phase + 2.3f) * 14f), 5f, 88f), Math.Clamp(44f + (MathF.Sin((phase * 0.8f) + 1f) * 20f), 8f, 92f), 51.0f, 16.3f, 32.0f, 12, 24.0f, 1, 9, 34f, 14f, 2.3f, "ACTIVE · FleetWatch · Running local Qwen3.8 inference", "FleetWatch", now),
      BuildPeer("peer-lore", "Lore", "100.110.181.33", "linux", "manual", tick, Math.Clamp(48f + (MathF.Sin(phase + 3.1f) * 16f), 10f, 92f), Math.Clamp(82f + (MathF.Cos(phase * 0.4f) * 11f), 20f, 97f), 72.5f, 92.8f, 128.0f, 24, 24.0f, 0, 6, 71f, 12f, 3.1f, "INFERENCE · LiteLLM Gateway serving Qwen3.8-27B", "LiteLLM", now),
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
         Warning = gpu >= 86f ? "HIGH GPU LOAD" : null,
         Headline = headline,
         ActiveProject = project,
         LastSeenAt = now,
      };
   }

   private static MissionSpotlight BuildMission(string now)
   {
      return new MissionSpotlight
      {
         Headline = "Vigilia D3D11 Metropolis 4x MSAA + Live Tailscale Fleet Telemetry",
         HeadlineSource = "llm",
         IdleSeconds = 0,
         ActiveThreads =
         [
            new ThreadSummary
            {
               ThreadId = "demo-t1",
               Title = "Implement 4x MSAA PBR Glass & 3D Optical Docking Ports",
               Project = "Vigilia",
               Branch = "main",
               Status = "running",
               Provider = "antigravity",
               Model = "gemini-4-neon",
               ActiveSubagents = 2,
               UpdatedAt = now,
            },
            new ThreadSummary
            {
               ThreadId = "demo-t2",
               Title = "Verify Metal .saver shader bundle & SSE stream on Dark Horse",
               Project = "Vigilia",
               Branch = "main",
               Status = "running",
               Provider = "claudeAgent",
               Model = "claude-opus",
               ActiveSubagents = 1,
               UpdatedAt = now,
            },
            new ThreadSummary
            {
               ThreadId = "demo-t3",
               Title = "Tailscale mesh telemetry collector & latency histogram",
               Project = "FleetWatch",
               Branch = "feat/mesh",
               Status = "running",
               Provider = "codex",
               Model = "gpt-5.3-codex",
               ActiveSubagents = 0,
               UpdatedAt = now,
            },
         ],
         RecentCompleted =
         [
            new CompletedTask { Title = "Finalize protocol/snapshot.v1.schema.json", Project = "Vigilia", CompletedAt = now },
            new CompletedTask { Title = "Always-on secret scrubber & fuzz corpus", Project = "Vigilia", CompletedAt = now },
            new CompletedTask { Title = "Tailscale label-to-IP peer resolver", Project = "Vigilia", CompletedAt = now },
         ],
      };
   }

   private static List<OpsEvent> BuildOps(long tick, string now)
   {
      DateTimeOffset baseTime = DateTimeOffset.UtcNow;
      var ops = new List<OpsEvent>(18);
      for(int offset = 0; offset < 18; offset++)
      {
         int idx = (int)((Math.Abs(tick) + offset) % s_opsCatalog.Length);
         (string verb, string status, string proj, string summary) = s_opsCatalog[idx];
         string evTime = offset == 0 ? now : baseTime.AddSeconds(-(offset * 4)).ToString("O", CultureInfo.InvariantCulture);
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

   private static float[] BuildWave(long tick, float baseVal, float amp, float offset)
   {
      float[] arr = new float[60];
      for(int i = 0; i < 60; i++)
      {
         float x = ((tick - (60 - i)) * 0.22f) + offset;
         float v = baseVal + (MathF.Sin(x) * amp) + (MathF.Cos(x * 0.43f) * (amp * 0.45f));
         arr[i] = Round1(Math.Clamp(v, 4f, 99f));
      }

      return arr;
   }

   private static float Round1(float v) => MathF.Round(v * 10f) / 10f;
}

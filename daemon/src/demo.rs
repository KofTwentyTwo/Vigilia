//! Deterministic synthetic fleet telemetry generator for `--demo` mode.

use chrono::Utc;

use crate::protocol::{
   CompletedTask, DisplayMode, HeadlineSource, HostOs, MAX_SPARKLINE_POINTS, MissionSpotlight, NodeSource, NodeStatus, NodeTelemetry, OpsEvent, OpsStatus, OpsVerb, SCHEMA_VERSION, ThreadSummary,
   VigiliaSnapshot, composite_load, current_host_os,
};

/// Radians advanced per animation tick for synthetic utilization waves.
const PHASE_STEP_RADIANS: f32 = 0.25;

/// Decimal rounding multiplier for formatting percentages to one decimal place.
const TENTHS_ROUNDING_SCALE: f32 = 10.0;

/// Number of ops stream entries generated per demo snapshot.
const DEMO_OPS_STREAM_LEN: usize = 14;

/// Local workstation synthetic CPU baseline percentage.
const LOCAL_CPU_BASE_PERCENT: f32 = 38.0;
/// Local workstation synthetic CPU primary wave amplitude.
const LOCAL_CPU_PRIMARY_AMP: f32 = 18.0;
/// Local workstation synthetic CPU secondary harmonic frequency multiplier.
const LOCAL_CPU_HARMONIC_FREQ: f32 = 0.37;
/// Local workstation synthetic CPU secondary harmonic wave amplitude.
const LOCAL_CPU_HARMONIC_AMP: f32 = 9.0;
/// Local workstation synthetic CPU minimum clamp percentage.
const LOCAL_CPU_MIN_PERCENT: f32 = 8.0;
/// Local workstation synthetic CPU maximum clamp percentage.
const LOCAL_CPU_MAX_PERCENT: f32 = 96.0;
/// Local workstation synthetic GPU baseline percentage.
const LOCAL_GPU_BASE_PERCENT: f32 = 52.0;
/// Local workstation synthetic GPU wave frequency multiplier.
const LOCAL_GPU_FREQ: f32 = 0.7;
/// Local workstation synthetic GPU wave amplitude.
const LOCAL_GPU_AMP: f32 = 22.0;
/// Local workstation synthetic GPU minimum clamp percentage.
const LOCAL_GPU_MIN_PERCENT: f32 = 10.0;
/// Local workstation synthetic GPU maximum clamp percentage.
const LOCAL_GPU_MAX_PERCENT: f32 = 94.0;
/// Local workstation synthetic RAM utilization percentage.
const LOCAL_RAM_PERCENT: f32 = 61.4;
/// Local workstation synthetic used RAM in GiB.
const LOCAL_RAM_USED_GB: f32 = 39.3;
/// Local workstation synthetic total RAM in GiB.
const LOCAL_RAM_TOTAL_GB: f32 = 64.0;
/// Local workstation synthetic logical CPU core count.
const LOCAL_CPU_CORES: u32 = 16;
/// Local workstation synthetic GPU VRAM in GiB.
const LOCAL_GPU_VRAM_GB: f32 = 16.0;
/// Local workstation synthetic active agent count.
const LOCAL_ACTIVE_AGENTS: u32 = 3;
/// Local workstation CPU warning badge threshold percentage.
const LOCAL_CPU_WARNING_PERCENT: f32 = 85.0;
/// Local workstation synthetic sparkline baseline percentage.
const LOCAL_SPARKLINE_BASE: f32 = 44.0;
/// Local workstation synthetic sparkline amplitude.
const LOCAL_SPARKLINE_AMP: f32 = 18.0;

/// Dark Horse peer phase offset in radians.
const DARK_HORSE_PHASE_OFFSET: f32 = 1.1;
/// Dark Horse synthetic CPU baseline percentage.
const DARK_HORSE_CPU_BASE_PERCENT: f32 = 64.0;
/// Dark Horse synthetic CPU wave amplitude.
const DARK_HORSE_CPU_AMP: f32 = 21.0;
/// Dark Horse synthetic CPU minimum clamp percentage.
const DARK_HORSE_CPU_MIN_PERCENT: f32 = 12.0;
/// Dark Horse synthetic CPU maximum clamp percentage.
const DARK_HORSE_CPU_MAX_PERCENT: f32 = 95.0;
/// Dark Horse synthetic GPU baseline percentage.
const DARK_HORSE_GPU_BASE_PERCENT: f32 = 74.0;
/// Dark Horse synthetic GPU wave frequency multiplier.
const DARK_HORSE_GPU_FREQ: f32 = 0.5;
/// Dark Horse synthetic GPU wave amplitude.
const DARK_HORSE_GPU_AMP: f32 = 18.0;
/// Dark Horse synthetic GPU minimum clamp percentage.
const DARK_HORSE_GPU_MIN_PERCENT: f32 = 15.0;
/// Dark Horse synthetic GPU maximum clamp percentage.
const DARK_HORSE_GPU_MAX_PERCENT: f32 = 98.0;
/// Dark Horse synthetic RAM utilization percentage.
const DARK_HORSE_RAM_PERCENT: f32 = 68.2;
/// Dark Horse synthetic used RAM in GiB.
const DARK_HORSE_RAM_USED_GB: f32 = 87.3;
/// Dark Horse synthetic total RAM in GiB.
const DARK_HORSE_RAM_TOTAL_GB: f32 = 128.0;
/// Dark Horse synthetic logical CPU core count.
const DARK_HORSE_CPU_CORES: u32 = 32;
/// Dark Horse synthetic GPU VRAM in GiB.
const DARK_HORSE_GPU_VRAM_GB: f32 = 96.0;
/// Dark Horse synthetic active agent count.
const DARK_HORSE_ACTIVE_AGENTS: u32 = 2;
/// Dark Horse synthetic peer poll latency in milliseconds.
const DARK_HORSE_LATENCY_MS: u32 = 12;
/// Dark Horse GPU warning badge threshold percentage.
const DARK_HORSE_GPU_WARNING_PERCENT: f32 = 86.0;
/// Dark Horse synthetic sparkline baseline percentage.
const DARK_HORSE_SPARKLINE_BASE: f32 = 68.0;
/// Dark Horse synthetic sparkline amplitude.
const DARK_HORSE_SPARKLINE_AMP: f32 = 17.0;

/// Grogu peer phase offset in radians.
const GROGU_PHASE_OFFSET: f32 = 2.3;
/// Grogu synthetic CPU baseline percentage.
const GROGU_CPU_BASE_PERCENT: f32 = 29.0;
/// Grogu synthetic CPU wave amplitude.
const GROGU_CPU_AMP: f32 = 14.0;
/// Grogu synthetic CPU minimum clamp percentage.
const GROGU_CPU_MIN_PERCENT: f32 = 5.0;
/// Grogu synthetic CPU maximum clamp percentage.
const GROGU_CPU_MAX_PERCENT: f32 = 88.0;
/// Grogu synthetic GPU baseline percentage.
const GROGU_GPU_BASE_PERCENT: f32 = 44.0;
/// Grogu synthetic GPU wave frequency multiplier.
const GROGU_GPU_FREQ: f32 = 0.8;
/// Grogu synthetic GPU phase offset in radians.
const GROGU_GPU_PHASE_OFFSET: f32 = 1.0;
/// Grogu synthetic GPU wave amplitude.
const GROGU_GPU_AMP: f32 = 20.0;
/// Grogu synthetic GPU minimum clamp percentage.
const GROGU_GPU_MIN_PERCENT: f32 = 8.0;
/// Grogu synthetic GPU maximum clamp percentage.
const GROGU_GPU_MAX_PERCENT: f32 = 92.0;
/// Grogu synthetic RAM utilization percentage.
const GROGU_RAM_PERCENT: f32 = 51.0;
/// Grogu synthetic used RAM in GiB.
const GROGU_RAM_USED_GB: f32 = 32.6;
/// Grogu synthetic total RAM in GiB.
const GROGU_RAM_TOTAL_GB: f32 = 64.0;
/// Grogu synthetic logical CPU core count.
const GROGU_CPU_CORES: u32 = 12;
/// Grogu synthetic GPU VRAM in GiB.
const GROGU_GPU_VRAM_GB: f32 = 24.0;
/// Grogu synthetic active agent count.
const GROGU_ACTIVE_AGENTS: u32 = 1;
/// Grogu synthetic peer poll latency in milliseconds.
const GROGU_LATENCY_MS: u32 = 9;
/// Grogu synthetic sparkline baseline percentage.
const GROGU_SPARKLINE_BASE: f32 = 34.0;
/// Grogu synthetic sparkline amplitude.
const GROGU_SPARKLINE_AMP: f32 = 14.0;

/// Lore peer phase offset in radians.
const LORE_PHASE_OFFSET: f32 = 3.1;
/// Lore synthetic CPU baseline percentage.
const LORE_CPU_BASE_PERCENT: f32 = 48.0;
/// Lore synthetic CPU wave amplitude.
const LORE_CPU_AMP: f32 = 16.0;
/// Lore synthetic CPU minimum clamp percentage.
const LORE_CPU_MIN_PERCENT: f32 = 10.0;
/// Lore synthetic CPU maximum clamp percentage.
const LORE_CPU_MAX_PERCENT: f32 = 92.0;
/// Lore synthetic GPU baseline percentage.
const LORE_GPU_BASE_PERCENT: f32 = 82.0;
/// Lore synthetic GPU wave frequency multiplier.
const LORE_GPU_FREQ: f32 = 0.4;
/// Lore synthetic GPU wave amplitude.
const LORE_GPU_AMP: f32 = 11.0;
/// Lore synthetic GPU minimum clamp percentage.
const LORE_GPU_MIN_PERCENT: f32 = 20.0;
/// Lore synthetic GPU maximum clamp percentage.
const LORE_GPU_MAX_PERCENT: f32 = 97.0;
/// Lore synthetic RAM utilization percentage.
const LORE_RAM_PERCENT: f32 = 72.5;
/// Lore synthetic used RAM in GiB.
const LORE_RAM_USED_GB: f32 = 92.8;
/// Lore synthetic total RAM in GiB.
const LORE_RAM_TOTAL_GB: f32 = 128.0;
/// Lore synthetic logical CPU core count.
const LORE_CPU_CORES: u32 = 24;
/// Lore synthetic GPU VRAM in GiB.
const LORE_GPU_VRAM_GB: f32 = 24.0;
/// Lore synthetic peer poll latency in milliseconds.
const LORE_LATENCY_MS: u32 = 6;
/// Lore GPU warning badge threshold percentage.
const LORE_GPU_WARNING_PERCENT: f32 = 88.0;
/// Lore synthetic sparkline baseline percentage.
const LORE_SPARKLINE_BASE: f32 = 71.0;
/// Lore synthetic sparkline amplitude.
const LORE_SPARKLINE_AMP: f32 = 12.0;

/// Active subagent count for the primary synthetic demo thread.
const DEMO_PRIMARY_THREAD_SUBAGENTS: u32 = 2;
/// Active subagent count for the secondary synthetic demo thread.
const DEMO_SECONDARY_THREAD_SUBAGENTS: u32 = 1;

/// Phase increment per historical sample in synthetic sparklines.
const SPARKLINE_PHASE_STEP: f32 = 0.22;
/// Secondary harmonic frequency multiplier in synthetic sparklines.
const SPARKLINE_HARMONIC_FREQ: f32 = 0.43;
/// Secondary harmonic amplitude ratio relative to primary wave amplitude.
const SPARKLINE_HARMONIC_AMP_RATIO: f32 = 0.45;
/// Minimum clamp percentage for synthetic sparkline samples.
const SPARKLINE_MIN_PERCENT: f32 = 4.0;
/// Maximum clamp percentage for synthetic sparkline samples.
const SPARKLINE_MAX_PERCENT: f32 = 99.0;

/// Generates an animated, realistic multi-node fleet [`VigiliaSnapshot`] for demos and visual tuning.
///
/// Uses `tick` to advance deterministic sinusoidal CPU/GPU/sparkline curves and rotate the ops stream.
/// Returns a complete [`VigiliaSnapshot`] with `demo == true`.
#[must_use]
#[allow(clippy::cast_precision_loss, clippy::similar_names, clippy::too_many_lines, clippy::cast_possible_truncation)]
pub fn generate_demo_snapshot(tick: u64) -> VigiliaSnapshot {
   let now = Utc::now().to_rfc3339();
   let phase = tick as f32 * PHASE_STEP_RADIANS;

   let local_cpu =
      (LOCAL_CPU_BASE_PERCENT + (phase.sin() * LOCAL_CPU_PRIMARY_AMP) + ((phase * LOCAL_CPU_HARMONIC_FREQ).cos() * LOCAL_CPU_HARMONIC_AMP)).clamp(LOCAL_CPU_MIN_PERCENT, LOCAL_CPU_MAX_PERCENT);
   let local_gpu = (LOCAL_GPU_BASE_PERCENT + ((phase * LOCAL_GPU_FREQ).cos() * LOCAL_GPU_AMP)).clamp(LOCAL_GPU_MIN_PERCENT, LOCAL_GPU_MAX_PERCENT);
   let local_ram = LOCAL_RAM_PERCENT;

   let dh_cpu = (DARK_HORSE_CPU_BASE_PERCENT + ((phase + DARK_HORSE_PHASE_OFFSET).sin() * DARK_HORSE_CPU_AMP)).clamp(DARK_HORSE_CPU_MIN_PERCENT, DARK_HORSE_CPU_MAX_PERCENT);
   let dh_gpu = (DARK_HORSE_GPU_BASE_PERCENT + ((phase * DARK_HORSE_GPU_FREQ).sin() * DARK_HORSE_GPU_AMP)).clamp(DARK_HORSE_GPU_MIN_PERCENT, DARK_HORSE_GPU_MAX_PERCENT);

   let grogu_cpu = (GROGU_CPU_BASE_PERCENT + ((phase + GROGU_PHASE_OFFSET).cos() * GROGU_CPU_AMP)).clamp(GROGU_CPU_MIN_PERCENT, GROGU_CPU_MAX_PERCENT);
   let grogu_gpu = (GROGU_GPU_BASE_PERCENT + ((phase * GROGU_GPU_FREQ + GROGU_GPU_PHASE_OFFSET).sin() * GROGU_GPU_AMP)).clamp(GROGU_GPU_MIN_PERCENT, GROGU_GPU_MAX_PERCENT);

   let lore_cpu = (LORE_CPU_BASE_PERCENT + ((phase + LORE_PHASE_OFFSET).sin() * LORE_CPU_AMP)).clamp(LORE_CPU_MIN_PERCENT, LORE_CPU_MAX_PERCENT);
   let lore_gpu = (LORE_GPU_BASE_PERCENT + ((phase * LORE_GPU_FREQ).cos() * LORE_GPU_AMP)).clamp(LORE_GPU_MIN_PERCENT, LORE_GPU_MAX_PERCENT);

   let local_spark = build_wave_sparkline(tick, LOCAL_SPARKLINE_BASE, LOCAL_SPARKLINE_AMP, 0.0);
   let dh_spark = build_wave_sparkline(tick, DARK_HORSE_SPARKLINE_BASE, DARK_HORSE_SPARKLINE_AMP, DARK_HORSE_PHASE_OFFSET);
   let grogu_spark = build_wave_sparkline(tick, GROGU_SPARKLINE_BASE, GROGU_SPARKLINE_AMP, GROGU_PHASE_OFFSET);
   let lore_spark = build_wave_sparkline(tick, LORE_SPARKLINE_BASE, LORE_SPARKLINE_AMP, LORE_PHASE_OFFSET);

   let local_node = NodeTelemetry {
      id: "local".to_owned(),
      label: "WORKSTATION".to_owned(),
      tailscale_ip: Some("100.64.0.10".to_owned()),
      os: current_host_os(),
      is_local: true,
      source: NodeSource::Local,
      status: NodeStatus::Online,
      cpu_percent: round1(local_cpu),
      ram_percent: local_ram,
      ram_used_gb: LOCAL_RAM_USED_GB,
      ram_total_gb: LOCAL_RAM_TOTAL_GB,
      ram_activity_mbps: Some(round1(35.0 + (phase * 0.8).sin().abs() * 165.0)),
      cpu_cores: Some(LOCAL_CPU_CORES),
      gpu_percent: Some(round1(local_gpu)),
      gpu_vram_gb: Some(LOCAL_GPU_VRAM_GB),
      net_rx_mbps: Some(round1(28.0 + (phase * 0.9).sin().abs() * 64.0)),
      net_tx_mbps: Some(round1(14.0 + (phase * 1.1).cos().abs() * 38.0)),
      net_link_gbps: Some(2.5),
      ssd_total_gb: Some(4096.0),
      ssd_used_percent: Some(62.5),
      ssd_io_mbps: Some(round1(140.0 + (phase * 0.7).sin().abs() * 480.0)),
      hdd_total_gb: Some(8192.0),
      hdd_used_percent: Some(74.0),
      hdd_io_mbps: Some(round1(18.0 + (phase * 0.4).cos().abs() * 65.0)),
      active_agents: LOCAL_ACTIVE_AGENTS,
      latency_ms: Some(0),
      sparkline: local_spark,
      warning: if local_cpu >= LOCAL_CPU_WARNING_PERCENT { Some("HIGH CPU LOAD".to_owned()) } else { None },
      headline: Some("ACTIVE · Vigilia (main) · 3 agents · Direct2D HUD + Rust SSE".to_owned()),
      active_project: Some("Vigilia".to_owned()),
      last_seen_at: Some(now.clone()),
   };

   let peers = vec![
      NodeTelemetry {
         id: "peer-dark-horse".to_owned(),
         label: "Dark Horse".to_owned(),
         tailscale_ip: Some("100.83.9.85".to_owned()),
         os: HostOs::Macos,
         is_local: false,
         source: NodeSource::T3Linked,
         status: NodeStatus::Online,
         cpu_percent: round1(dh_cpu),
         ram_percent: DARK_HORSE_RAM_PERCENT,
         ram_used_gb: DARK_HORSE_RAM_USED_GB,
         ram_total_gb: DARK_HORSE_RAM_TOTAL_GB,
         ram_activity_mbps: Some(round1(120.0 + (phase * 1.1).cos().abs() * 420.0)),
         cpu_cores: Some(DARK_HORSE_CPU_CORES),
         gpu_percent: Some(round1(dh_gpu)),
         gpu_vram_gb: Some(DARK_HORSE_GPU_VRAM_GB),
         net_rx_mbps: Some(round1(85.0 + (phase * 1.2).sin().abs() * 190.0)),
         net_tx_mbps: Some(round1(64.0 + (phase * 0.8).cos().abs() * 140.0)),
         net_link_gbps: Some(10.0),
         ssd_total_gb: Some(4096.0),
         ssd_used_percent: Some(71.0),
         ssd_io_mbps: Some(round1(320.0 + (phase * 1.3).sin().abs() * 980.0)),
         hdd_total_gb: None,
         hdd_used_percent: None,
         hdd_io_mbps: None,
         active_agents: DARK_HORSE_ACTIVE_AGENTS,
         latency_ms: Some(DARK_HORSE_LATENCY_MS),
         sparkline: dh_spark,
         warning: if dh_gpu >= DARK_HORSE_GPU_WARNING_PERCENT { Some("HIGH GPU LOAD".to_owned()) } else { None },
         headline: Some("ACTIVE · Vigilia/macos · Compiling Metal shader pipelines".to_owned()),
         active_project: Some("Vigilia".to_owned()),
         last_seen_at: Some(now.clone()),
      },
      NodeTelemetry {
         id: "peer-grogu".to_owned(),
         label: "Grogu".to_owned(),
         tailscale_ip: Some("100.76.27.27".to_owned()),
         os: HostOs::Macos,
         is_local: false,
         source: NodeSource::T3Linked,
         status: NodeStatus::Online,
         cpu_percent: round1(grogu_cpu),
         ram_percent: GROGU_RAM_PERCENT,
         ram_used_gb: GROGU_RAM_USED_GB,
         ram_total_gb: GROGU_RAM_TOTAL_GB,
         ram_activity_mbps: Some(round1(18.0 + (phase * 0.5).sin().abs() * 82.0)),
         cpu_cores: Some(GROGU_CPU_CORES),
         gpu_percent: Some(round1(grogu_gpu)),
         gpu_vram_gb: Some(GROGU_GPU_VRAM_GB),
         net_rx_mbps: Some(round1(18.0 + (phase * 0.6).cos().abs() * 42.0)),
         net_tx_mbps: Some(round1(12.0 + (phase * 0.9).sin().abs() * 28.0)),
         net_link_gbps: Some(10.0),
         ssd_total_gb: Some(2048.0),
         ssd_used_percent: Some(48.0),
         ssd_io_mbps: Some(round1(95.0 + (phase * 0.8).cos().abs() * 260.0)),
         hdd_total_gb: None,
         hdd_used_percent: None,
         hdd_io_mbps: None,
         active_agents: GROGU_ACTIVE_AGENTS,
         latency_ms: Some(GROGU_LATENCY_MS),
         sparkline: grogu_spark,
         warning: None,
         headline: Some("ACTIVE · FleetWatch · Running local Qwen3.8 inference".to_owned()),
         active_project: Some("FleetWatch".to_owned()),
         last_seen_at: Some(now.clone()),
      },
      NodeTelemetry {
         id: "peer-lore".to_owned(),
         label: "Lore".to_owned(),
         tailscale_ip: Some("100.110.181.33".to_owned()),
         os: HostOs::Linux,
         is_local: false,
         source: NodeSource::Manual,
         status: NodeStatus::Online,
         cpu_percent: round1(lore_cpu),
         ram_percent: LORE_RAM_PERCENT,
         ram_used_gb: LORE_RAM_USED_GB,
         ram_total_gb: LORE_RAM_TOTAL_GB,
         ram_activity_mbps: Some(round1(95.0 + (phase * 0.9).sin().abs() * 290.0)),
         cpu_cores: Some(LORE_CPU_CORES),
         gpu_percent: Some(round1(lore_gpu)),
         gpu_vram_gb: Some(LORE_GPU_VRAM_GB),
         net_rx_mbps: Some(round1(52.0 + (phase * 1.0).sin().abs() * 110.0)),
         net_tx_mbps: Some(round1(44.0 + (phase * 0.7).cos().abs() * 96.0)),
         net_link_gbps: Some(2.5),
         ssd_total_gb: Some(4096.0),
         ssd_used_percent: Some(68.0),
         ssd_io_mbps: Some(round1(210.0 + (phase * 1.1).sin().abs() * 620.0)),
         hdd_total_gb: Some(16384.0),
         hdd_used_percent: Some(81.0),
         hdd_io_mbps: Some(round1(42.0 + (phase * 0.5).sin().abs() * 115.0)),
         active_agents: 0,
         latency_ms: Some(LORE_LATENCY_MS),
         sparkline: lore_spark,
         warning: if lore_gpu >= LORE_GPU_WARNING_PERCENT { Some("HIGH GPU LOAD".to_owned()) } else { None },
         headline: Some("INFERENCE · LiteLLM Gateway serving Qwen3.8-27B".to_owned()),
         active_project: Some("LiteLLM".to_owned()),
         last_seen_at: Some(now.clone()),
      },
      NodeTelemetry {
         id: "peer-darth".to_owned(),
         label: "Darth".to_owned(),
         tailscale_ip: None,
         os: HostOs::Macos,
         is_local: false,
         source: NodeSource::T3Linked,
         status: NodeStatus::T3LinkedNoTelemetry,
         cpu_percent: 0.0,
         ram_percent: 0.0,
         ram_used_gb: 0.0,
         ram_total_gb: 0.0,
         ram_activity_mbps: None,
         cpu_cores: None,
         gpu_percent: None,
         gpu_vram_gb: None,
         net_rx_mbps: None,
         net_tx_mbps: None,
         net_link_gbps: None,
         ssd_total_gb: None,
         ssd_used_percent: None,
         ssd_io_mbps: None,
         hdd_total_gb: None,
         hdd_used_percent: None,
         hdd_io_mbps: None,
         active_agents: 0,
         latency_ms: None,
         sparkline: Vec::new(),
         warning: None,
         headline: Some("T3-LINKED · NO TELEMETRY".to_owned()),
         active_project: None,
         last_seen_at: Some("2026-12-08T18:10:00Z".to_owned()),
      },
   ];

   let ops_catalog = [
      (OpsVerb::Edit, OpsStatus::Ok, "Vigilia", "daemon/src/server.rs"),
      (OpsVerb::Exec, OpsStatus::Running, "Vigilia", "cargo clippy --all-targets -- -D warnings"),
      (OpsVerb::Tool, OpsStatus::Ok, "Vigilia", "read_file: protocol/palettes.json"),
      (OpsVerb::Agent, OpsStatus::Running, "Vigilia", "Metal Shader Pipeline Verifier"),
      (OpsVerb::Edit, OpsStatus::Ok, "Vigilia", "windows/src/Vigilia.Windows/CyberdeckRenderer.cs"),
      (OpsVerb::Exec, OpsStatus::Ok, "FleetWatch", "dotnet test FleetWatch.slnx --no-build"),
      (OpsVerb::Checkpoint, OpsStatus::Ok, "Vigilia", "checkpoint (14 files)"),
      (OpsVerb::Tool, OpsStatus::Ok, "Vigilia", "t3_environment_links"),
      (OpsVerb::Edit, OpsStatus::Ok, "Vigilia", "macos/Sources/Render/CyberdeckRenderer.swift"),
      (OpsVerb::Exec, OpsStatus::Ok, "Vigilia", "cargo test fuzz_corpus"),
   ];

   let mut ops_stream = Vec::with_capacity(DEMO_OPS_STREAM_LEN);
   for offset in 0..DEMO_OPS_STREAM_LEN as u64 {
      let idx = ((tick.wrapping_add(offset)) as usize) % ops_catalog.len();
      let (verb, status, proj, summary) = ops_catalog[idx];
      ops_stream.push(OpsEvent {
         id: format!("demo-{}-{}", tick.saturating_sub(offset), idx),
         timestamp: now.clone(),
         verb,
         status: if offset == 0 { OpsStatus::Running } else { status },
         project: proj.to_owned(),
         summary: summary.to_owned(),
      });
   }

   let _ = composite_load(local_cpu, local_ram, Some(local_gpu));

   VigiliaSnapshot {
      schema_version: SCHEMA_VERSION,
      generated_at: now.clone(),
      mode: DisplayMode::ActiveOps,
      redacted: false,
      demo: true,
      local_node,
      peers,
      mission: MissionSpotlight {
         headline: "Building Vigilia dual-native Cyberdeck screen saver & Rust fleet telemetry daemon".to_owned(),
         headline_source: HeadlineSource::Llm,
         idle_seconds: 0,
         active_threads: vec![
            ThreadSummary {
               thread_id: "demo-t1".to_owned(),
               title: "Implement Direct2D Cyberdeck HUD & Rust SSE daemon".to_owned(),
               project: "Vigilia".to_owned(),
               branch: Some("main".to_owned()),
               status: "running".to_owned(),
               provider: "antigravity".to_owned(),
               model: Some("gemini-4-neon".to_owned()),
               active_subagents: DEMO_PRIMARY_THREAD_SUBAGENTS,
               updated_at: now.clone(),
            },
            ThreadSummary {
               thread_id: "demo-t2".to_owned(),
               title: "Verify Metal .saver shader bundle on Dark Horse".to_owned(),
               project: "Vigilia".to_owned(),
               branch: Some("main".to_owned()),
               status: "running".to_owned(),
               provider: "claudeAgent".to_owned(),
               model: Some("claude-opus".to_owned()),
               active_subagents: DEMO_SECONDARY_THREAD_SUBAGENTS,
               updated_at: now.clone(),
            },
         ],
         recent_completed: vec![
            CompletedTask {
               thread_id: Some("demo-done-1".to_owned()),
               title: "Finalize protocol/snapshot.v1.schema.json".to_owned(),
               project: "Vigilia".to_owned(),
               completed_at: now.clone(),
            },
            CompletedTask {
               thread_id: Some("demo-done-2".to_owned()),
               title: "Always-on secret scrubber & fuzz corpus".to_owned(),
               project: "Vigilia".to_owned(),
               completed_at: now.clone(),
            },
            CompletedTask {
               thread_id: Some("demo-done-3".to_owned()),
               title: "Tailscale label-to-IP peer resolver".to_owned(),
               project: "Vigilia".to_owned(),
               completed_at: now,
            },
         ],
      },
      ops_stream,
   }
}

/// Builds a deterministic [`MAX_SPARKLINE_POINTS`]-sample synthetic sparkline ending at `tick`,
/// oscillating around `base` with amplitude `amp` and phase `offset`.
#[allow(clippy::cast_precision_loss)]
fn build_wave_sparkline(tick: u64, base: f32, amp: f32, offset: f32) -> Vec<f32> {
   let points = MAX_SPARKLINE_POINTS as u64;
   (0..points)
      .map(|i| {
         let x = (tick.wrapping_sub(points - i)) as f32 * SPARKLINE_PHASE_STEP + offset;
         let v = base + x.sin() * amp + (x * SPARKLINE_HARMONIC_FREQ).cos() * (amp * SPARKLINE_HARMONIC_AMP_RATIO);
         round1(v.clamp(SPARKLINE_MIN_PERCENT, SPARKLINE_MAX_PERCENT))
      })
      .collect()
}

/// Rounds `value` to a single decimal place for compact wire serialization.
fn round1(value: f32) -> f32 {
   (value * TENTHS_ROUNDING_SCALE).round() / TENTHS_ROUNDING_SCALE
}

/// Unit tests for synthetic demo telemetry generation.
#[cfg(test)]
mod tests {
   use super::*;

   /// Arbitrary non-zero animation tick used to test demo snapshot generation.
   const SAMPLE_TEST_TICK: u64 = 12;

   /// Expected number of synthetic peers emitted in demo snapshots.
   const EXPECTED_DEMO_PEER_COUNT: usize = 4;

   /// Verifies that [`generate_demo_snapshot`] populates fleet peers, sparklines, and ops stream entries.
   #[test]
   fn demo_snapshot_contains_fleet_and_ops() {
      let snap = generate_demo_snapshot(SAMPLE_TEST_TICK);
      assert!(snap.demo);
      assert_eq!(snap.schema_version, SCHEMA_VERSION);
      assert_eq!(snap.peers.len(), EXPECTED_DEMO_PEER_COUNT);
      assert_eq!(snap.local_node.sparkline.len(), MAX_SPARKLINE_POINTS);
      assert_eq!(snap.ops_stream.len(), DEMO_OPS_STREAM_LEN);
   }
}

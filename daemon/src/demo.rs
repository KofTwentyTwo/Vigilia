//! Deterministic synthetic fleet telemetry generator for `--demo` mode.

use chrono::Utc;

use crate::protocol::{
   CompletedTask, DisplayMode, HeadlineSource, HostOs, MissionSpotlight, NodeSource, NodeStatus, NodeTelemetry, OpsEvent, OpsStatus, OpsVerb, SCHEMA_VERSION, ThreadSummary, VigiliaSnapshot,
   composite_load, current_host_os,
};

/// Generates an animated, realistic multi-node fleet snapshot for demos and visual tuning.
#[must_use]
#[allow(clippy::cast_precision_loss, clippy::similar_names, clippy::too_many_lines, clippy::cast_possible_truncation)]
pub fn generate_demo_snapshot(tick: u64) -> VigiliaSnapshot {
   let now = Utc::now().to_rfc3339();
   let phase = tick as f32 * 0.25;

   let local_cpu = (38.0 + (phase.sin() * 18.0) + ((phase * 0.37).cos() * 9.0)).clamp(8.0, 96.0);
   let local_gpu = (52.0 + ((phase * 0.7).cos() * 22.0)).clamp(10.0, 94.0);
   let local_ram = 61.4;

   let dh_cpu = (64.0 + ((phase + 1.1).sin() * 21.0)).clamp(12.0, 95.0);
   let dh_gpu = (74.0 + ((phase * 0.5).sin() * 18.0)).clamp(15.0, 98.0);

   let grogu_cpu = (29.0 + ((phase + 2.3).cos() * 14.0)).clamp(5.0, 88.0);
   let grogu_gpu = (44.0 + ((phase * 0.8 + 1.0).sin() * 20.0)).clamp(8.0, 92.0);

   let lore_cpu = (48.0 + ((phase + 3.1).sin() * 16.0)).clamp(10.0, 92.0);
   let lore_gpu = (82.0 + ((phase * 0.4).cos() * 11.0)).clamp(20.0, 97.0);

   let local_spark = build_wave_sparkline(tick, 44.0, 18.0, 0.0);
   let dh_spark = build_wave_sparkline(tick, 68.0, 17.0, 1.1);
   let grogu_spark = build_wave_sparkline(tick, 34.0, 14.0, 2.3);
   let lore_spark = build_wave_sparkline(tick, 71.0, 12.0, 3.1);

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
      ram_used_gb: 39.3,
      ram_total_gb: 64.0,
      cpu_cores: Some(16),
      gpu_percent: Some(round1(local_gpu)),
      gpu_vram_gb: Some(16.0),
      active_agents: 3,
      latency_ms: Some(0),
      sparkline: local_spark,
      warning: if local_cpu >= 85.0 { Some("HIGH CPU LOAD".to_owned()) } else { None },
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
         ram_percent: 68.2,
         ram_used_gb: 87.3,
         ram_total_gb: 128.0,
         cpu_cores: Some(32),
         gpu_percent: Some(round1(dh_gpu)),
         gpu_vram_gb: Some(96.0),
         active_agents: 2,
         latency_ms: Some(12),
         sparkline: dh_spark,
         warning: if dh_gpu >= 86.0 { Some("HIGH GPU LOAD".to_owned()) } else { None },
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
         ram_percent: 51.0,
         ram_used_gb: 32.6,
         ram_total_gb: 64.0,
         cpu_cores: Some(12),
         gpu_percent: Some(round1(grogu_gpu)),
         gpu_vram_gb: Some(24.0),
         active_agents: 1,
         latency_ms: Some(9),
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
         ram_percent: 72.5,
         ram_used_gb: 92.8,
         ram_total_gb: 128.0,
         cpu_cores: Some(24),
         gpu_percent: Some(round1(lore_gpu)),
         gpu_vram_gb: Some(24.0),
         active_agents: 0,
         latency_ms: Some(6),
         sparkline: lore_spark,
         warning: if lore_gpu >= 88.0 { Some("HIGH GPU LOAD".to_owned()) } else { None },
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
         cpu_cores: None,
         gpu_percent: None,
         gpu_vram_gb: None,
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

   let mut ops_stream = Vec::with_capacity(14);
   for offset in 0..14_u64 {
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
               active_subagents: 2,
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
               active_subagents: 1,
               updated_at: now.clone(),
            },
         ],
         recent_completed: vec![
            CompletedTask {
               title: "Finalize protocol/snapshot.v1.schema.json".to_owned(),
               project: "Vigilia".to_owned(),
               completed_at: now.clone(),
            },
            CompletedTask {
               title: "Always-on secret scrubber & fuzz corpus".to_owned(),
               project: "Vigilia".to_owned(),
               completed_at: now.clone(),
            },
            CompletedTask {
               title: "Tailscale label-to-IP peer resolver".to_owned(),
               project: "Vigilia".to_owned(),
               completed_at: now,
            },
         ],
      },
      ops_stream,
   }
}

#[allow(clippy::cast_precision_loss)]
fn build_wave_sparkline(tick: u64, base: f32, amp: f32, offset: f32) -> Vec<f32> {
   (0..60_u64)
      .map(|i| {
         let x = (tick.wrapping_sub(60 - i)) as f32 * 0.22 + offset;
         let v = base + x.sin() * amp + (x * 0.43).cos() * (amp * 0.45);
         round1(v.clamp(4.0, 99.0))
      })
      .collect()
}

fn round1(value: f32) -> f32 {
   (value * 10.0).round() / 10.0
}

#[cfg(test)]
mod tests {
   use super::*;

   #[test]
   fn demo_snapshot_contains_fleet_and_ops() {
      let snap = generate_demo_snapshot(12);
      assert!(snap.demo);
      assert_eq!(snap.schema_version, SCHEMA_VERSION);
      assert_eq!(snap.peers.len(), 4);
      assert_eq!(snap.local_node.sparkline.len(), 60);
      assert_eq!(snap.ops_stream.len(), 14);
   }
}

//! Entrypoint for `vigilia-daemon`.

// Prevents Windows from allocating or flashing a visible console window when the daemon
// runs in the background (e.g., started by Task Scheduler at logon or during install).
#![cfg_attr(all(target_os = "windows", not(test)), windows_subsystem = "windows")]

use std::net::{IpAddr, Ipv4Addr, SocketAddr};
use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;

use anyhow::{Context, Result};
use chrono::Utc;
use clap::Parser;
use tokio::net::TcpListener;
use tokio::sync::{RwLock, broadcast};
use tracing::{info, warn};
use tracing_subscriber::EnvFilter;

use vigilia_daemon::config::VigiliaConfig;
use vigilia_daemon::demo::generate_demo_snapshot;
use vigilia_daemon::llm::MissionDigestEngine;
use vigilia_daemon::metrics::{HardwareCollector, HardwareSample};
use vigilia_daemon::peers::PeerPoller;
use vigilia_daemon::protocol::{DisplayMode, HeadlineSource, MissionSpotlight, NodeSource, NodeStatus, NodeTelemetry, SCHEMA_VERSION, VigiliaSnapshot, current_host_os};
use vigilia_daemon::server::{AppState, build_local_router, build_tailscale_router, write_atomic_snapshot};
use vigilia_daemon::t3_reader::{T3PeerLink, T3Reader, T3StateSnapshot};
use vigilia_daemon::tailscale::{TailscaleStatus, query_tailscale_status, resolve_fleet_peers};

/// Bounded broadcast channel capacity for live SSE snapshot subscribers.
const SNAPSHOT_BROADCAST_CAPACITY: usize = 32;

/// Main telemetry polling loop cadence in milliseconds.
const TELEMETRY_POLL_INTERVAL_MS: u64 = 1_500;

/// Number of telemetry ticks between `tailscale status --json` refreshes.
const TAILSCALE_REFRESH_INTERVAL_TICKS: u64 = 20;

/// Independent background interval in seconds between remote Tailscale peer polls.
const PEER_POLL_INTERVAL_SECS: u64 = 4;

/// Vigilia read-only fleet hardware & T3 Code telemetry daemon.
#[derive(Debug, Parser)]
#[command(name = "vigilia-daemon", version, about)]
struct Cli {
   /// Path to `vigilia.toml` configuration file.
   #[arg(long)]
   config: Option<PathBuf>,

   /// Override listening port (default 19773).
   #[arg(long)]
   port: Option<u16>,

   /// Emit synthetic busy multi-node demo telemetry instead of live polling.
   #[arg(long)]
   demo: bool,
}

/// Initializes logging, loads configuration, binds localhost and optional Tailscale HTTP/SSE
/// listeners, spawns the background telemetry loop, and awaits `Ctrl-C` for graceful shutdown.
///
/// Returns `Ok(())` after aborting background tasks on shutdown, or an error if config loading
/// or binding the mandatory localhost listener fails.
#[tokio::main]
async fn main() -> Result<()> {
   tracing_subscriber::fmt()
      .with_env_filter(EnvFilter::try_from_default_env().unwrap_or_else(|_| EnvFilter::new("info")))
      .init();

   let cli = Cli::parse();
   let config_path = cli.config.unwrap_or_else(VigiliaConfig::default_config_path);
   let mut cfg = VigiliaConfig::load_or_create(&config_path)?;
   if let Some(p) = cli.port {
      cfg.port = p;
   }

   let ts_initial = query_tailscale_status();
   let host_label = cfg
      .host_label
      .clone()
      .or_else(|| ts_initial.self_hostname.clone())
      .or_else(sysinfo::System::host_name)
      .unwrap_or_else(|| "LOCAL-HOST".to_owned());

   let initial_snapshot = if cli.demo {
      generate_demo_snapshot(0)
   } else {
      empty_snapshot(&host_label, ts_initial.self_ip.clone())
   };

   let (tx, _) = broadcast::channel(SNAPSHOT_BROADCAST_CAPACITY);
   let state = Arc::new(AppState {
      latest: RwLock::new(initial_snapshot),
      tx,
      peer_bearer_token: cfg.peer_bearer_token.clone(),
      allow_unauthenticated_tailnet: cfg.allow_unauthenticated_tailnet,
   });

   let local_addr = SocketAddr::new(IpAddr::V4(Ipv4Addr::LOCALHOST), cfg.port);
   let local_listener = TcpListener::bind(local_addr).await.with_context(|| format!("failed to bind localhost listener on {local_addr}"))?;
   info!(address = %local_addr, demo = cli.demo, "Vigilia localhost HTTP/SSE listening");

   let local_app = build_local_router(Arc::clone(&state));
   let local_server = tokio::spawn(async move {
      if let Err(err) = axum::serve(local_listener, local_app.into_make_service_with_connect_info::<SocketAddr>()).await {
         warn!(error = %err, "localhost HTTP server exited");
      }
   });

   let tailscale_server = if let Some(ts_ip_str) = &ts_initial.self_ip
      && let Ok(ts_ip) = ts_ip_str.parse::<IpAddr>()
   {
      let ts_addr = SocketAddr::new(ts_ip, cfg.port);
      match TcpListener::bind(ts_addr).await {
         Ok(ts_listener) => {
            info!(address = %ts_addr, "Vigilia Tailscale peer listener active");
            let ts_app = build_tailscale_router(Arc::clone(&state));
            Some(tokio::spawn(async move {
               if let Err(err) = axum::serve(ts_listener, ts_app.into_make_service_with_connect_info::<SocketAddr>()).await {
                  warn!(error = %err, "Tailscale HTTP server exited");
               }
            }))
         }
         Err(err) => {
            warn!(address = %ts_addr, error = %err, "could not bind Tailscale listener; running localhost-only");
            None
         }
      }
   } else {
      info!("Tailscale IP not detected; running localhost-only");
      None
   };

   let loop_state = Arc::clone(&state);
   let loop_cfg = cfg.clone();
   let demo_mode = cli.demo;
   let poller_task = tokio::spawn(async move {
      run_telemetry_loop(loop_state, loop_cfg, host_label, demo_mode).await;
   });

   let _ = tokio::signal::ctrl_c().await;
   info!("Shutdown signal received; stopping Vigilia daemon");
   poller_task.abort();
   local_server.abort();
   if let Some(handle) = tailscale_server {
      handle.abort();
   }

   Ok(())
}

/// Spawns the decoupled background peer-polling task that refreshes `shared_peers` every
/// [`PEER_POLL_INTERVAL_SECS`] without stalling the local telemetry cadence.
fn spawn_peer_poll_task(
   shared_ts: Arc<RwLock<TailscaleStatus>>,
   shared_peer_links: Arc<RwLock<Vec<T3PeerLink>>>,
   shared_peers: Arc<RwLock<Vec<NodeTelemetry>>>,
   cfg: VigiliaConfig,
) -> tokio::task::JoinHandle<()> {
   tokio::spawn(async move {
      let peer_poller = PeerPoller::new();
      let mut peer_interval = tokio::time::interval(Duration::from_secs(PEER_POLL_INTERVAL_SECS));
      loop {
         peer_interval.tick().await;
         let links = shared_peer_links.read().await.clone();
         let ts = shared_ts.read().await.clone();
         let targets = resolve_fleet_peers(&links, &cfg.peers, &ts);
         let polled = peer_poller.poll_all(&targets, cfg.peer_bearer_token.as_deref()).await;
         let mut guard = shared_peers.write().await;
         *guard = polled;
      }
   })
}

/// Builds a live [`VigiliaSnapshot`] from the latest local hardware sample, T3 `SQLite` poll,
/// cached remote peer telemetry, and synthesized mission digest.
#[allow(clippy::too_many_arguments)]
fn assemble_live_snapshot(
   host_label: &str,
   self_ip: Option<String>,
   hw_sample: HardwareSample,
   t3: T3StateSnapshot,
   cached_peers: Vec<NodeTelemetry>,
   headline: String,
   headline_source: HeadlineSource,
   night_watch_idle_seconds: u64,
) -> VigiliaSnapshot {
   let now = Utc::now();
   let idle_seconds = if t3.active_threads.is_empty() {
      t3.last_activity_at
         .map_or(night_watch_idle_seconds, |last| u64::try_from((now - last).num_seconds().max(0)).unwrap_or(0))
   } else {
      0
   };

   let mode = if idle_seconds >= night_watch_idle_seconds {
      DisplayMode::NightWatch
   } else {
      DisplayMode::ActiveOps
   };

   let active_project = t3.active_threads.first().map(|t| t.project.clone());
   let now_rfc3339 = now.to_rfc3339();

   VigiliaSnapshot {
      schema_version: SCHEMA_VERSION,
      generated_at: now_rfc3339.clone(),
      mode,
      redacted: false,
      demo: false,
      local_node: NodeTelemetry {
         id: "local".to_owned(),
         label: host_label.to_owned(),
         tailscale_ip: self_ip,
         os: current_host_os(),
         is_local: true,
         source: NodeSource::Local,
         status: NodeStatus::Online,
         cpu_percent: hw_sample.cpu_percent,
         ram_percent: hw_sample.ram_percent,
         ram_used_gb: hw_sample.ram_used_gb,
         ram_total_gb: hw_sample.ram_total_gb,
         ram_activity_mbps: hw_sample.ram_activity_mbps,
         cpu_cores: hw_sample.cpu_cores,
         gpu_percent: hw_sample.gpu_percent,
         gpu_vram_gb: hw_sample.gpu_vram_gb,
         net_rx_mbps: hw_sample.net_rx_mbps,
         net_tx_mbps: hw_sample.net_tx_mbps,
         net_link_gbps: hw_sample.net_link_gbps,
         ssd_total_gb: hw_sample.ssd_total_gb,
         ssd_used_percent: hw_sample.ssd_used_percent,
         ssd_io_mbps: hw_sample.ssd_io_mbps,
         hdd_total_gb: hw_sample.hdd_total_gb,
         hdd_used_percent: hw_sample.hdd_used_percent,
         hdd_io_mbps: hw_sample.hdd_io_mbps,
         active_agents: t3.active_agent_count,
         latency_ms: Some(0),
         sparkline: hw_sample.sparkline,
         warning: hw_sample.warning,
         headline: Some(headline.clone()),
         active_project,
         last_seen_at: Some(now_rfc3339),
      },
      peers: cached_peers,
      mission: MissionSpotlight {
         headline,
         headline_source,
         idle_seconds,
         active_threads: t3.active_threads,
         recent_completed: t3.recent_completed,
      },
      ops_stream: t3.ops_events,
   }
}

/// Continuously collects hardware, T3 Code `SQLite`, Tailscale peer, and LLM digest telemetry
/// (or synthetic demo frames when `demo_mode` is `true`) every [`TELEMETRY_POLL_INTERVAL_MS`],
/// persisting optional atomic snapshots and broadcasting updates to `state`.
async fn run_telemetry_loop(state: Arc<AppState>, cfg: VigiliaConfig, host_label: String, demo_mode: bool) {
   let mut hw = HardwareCollector::new();
   let mut t3_reader = T3Reader::new();
   let mut llm_engine = MissionDigestEngine::new(cfg.llm.clone());
   let sqlite_path = cfg.t3_sqlite_path();

   let mut tick: u64 = 0;
   let shared_ts = Arc::new(RwLock::new(query_tailscale_status()));
   let shared_peer_links = Arc::new(RwLock::new(Vec::new()));
   let shared_peers = Arc::new(RwLock::new(Vec::new()));

   let peer_task = if demo_mode {
      None
   } else {
      Some(spawn_peer_poll_task(Arc::clone(&shared_ts), Arc::clone(&shared_peer_links), Arc::clone(&shared_peers), cfg.clone()))
   };

   let mut interval = tokio::time::interval(Duration::from_millis(TELEMETRY_POLL_INTERVAL_MS));

   loop {
      interval.tick().await;
      tick = tick.wrapping_add(1);

      let snapshot = if demo_mode {
         generate_demo_snapshot(tick)
      } else {
         if tick % TAILSCALE_REFRESH_INTERVAL_TICKS == 0 {
            let fresh_ts = query_tailscale_status();
            let mut ts_guard = shared_ts.write().await;
            *ts_guard = fresh_ts;
         }
         let hw_sample = hw.sample();
         let t3 = t3_reader.poll(&sqlite_path);
         {
            let mut links_guard = shared_peer_links.write().await;
            links_guard.clone_from(&t3.peer_links);
         }

         let self_ip = shared_ts.read().await.self_ip.clone();
         let cached_peers = shared_peers.read().await.clone();
         let (headline, headline_source) = llm_engine.synthesize(&t3.active_threads, &t3.ops_events, t3.active_agent_count).await;

         assemble_live_snapshot(&host_label, self_ip, hw_sample, t3, cached_peers, headline, headline_source, cfg.night_watch_idle_seconds)
      };

      let _ = &peer_task;
      if let Some(snap_path) = &cfg.snapshot_file {
         write_atomic_snapshot(snap_path, &snapshot).await;
      }

      {
         let mut guard = state.latest.write().await;
         *guard = snapshot.clone();
      }
      let _ = state.tx.send(snapshot);
   }
}

/// Builds an initial Night Watch [`VigiliaSnapshot`] populated with `label` and optional `self_ip`
/// before the first live telemetry sample completes.
fn empty_snapshot(label: &str, self_ip: Option<String>) -> VigiliaSnapshot {
   let now = Utc::now().to_rfc3339();
   VigiliaSnapshot {
      schema_version: SCHEMA_VERSION,
      generated_at: now.clone(),
      mode: DisplayMode::NightWatch,
      redacted: false,
      demo: false,
      local_node: NodeTelemetry {
         id: "local".to_owned(),
         label: label.to_owned(),
         tailscale_ip: self_ip,
         os: current_host_os(),
         is_local: true,
         source: NodeSource::Local,
         status: NodeStatus::Online,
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
         latency_ms: Some(0),
         sparkline: Vec::new(),
         warning: None,
         headline: Some("NIGHT WATCH · Initializing telemetry".to_owned()),
         active_project: None,
         last_seen_at: Some(now),
      },
      peers: Vec::new(),
      mission: MissionSpotlight {
         headline: "NIGHT WATCH · Initializing telemetry".to_owned(),
         headline_source: HeadlineSource::Standby,
         idle_seconds: 0,
         active_threads: Vec::new(),
         recent_completed: Vec::new(),
      },
      ops_stream: Vec::new(),
   }
}

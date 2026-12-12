//! Bounded, non-overlapping remote Tailscale peer poller for `/v1/peer`.

use std::sync::Arc;
use std::time::{Duration, Instant};

use reqwest::redirect::Policy;
use tokio::sync::Semaphore;
use tracing::debug;

use crate::protocol::{MAX_SPARKLINE_POINTS, NodeSource, NodeStatus, NodeTelemetry, PeerTelemetry};
use crate::scrubber::scrub_text;
use crate::tailscale::ResolvedPeerTarget;

/// Number of bytes per kibibyte.
const BYTES_PER_KIB: usize = 1_024;

/// Maximum accepted peer payload size in kibibytes.
const MAX_PEER_RESPONSE_KIB: usize = 64;

/// Maximum accepted response body size from any remote peer (64 KiB).
pub const MAX_PEER_RESPONSE_BYTES: usize = MAX_PEER_RESPONSE_KIB * BYTES_PER_KIB;

/// Maximum concurrent peer HTTP requests allowed during a fleet poll cycle.
const MAX_CONCURRENT_PEER_POLLS: usize = 8;

/// Total HTTP request timeout in seconds for polling a remote peer.
const PEER_REQUEST_TIMEOUT_SECS: u64 = 3;

/// TCP/TLS connect timeout in seconds for polling a remote peer.
const PEER_CONNECT_TIMEOUT_SECS: u64 = 2;

/// Minimum valid utilization percentage bound.
const MIN_PERCENT: f32 = 0.0;

/// Maximum valid utilization percentage bound.
const MAX_PERCENT: f32 = 100.0;

/// HTTP client configured strictly for read-only Tailscale peer polling.
pub struct PeerPoller {
   client: reqwest::Client,
   concurrency_limit: Arc<Semaphore>,
}

impl Default for PeerPoller {
   /// Returns a hardened [`PeerPoller`] configured via [`PeerPoller::new`].
   fn default() -> Self {
      Self::new()
   }
}

impl PeerPoller {
   /// Builds a hardened [`PeerPoller`] HTTP client with bounded request/connect timeouts, redirects disabled,
   /// and bounded concurrency.
   #[must_use]
   pub fn new() -> Self {
      let client = reqwest::Client::builder()
         .timeout(Duration::from_secs(PEER_REQUEST_TIMEOUT_SECS))
         .connect_timeout(Duration::from_secs(PEER_CONNECT_TIMEOUT_SECS))
         .redirect(Policy::none())
         .build()
         .unwrap_or_else(|_| reqwest::Client::new());
      Self {
         client,
         concurrency_limit: Arc::new(Semaphore::new(MAX_CONCURRENT_PEER_POLLS)),
      }
   }

   /// Polls all resolved fleet `targets` with bounded concurrency using per-peer tokens or `default_token`,
   /// returning normalized [`NodeTelemetry`] cards (or offline/T3-linked fallbacks on failure).
   pub async fn poll_all(&self, targets: &[ResolvedPeerTarget], default_token: Option<&str>) -> Vec<NodeTelemetry> {
      let mut handles = Vec::with_capacity(targets.len());
      for target in targets {
         let target_cloned = target.clone();
         let token = target.bearer_token.as_deref().or(default_token).map(ToOwned::to_owned);
         let client = self.client.clone();
         let sem = Arc::clone(&self.concurrency_limit);
         handles.push(tokio::spawn(async move {
            let Ok(_permit) = sem.acquire_owned().await else {
               return fallback_node(&target_cloned);
            };
            poll_single_peer(&client, &target_cloned, token.as_deref()).await
         }));
      }

      let mut results = Vec::with_capacity(handles.len());
      for handle in handles {
         if let Ok(node) = handle.await {
            results.push(node);
         }
      }
      results
   }
}

/// Parses and validates a raw `/v1/peer` JSON response body `bytes`, enforcing [`MAX_PEER_RESPONSE_BYTES`].
///
/// Returns the decoded [`PeerTelemetry`] on success.
///
/// # Errors
/// Returns an error if `bytes` exceeds [`MAX_PEER_RESPONSE_BYTES`] or fails JSON deserialization.
pub fn parse_peer_response(bytes: &[u8]) -> Result<PeerTelemetry, String> {
   if bytes.len() > MAX_PEER_RESPONSE_BYTES {
      return Err("peer payload exceeded 64 KiB limit".to_owned());
   }
   serde_json::from_slice::<PeerTelemetry>(bytes).map_err(|err| err.to_string())
}

/// Reads an HTTP response body incrementally while strictly enforcing `max_bytes` during reception
/// so oversized remote responses never allocate unbounded memory.
async fn read_bounded_body(mut resp: reqwest::Response, max_bytes: usize) -> Result<Vec<u8>, String> {
   if let Some(declared_len) = resp.content_length()
      && declared_len > max_bytes as u64
   {
      return Err("peer declared Content-Length exceeding limit".to_owned());
   }

   let mut body = Vec::new();
   while let Some(chunk) = resp.chunk().await.map_err(|err| err.to_string())? {
      if body.len().saturating_add(chunk.len()) > max_bytes {
         return Err("peer streaming payload exceeded limit".to_owned());
      }
      body.extend_from_slice(&chunk);
   }
   Ok(body)
}

/// Sanitizes a required percentage metric, mapping non-finite values to `0.0` and clamping into `[0, 100]`.
fn sanitize_percent(value: f32) -> f32 {
   if value.is_finite() { value.clamp(MIN_PERCENT, MAX_PERCENT) } else { 0.0 }
}

/// Sanitizes a required non-negative scalar, mapping non-finite or negative values to `0.0`.
fn sanitize_non_negative(value: f32) -> f32 {
   if value.is_finite() && value >= 0.0 { value } else { 0.0 }
}

/// Sanitizes a decoded [`PeerTelemetry`] payload into a validated [`NodeTelemetry`] record.
#[must_use]
pub fn sanitize_peer_telemetry(target: &ResolvedPeerTarget, host: &str, peer: PeerTelemetry, latency_ms: u32) -> NodeTelemetry {
   let ssd_total_gb = peer.ssd_total_gb.filter(|v| v.is_finite() && *v > 0.0);
   let hdd_total_gb = peer.hdd_total_gb.filter(|v| v.is_finite() && *v > 0.0);

   NodeTelemetry {
      id: target.id.clone(),
      label: target.label.clone(),
      tailscale_ip: Some(host.to_owned()),
      os: peer.os,
      is_local: false,
      source: target.source,
      status: NodeStatus::Online,
      cpu_percent: sanitize_percent(peer.cpu_percent),
      ram_percent: sanitize_percent(peer.ram_percent),
      ram_used_gb: sanitize_non_negative(peer.ram_used_gb),
      ram_total_gb: sanitize_non_negative(peer.ram_total_gb),
      ram_activity_mbps: peer.ram_activity_mbps.filter(|v| v.is_finite() && *v >= 0.0),
      cpu_cores: peer.cpu_cores.filter(|&c| c > 0),
      gpu_percent: peer.gpu_percent.filter(|v| v.is_finite()).map(sanitize_percent),
      gpu_vram_gb: peer.gpu_vram_gb.filter(|v| v.is_finite() && *v > 0.0),
      net_rx_mbps: peer.net_rx_mbps.filter(|v| v.is_finite() && *v >= 0.0),
      net_tx_mbps: peer.net_tx_mbps.filter(|v| v.is_finite() && *v >= 0.0),
      net_link_gbps: peer.net_link_gbps.filter(|v| v.is_finite() && *v > 0.0),
      ssd_total_gb,
      ssd_used_percent: ssd_total_gb.and(peer.ssd_used_percent.filter(|v| v.is_finite()).map(sanitize_percent)),
      ssd_io_mbps: ssd_total_gb.and(peer.ssd_io_mbps.filter(|v| v.is_finite() && *v >= 0.0)),
      hdd_total_gb,
      hdd_used_percent: hdd_total_gb.and(peer.hdd_used_percent.filter(|v| v.is_finite()).map(sanitize_percent)),
      hdd_io_mbps: hdd_total_gb.and(peer.hdd_io_mbps.filter(|v| v.is_finite() && *v >= 0.0)),
      active_agents: peer.active_agents,
      latency_ms: Some(latency_ms),
      sparkline: peer.sparkline.into_iter().filter(|v| v.is_finite()).map(sanitize_percent).take(MAX_SPARKLINE_POINTS).collect(),
      warning: peer.warning.map(|w| scrub_text(&w)),
      headline: peer.headline.map(|h| scrub_text(&h)),
      active_project: peer.active_project.map(|p| scrub_text(&p)),
      last_seen_at: Some(peer.generated_at),
   }
}

/// Polls a single resolved `target` over HTTP using `client` and optional `bearer_token`,
/// returning a normalized online [`NodeTelemetry`] record or [`fallback_node`] if unreachable or invalid.
async fn poll_single_peer(client: &reqwest::Client, target: &ResolvedPeerTarget, bearer_token: Option<&str>) -> NodeTelemetry {
   let Some(host) = &target.host else {
      return fallback_node(target);
   };

   let url = format!("http://{host}:{}/v1/peer", target.port);
   let started = Instant::now();
   let mut req = client.get(&url);
   if let Some(tok) = bearer_token
      && !tok.is_empty()
   {
      req = req.bearer_auth(tok);
   }

   match req.send().await {
      Ok(resp) if resp.status().is_success() => {
         #[allow(clippy::cast_possible_truncation)]
         let latency_ms = started.elapsed().as_millis().min(u128::from(u32::MAX)) as u32;
         if let Ok(body) = read_bounded_body(resp, MAX_PEER_RESPONSE_BYTES).await
            && let Ok(peer) = parse_peer_response(&body)
         {
            return sanitize_peer_telemetry(target, host, peer, latency_ms);
         }
         fallback_node(target)
      }
      Ok(resp) => {
         debug!(peer = %target.label, status = %resp.status(), "peer telemetry rejected");
         fallback_node(target)
      }
      Err(err) => {
         debug!(peer = %target.label, error = %err, "peer telemetry unreachable");
         fallback_node(target)
      }
   }
}

/// Constructs an offline or T3-linked fallback [`NodeTelemetry`] card for an unreachable `target`.
fn fallback_node(target: &ResolvedPeerTarget) -> NodeTelemetry {
   let status = if target.source == NodeSource::T3Linked && target.t3_last_reached_at.is_some() {
      NodeStatus::T3LinkedNoTelemetry
   } else {
      NodeStatus::Offline
   };
   let headline = match status {
      NodeStatus::T3LinkedNoTelemetry => Some("T3-LINKED · NO TELEMETRY".to_owned()),
      _ => Some("OFFLINE".to_owned()),
   };

   NodeTelemetry {
      id: target.id.clone(),
      label: target.label.clone(),
      tailscale_ip: target.host.clone(),
      os: target.os_hint,
      is_local: false,
      source: target.source,
      status,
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
      headline,
      active_project: None,
      last_seen_at: target.t3_last_reached_at.clone(),
   }
}

/// Unit tests for remote peer payload validation, streaming bounds, and legacy compatibility.
#[cfg(test)]
mod tests {
   use axum::Router;
   use axum::routing::get;
   use tokio::net::TcpListener;

   use super::*;
   use crate::protocol::HostOs;

   /// Builds a reusable resolved peer target pointing to `127.0.0.1:port`.
   fn make_target(port: u16) -> ResolvedPeerTarget {
      ResolvedPeerTarget {
         id: "peer-test".to_owned(),
         label: "TestPeer".to_owned(),
         host: Some("127.0.0.1".to_owned()),
         port,
         source: NodeSource::Manual,
         os_hint: HostOs::Linux,
         bearer_token: None,
         t3_last_reached_at: None,
      }
   }

   /// Verifies that [`parse_peer_response`] rejects bodies exceeding [`MAX_PEER_RESPONSE_BYTES`].
   #[test]
   fn rejects_oversized_peer_payload() {
      let big = vec![b' '; MAX_PEER_RESPONSE_BYTES + 1];
      assert!(parse_peer_response(&big).is_err());
   }

   /// Verifies legacy v0.3.0 peer payloads (omitting v0.4.0 network/storage fields) deserialize cleanly with `None`.
   #[test]
   fn deserializes_legacy_v030_peer_payload_without_fabricating_storage() {
      let legacy_json = br#"{
         "schemaVersion": 1,
         "generatedAt": "2026-12-11T00:00:00Z",
         "label": "LegacyPeer",
         "os": "macos",
         "cpuPercent": 42.0,
         "ramPercent": 50.0,
         "ramUsedGb": 16.0,
         "ramTotalGb": 32.0,
         "gpuPercent": 15.0,
         "activeAgents": 1,
         "sparkline": [30.0, 40.0],
         "warning": null,
         "headline": null,
         "activeProject": null
      }"#;
      let parsed = parse_peer_response(legacy_json).unwrap_or_else(|e| panic!("{e}"));
      assert_eq!(parsed.ssd_total_gb, None);
      assert_eq!(parsed.hdd_total_gb, None);
      assert_eq!(parsed.net_link_gbps, None);
      assert_eq!(parsed.ram_activity_mbps, None);
   }

   /// Verifies [`sanitize_peer_telemetry`] strips negative/non-finite fields and orphan storage activity.
   #[test]
   fn sanitizes_invalid_and_negative_peer_telemetry() {
      let target = make_target(19773);
      let bad_peer = PeerTelemetry {
         schema_version: 1,
         generated_at: "2026-12-11T00:00:00Z".to_owned(),
         label: "BadPeer".to_owned(),
         os: HostOs::Linux,
         cpu_percent: f32::NAN,
         ram_percent: 185.0,
         ram_used_gb: -12.0,
         ram_total_gb: f32::INFINITY,
         ram_activity_mbps: Some(-5.0),
         cpu_cores: Some(0),
         gpu_percent: Some(150.0),
         gpu_vram_gb: Some(-8.0),
         net_rx_mbps: Some(-1.0),
         net_tx_mbps: Some(f32::NAN),
         net_link_gbps: Some(-10.0),
         ssd_total_gb: Some(-512.0),
         ssd_used_percent: Some(80.0),
         ssd_io_mbps: Some(200.0),
         hdd_total_gb: None,
         hdd_used_percent: Some(50.0),
         hdd_io_mbps: Some(40.0),
         active_agents: 0,
         sparkline: vec![f32::NAN, 120.0, -5.0],
         warning: None,
         headline: None,
         active_project: None,
      };
      let clean = sanitize_peer_telemetry(&target, "127.0.0.1", bad_peer, 5);
      assert!((clean.cpu_percent - 0.0).abs() < f32::EPSILON);
      assert!((clean.ram_percent - 100.0).abs() < f32::EPSILON);
      assert!((clean.ram_used_gb - 0.0).abs() < f32::EPSILON);
      assert!((clean.ram_total_gb - 0.0).abs() < f32::EPSILON);
      assert_eq!(clean.ram_activity_mbps, None);
      assert_eq!(clean.cpu_cores, None);
      assert_eq!(clean.gpu_percent, Some(100.0));
      assert_eq!(clean.gpu_vram_gb, None);
      assert_eq!(clean.ssd_total_gb, None);
      assert_eq!(clean.ssd_used_percent, None);
      assert_eq!(clean.ssd_io_mbps, None);
      assert_eq!(clean.hdd_used_percent, None);
      assert_eq!(clean.sparkline, vec![100.0, 0.0]);
   }

   /// Verifies the HTTP streaming boundary aborts and falls back offline when a peer streams >64 KiB.
   #[tokio::test]
   async fn streaming_http_boundary_rejects_oversized_response() {
      let oversized = "x".repeat(MAX_PEER_RESPONSE_BYTES + BYTES_PER_KIB);
      let app = Router::new().route("/v1/peer", get(move || std::future::ready(oversized.clone())));
      let listener = TcpListener::bind("127.0.0.1:0").await.unwrap_or_else(|e| panic!("{e}"));
      let port = listener.local_addr().unwrap_or_else(|e| panic!("{e}")).port();
      let server = tokio::spawn(async move {
         let _ = axum::serve(listener, app).await;
      });

      let poller = PeerPoller::new();
      let target = make_target(port);
      let results = poller.poll_all(&[target], None).await;
      server.abort();

      assert_eq!(results.len(), 1);
      assert_eq!(results[0].status, NodeStatus::Offline);
   }
}

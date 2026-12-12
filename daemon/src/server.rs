//! Axum HTTP + SSE server with strict loopback/Tailscale separation,
//! constant-time bearer verification, and atomic JSON snapshot persistence.

use std::convert::Infallible;
use std::net::SocketAddr;
use std::path::Path;
use std::sync::Arc;
use std::time::Duration;

use axum::Router;
use axum::extract::{ConnectInfo, Query, State};
use axum::http::{HeaderMap, StatusCode};
use axum::response::sse::{Event, KeepAlive, Sse};
use axum::response::{IntoResponse, Json};
use axum::routing::get;
use futures_util::stream::{self, Stream};
use serde::Deserialize;
use subtle::ConstantTimeEq;
use tokio::sync::{RwLock, broadcast};
use tokio_stream::StreamExt;
use tokio_stream::wrappers::BroadcastStream;
use tracing::warn;

use crate::protocol::{HealthResponse, PeerTelemetry, SCHEMA_VERSION, VigiliaSnapshot};

/// Keep-alive comment emission interval in seconds for `/v1/stream` SSE connections.
const SSE_KEEP_ALIVE_INTERVAL_SECS: u64 = 15;

/// Shared daemon state served by HTTP and SSE handlers.
pub struct AppState {
   /// Latest complete snapshot.
   pub latest: RwLock<VigiliaSnapshot>,
   /// Broadcast channel emitting every updated snapshot.
   pub tx: broadcast::Sender<VigiliaSnapshot>,
   /// Optional shared bearer token required for non-localhost `/v1/peer`.
   pub peer_bearer_token: Option<String>,
   /// Opt-in flag allowing unauthenticated Tailscale `/v1/peer` requests.
   pub allow_unauthenticated_tailnet: bool,
}

/// Query string parameters for `/v1/snapshot` and `/v1/stream`.
#[derive(Debug, Default, Deserialize)]
pub struct SnapshotQuery {
   /// When true (`?redacted=1` or `?redacted=true`), apply Public/Redacted Mode.
   #[serde(default)]
   pub redacted: Option<String>,
}

impl SnapshotQuery {
   /// Returns `true` when the `redacted` query parameter enables Public/Redacted Mode.
   fn is_redacted(&self) -> bool {
      matches!(self.redacted.as_deref(), Some("1" | "true" | "TRUE" | "yes"))
   }
}

/// Builds the Axum [`Router`] for the localhost listener with `/healthz`, `/v1/snapshot`,
/// `/v1/stream`, and `/v1/peer` routes wired to `state`.
pub fn build_local_router(state: Arc<AppState>) -> Router {
   Router::new()
      .route("/healthz", get(healthz_handler))
      .route("/v1/snapshot", get(snapshot_handler))
      .route("/v1/stream", get(stream_handler))
      .route("/v1/peer", get(peer_handler))
      .with_state(state)
}

/// Builds the Axum [`Router`] for the Tailscale interface, exposing ONLY `/healthz` and `/v1/peer`
/// wired to `state`.
pub fn build_tailscale_router(state: Arc<AppState>) -> Router {
   Router::new().route("/healthz", get(healthz_handler)).route("/v1/peer", get(peer_handler)).with_state(state)
}

/// Verifies constant-time `Authorization: Bearer` header equality in `headers` against `expected_token`.
///
/// Returns `true` only when a valid bearer header is present and matches `expected_token` byte-for-byte.
#[must_use]
pub fn verify_bearer_header(headers: &HeaderMap, expected_token: &str) -> bool {
   let Some(raw) = headers.get(axum::http::header::AUTHORIZATION) else {
      return false;
   };
   let Ok(text) = raw.to_str() else {
      return false;
   };
   let Some(supplied) = text.strip_prefix("Bearer ").or_else(|| text.strip_prefix("bearer ")) else {
      return false;
   };
   bool::from(supplied.as_bytes().ct_eq(expected_token.as_bytes()))
}

/// Atomically writes serialized `snapshot` JSON to `path` via a sibling `.json.tmp` file + rename
/// for macOS sandbox fallback, logging warnings on directory errors and degrading silently on I/O failure.
pub async fn write_atomic_snapshot(path: &Path, snapshot: &VigiliaSnapshot) {
   let Some(parent) = path.parent() else {
      return;
   };
   if let Err(err) = tokio::fs::create_dir_all(parent).await {
      warn!(error = %err, "failed to create snapshot directory");
      return;
   }
   let Ok(bytes) = serde_json::to_vec(snapshot) else {
      return;
   };
   let tmp = path.with_extension("json.tmp");
   if tokio::fs::write(&tmp, &bytes).await.is_ok() {
      let _ = tokio::fs::rename(&tmp, path).await;
   }
}

/// Handles `GET /healthz` and returns daemon liveness, version, and protocol schema metadata.
async fn healthz_handler() -> Json<HealthResponse> {
   Json(HealthResponse {
      status: "ok".to_owned(),
      version: env!("CARGO_PKG_VERSION").to_owned(),
      schema_version: SCHEMA_VERSION,
   })
}

/// Handles `GET /v1/snapshot`, returning the latest [`VigiliaSnapshot`] from `state`
/// (optionally redacted when `query` requests Public/Redacted Mode).
async fn snapshot_handler(State(state): State<Arc<AppState>>, Query(query): Query<SnapshotQuery>) -> Json<VigiliaSnapshot> {
   let snap = state.latest.read().await.clone();
   if query.is_redacted() { Json(snap.into_redacted()) } else { Json(snap) }
}

/// Handles `GET /v1/stream`, emitting the current [`VigiliaSnapshot`] immediately followed by
/// live broadcast updates from `state` over Server-Sent Events with periodic keep-alives.
async fn stream_handler(State(state): State<Arc<AppState>>, Query(query): Query<SnapshotQuery>) -> Sse<impl Stream<Item = Result<Event, Infallible>>> {
   let redacted = query.is_redacted();
   let initial = {
      let snap = state.latest.read().await.clone();
      if redacted { snap.into_redacted() } else { snap }
   };

   let rx = state.tx.subscribe();
   let initial_stream = stream::once(async move {
      let data = serde_json::to_string(&initial).unwrap_or_else(|_| "{}".to_owned());
      Ok(Event::default().event("snapshot").data(data))
   });

   let live_stream = BroadcastStream::new(rx).filter_map(move |msg| {
      let snap = msg.ok()?;
      let payload = if redacted { snap.into_redacted() } else { snap };
      let data = serde_json::to_string(&payload).ok()?;
      Some(Ok(Event::default().event("snapshot").data(data)))
   });

   Sse::new(initial_stream.chain(live_stream)).keep_alive(KeepAlive::new().interval(Duration::from_secs(SSE_KEEP_ALIVE_INTERVAL_SECS)).text("keep-alive"))
}

/// Handles `GET /v1/peer`, enforcing bearer authentication on non-loopback `addr` requests
/// unless explicitly opted out, and returning compact [`PeerTelemetry`] from `state`.
async fn peer_handler(State(state): State<Arc<AppState>>, ConnectInfo(addr): ConnectInfo<SocketAddr>, headers: HeaderMap) -> impl IntoResponse {
   if !addr.ip().is_loopback() && !state.allow_unauthenticated_tailnet {
      match state.peer_bearer_token.as_deref() {
         Some(expected) if !expected.is_empty() && verify_bearer_header(&headers, expected) => {}
         _ => return StatusCode::UNAUTHORIZED.into_response(),
      }
   }

   let snap = state.latest.read().await.clone();
   let local = snap.local_node;
   let peer = PeerTelemetry {
      schema_version: SCHEMA_VERSION,
      generated_at: snap.generated_at,
      label: local.label,
      os: local.os,
      cpu_percent: local.cpu_percent,
      ram_percent: local.ram_percent,
      ram_used_gb: local.ram_used_gb,
      ram_total_gb: local.ram_total_gb,
      ram_activity_mbps: local.ram_activity_mbps,
      cpu_cores: local.cpu_cores,
      gpu_percent: local.gpu_percent,
      gpu_vram_gb: local.gpu_vram_gb,
      net_rx_mbps: local.net_rx_mbps,
      net_tx_mbps: local.net_tx_mbps,
      net_link_gbps: local.net_link_gbps,
      ssd_total_gb: local.ssd_total_gb,
      ssd_used_percent: local.ssd_used_percent,
      ssd_io_mbps: local.ssd_io_mbps,
      hdd_total_gb: local.hdd_total_gb,
      hdd_used_percent: local.hdd_used_percent,
      hdd_io_mbps: local.hdd_io_mbps,
      active_agents: local.active_agents,
      sparkline: local.sparkline,
      warning: local.warning,
      headline: local.headline,
      active_project: local.active_project,
   };

   (StatusCode::OK, Json(peer)).into_response()
}

/// Unit tests for HTTP endpoints and constant-time bearer header verification.
#[cfg(test)]
mod tests {
   use axum::body::Body;
   use axum::http::Request;
   use tower::ServiceExt;

   use super::*;
   use crate::demo::generate_demo_snapshot;

   /// Broadcast channel capacity used in server unit tests.
   const TEST_BROADCAST_CAPACITY: usize = 8;

   /// Number of bytes per kibibyte for test body size limits.
   const BYTES_PER_KIB: usize = 1_024;

   /// Maximum response body size (1 MiB) read during HTTP endpoint tests.
   const TEST_MAX_BODY_BYTES: usize = BYTES_PER_KIB * BYTES_PER_KIB;

   /// Builds a test [`AppState`] seeded with a demo snapshot, optional `token`, and `allow_unauth`.
   fn make_state(token: Option<&str>, allow_unauth: bool) -> Arc<AppState> {
      let (tx, _) = broadcast::channel(TEST_BROADCAST_CAPACITY);
      Arc::new(AppState {
         latest: RwLock::new(generate_demo_snapshot(1)),
         tx,
         peer_bearer_token: token.map(ToOwned::to_owned),
         allow_unauthenticated_tailnet: allow_unauth,
      })
   }

   /// Verifies [`verify_bearer_header`] accepts matching tokens and rejects mismatched tokens.
   #[test]
   fn bearer_verification_uses_constant_time_match() {
      let mut headers = HeaderMap::new();
      headers.insert(axum::http::header::AUTHORIZATION, "Bearer secret-fleet-key".parse().unwrap_or_else(|e| panic!("{e}")));
      assert!(verify_bearer_header(&headers, "secret-fleet-key"));
      assert!(!verify_bearer_header(&headers, "wrong-key"));
   }

   /// Verifies `/healthz` and `/v1/snapshot?redacted=1` return `200 OK` with expected payloads.
   #[tokio::test]
   async fn healthz_and_redacted_snapshot_endpoints_work() {
      let state = make_state(Some("tok"), false);
      let app = build_local_router(state);

      let resp = app
         .clone()
         .oneshot(Request::builder().uri("/healthz").body(Body::empty()).unwrap_or_else(|e| panic!("{e}")))
         .await
         .unwrap_or_else(|e| panic!("{e}"));
      assert_eq!(resp.status(), StatusCode::OK);

      let resp = app
         .oneshot(Request::builder().uri("/v1/snapshot?redacted=1").body(Body::empty()).unwrap_or_else(|e| panic!("{e}")))
         .await
         .unwrap_or_else(|e| panic!("{e}"));
      assert_eq!(resp.status(), StatusCode::OK);
      let body = axum::body::to_bytes(resp.into_body(), TEST_MAX_BODY_BYTES).await.unwrap_or_else(|e| panic!("{e}"));
      let snap: VigiliaSnapshot = serde_json::from_slice(&body).unwrap_or_else(|e| panic!("{e}"));
      assert!(snap.redacted);
   }
}

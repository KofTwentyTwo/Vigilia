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
   fn is_redacted(&self) -> bool {
      matches!(self.redacted.as_deref(), Some("1" | "true" | "TRUE" | "yes"))
   }
}

/// Builds the Axum router for the localhost listener (all endpoints enabled).
pub fn build_local_router(state: Arc<AppState>) -> Router {
   Router::new()
      .route("/healthz", get(healthz_handler))
      .route("/v1/snapshot", get(snapshot_handler))
      .route("/v1/stream", get(stream_handler))
      .route("/v1/peer", get(peer_handler))
      .with_state(state)
}

/// Builds the Axum router for the Tailscale interface (exposes ONLY `/healthz` and `/v1/peer`).
pub fn build_tailscale_router(state: Arc<AppState>) -> Router {
   Router::new().route("/healthz", get(healthz_handler)).route("/v1/peer", get(peer_handler)).with_state(state)
}

/// Verifies constant-time bearer authorization against `expected_token`.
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

/// Atomically writes `snapshot` to `path` (temp file + rename) for macOS sandbox fallback.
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

async fn healthz_handler() -> Json<HealthResponse> {
   Json(HealthResponse {
      status: "ok".to_owned(),
      version: env!("CARGO_PKG_VERSION").to_owned(),
      schema_version: SCHEMA_VERSION,
   })
}

async fn snapshot_handler(State(state): State<Arc<AppState>>, Query(query): Query<SnapshotQuery>) -> Json<VigiliaSnapshot> {
   let snap = state.latest.read().await.clone();
   if query.is_redacted() { Json(snap.into_redacted()) } else { Json(snap) }
}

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

   Sse::new(initial_stream.chain(live_stream)).keep_alive(KeepAlive::new().interval(Duration::from_secs(15)).text("keep-alive"))
}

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
      cpu_cores: local.cpu_cores,
      gpu_percent: local.gpu_percent,
      gpu_vram_gb: local.gpu_vram_gb,
      active_agents: local.active_agents,
      sparkline: local.sparkline,
      warning: local.warning,
      headline: local.headline,
      active_project: local.active_project,
   };

   (StatusCode::OK, Json(peer)).into_response()
}

#[cfg(test)]
mod tests {
   use axum::body::Body;
   use axum::http::Request;
   use tower::ServiceExt;

   use super::*;
   use crate::demo::generate_demo_snapshot;

   fn make_state(token: Option<&str>, allow_unauth: bool) -> Arc<AppState> {
      let (tx, _) = broadcast::channel(8);
      Arc::new(AppState {
         latest: RwLock::new(generate_demo_snapshot(1)),
         tx,
         peer_bearer_token: token.map(ToOwned::to_owned),
         allow_unauthenticated_tailnet: allow_unauth,
      })
   }

   #[test]
   fn bearer_verification_uses_constant_time_match() {
      let mut headers = HeaderMap::new();
      headers.insert(axum::http::header::AUTHORIZATION, "Bearer secret-fleet-key".parse().unwrap_or_else(|e| panic!("{e}")));
      assert!(verify_bearer_header(&headers, "secret-fleet-key"));
      assert!(!verify_bearer_header(&headers, "wrong-key"));
   }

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
      let body = axum::body::to_bytes(resp.into_body(), 1024 * 1024).await.unwrap_or_else(|e| panic!("{e}"));
      let snap: VigiliaSnapshot = serde_json::from_slice(&body).unwrap_or_else(|e| panic!("{e}"));
      assert!(snap.redacted);
   }
}

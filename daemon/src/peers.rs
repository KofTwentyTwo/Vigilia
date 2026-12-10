//! Bounded, non-overlapping remote Tailscale peer poller for `/v1/peer`.

use std::time::{Duration, Instant};

use reqwest::redirect::Policy;
use tracing::debug;

use crate::protocol::{NodeSource, NodeStatus, NodeTelemetry, PeerTelemetry};
use crate::scrubber::scrub_text;
use crate::tailscale::ResolvedPeerTarget;

/// Maximum accepted response body size from any remote peer (64 KiB).
pub const MAX_PEER_RESPONSE_BYTES: usize = 64 * 1024;

/// HTTP client configured strictly for read-only Tailscale peer polling.
pub struct PeerPoller {
   client: reqwest::Client,
}

impl Default for PeerPoller {
   fn default() -> Self {
      Self::new()
   }
}

impl PeerPoller {
   /// Builds a hardened HTTP client (3s timeout, no redirects).
   #[must_use]
   pub fn new() -> Self {
      let client = reqwest::Client::builder()
         .timeout(Duration::from_secs(3))
         .connect_timeout(Duration::from_secs(2))
         .redirect(Policy::none())
         .build()
         .unwrap_or_else(|_| reqwest::Client::new());
      Self { client }
   }

   /// Polls all resolved fleet peers concurrently and returns normalized `NodeTelemetry` cards.
   pub async fn poll_all(&self, targets: &[ResolvedPeerTarget], default_token: Option<&str>) -> Vec<NodeTelemetry> {
      let mut handles = Vec::with_capacity(targets.len());
      for target in targets {
         let target_cloned = target.clone();
         let token = target.bearer_token.as_deref().or(default_token).map(ToOwned::to_owned);
         let client = self.client.clone();
         handles.push(tokio::spawn(async move { poll_single_peer(&client, &target_cloned, token.as_deref()).await }));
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

/// Parses and validates a raw `/v1/peer` JSON response body (enforcing size cap).
///
/// # Errors
/// Returns an error if the payload exceeds `MAX_PEER_RESPONSE_BYTES` or fails JSON parsing.
pub fn parse_peer_response(bytes: &[u8]) -> Result<PeerTelemetry, String> {
   if bytes.len() > MAX_PEER_RESPONSE_BYTES {
      return Err("peer payload exceeded 64 KiB limit".to_owned());
   }
   serde_json::from_slice::<PeerTelemetry>(bytes).map_err(|err| err.to_string())
}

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
         if let Ok(body) = resp.bytes().await
            && let Ok(peer) = parse_peer_response(&body)
         {
            return NodeTelemetry {
               id: target.id.clone(),
               label: target.label.clone(),
               tailscale_ip: Some(host.clone()),
               os: peer.os,
               is_local: false,
               source: target.source,
               status: NodeStatus::Online,
               cpu_percent: peer.cpu_percent.clamp(0.0, 100.0),
               ram_percent: peer.ram_percent.clamp(0.0, 100.0),
               ram_used_gb: peer.ram_used_gb.max(0.0),
               ram_total_gb: peer.ram_total_gb.max(0.0),
               cpu_cores: peer.cpu_cores,
               gpu_percent: peer.gpu_percent.map(|g| g.clamp(0.0, 100.0)),
               gpu_vram_gb: peer.gpu_vram_gb.filter(|v| v.is_finite() && *v > 0.0),
               active_agents: peer.active_agents,
               latency_ms: Some(latency_ms),
               sparkline: peer.sparkline.into_iter().take(60).collect(),
               warning: peer.warning.map(|w| scrub_text(&w)),
               headline: peer.headline.map(|h| scrub_text(&h)),
               active_project: peer.active_project.map(|p| scrub_text(&p)),
               last_seen_at: Some(peer.generated_at),
            };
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
      cpu_cores: None,
      gpu_percent: None,
      gpu_vram_gb: None,
      active_agents: 0,
      latency_ms: None,
      sparkline: Vec::new(),
      warning: None,
      headline,
      active_project: None,
      last_seen_at: target.t3_last_reached_at.clone(),
   }
}

#[cfg(test)]
mod tests {
   use super::*;

   #[test]
   fn rejects_oversized_peer_payload() {
      let big = vec![b' '; MAX_PEER_RESPONSE_BYTES + 1];
      assert!(parse_peer_response(&big).is_err());
   }
}

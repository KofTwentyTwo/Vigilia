//! Tailscale status parser and T3 peer label → Tailscale IP resolver.

use std::collections::{HashMap, HashSet};
use std::net::{IpAddr, Ipv4Addr, ToSocketAddrs, UdpSocket};
use std::process::Command;

use serde_json::Value;

use crate::config::{DEFAULT_PORT, ManualPeerConfig};
use crate::protocol::{HostOs, NodeSource};
use crate::t3_reader::T3PeerLink;

/// Parsed Tailscale peer directory entry.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TailscalePeer {
   /// Tailscale short hostname (e.g., `dark-horse`).
   pub host_name: String,
   /// Primary IPv4 Tailscale IP (e.g., `100.83.9.85`).
   pub ip: String,
   /// Reported OS.
   pub os: HostOs,
   /// Whether Tailscale currently reports the peer online.
   pub online: bool,
}

/// Parsed output of `tailscale status --json`.
#[derive(Debug, Clone, Default)]
pub struct TailscaleStatus {
   /// Local machine's primary IPv4 Tailscale IP, if connected.
   pub self_ip: Option<String>,
   /// Local machine's Tailscale hostname, if available.
   pub self_hostname: Option<String>,
   /// All peers indexed by normalized label slug.
   pub peers_by_slug: HashMap<String, TailscalePeer>,
}

/// Resolved target peer ready for HTTP polling by `peers.rs`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ResolvedPeerTarget {
   /// Stable node ID.
   pub id: String,
   /// Display label.
   pub label: String,
   /// Discovery source (`T3Linked` or `Manual`).
   pub source: NodeSource,
   /// Resolved IP or hostname to poll, if known.
   pub host: Option<String>,
   /// Target Vigilia daemon port.
   pub port: u16,
   /// Optional per-peer bearer token override.
   pub bearer_token: Option<String>,
   /// Known OS hint from Tailscale.
   pub os_hint: HostOs,
   /// T3 Code `last_reached_at` fallback timestamp.
   pub t3_last_reached_at: Option<String>,
}

/// Normalizes a display label or hostname into a comparable slug
/// (e.g. `"Dark Horse"` → `"dark-horse"`, `"Dark_Horse.tail.ts.net"` → `"dark-horse"`).
#[must_use]
pub fn normalize_label(raw: &str) -> String {
   let first_segment = raw.split('.').next().unwrap_or(raw).trim();
   let mut out = String::with_capacity(first_segment.len());
   let mut prev_dash = false;
   for ch in first_segment.chars() {
      if ch.is_ascii_alphanumeric() {
         out.push(ch.to_ascii_lowercase());
         prev_dash = false;
      } else if !prev_dash && !out.is_empty() {
         out.push('-');
         prev_dash = true;
      }
   }
   out.trim_end_matches('-').to_owned()
}

/// Queries the local `tailscale status --json` CLI safely, falling back to
/// unprivileged UDP route probing against `100.100.100.100:53` (`Tailscale` `MagicDNS`)
/// when `tailscaled` is running under another user account.
#[must_use]
pub fn query_tailscale_status() -> TailscaleStatus {
   let mut status = Command::new("tailscale")
      .args(["status", "--json"])
      .output()
      .ok()
      .filter(|output| output.status.success())
      .and_then(|output| parse_tailscale_status_json(&String::from_utf8_lossy(&output.stdout)))
      .unwrap_or_default();

   if status.self_ip.is_none() {
      status.self_ip = probe_local_tailscale_ipv4();
   }
   status
}

/// Discovers the local `100.64.0.0/10` Tailscale IPv4 address without elevated
/// privileges by asking the OS routing table which source IP reaches `100.100.100.100`.
#[must_use]
pub fn probe_local_tailscale_ipv4() -> Option<String> {
   let socket = UdpSocket::bind((Ipv4Addr::UNSPECIFIED, 0)).ok()?;
   socket.connect((Ipv4Addr::new(100, 100, 100, 100), 53)).ok()?;
   if let IpAddr::V4(ip) = socket.local_addr().ok()?.ip()
      && is_tailscale_cgnat(ip)
   {
      return Some(ip.to_string());
   }
   None
}

/// Returns true if `ip` is inside the Tailscale CGNAT range (`100.64.0.0/10`).
#[must_use]
pub const fn is_tailscale_cgnat(ip: Ipv4Addr) -> bool {
   let octets = ip.octets();
   octets[0] == 100 && (octets[1] & 0b1100_0000) == 64
}

fn resolve_via_magic_dns(slug: &str, port: u16) -> Option<String> {
   let addrs = (slug, port).to_socket_addrs().ok()?;
   for addr in addrs {
      if let IpAddr::V4(ip) = addr.ip()
         && is_tailscale_cgnat(ip)
      {
         return Some(ip.to_string());
      }
   }
   None
}

/// Parses `tailscale status --json` output into a `TailscaleStatus`.
#[must_use]
pub fn parse_tailscale_status_json(json_str: &str) -> Option<TailscaleStatus> {
   let root: Value = serde_json::from_str(json_str).ok()?;
   let mut status = TailscaleStatus::default();

   if let Some(self_obj) = root.get("Self") {
      status.self_hostname = self_obj.get("HostName").and_then(Value::as_str).map(ToOwned::to_owned);
      status.self_ip = extract_ipv4(self_obj.get("TailscaleIPs"));
   }

   if let Some(peers_obj) = root.get("Peer").and_then(Value::as_object) {
      for peer_val in peers_obj.values() {
         let Some(host_name) = peer_val.get("HostName").and_then(Value::as_str) else {
            continue;
         };
         let Some(ip) = extract_ipv4(peer_val.get("TailscaleIPs")) else {
            continue;
         };
         let os = parse_os(peer_val.get("OS").and_then(Value::as_str).unwrap_or(""));
         let online = peer_val.get("Online").and_then(Value::as_bool).unwrap_or(false);

         let entry = TailscalePeer {
            host_name: host_name.to_owned(),
            ip,
            os,
            online,
         };
         status.peers_by_slug.insert(normalize_label(host_name), entry.clone());
         if let Some(dns) = peer_val.get("DNSName").and_then(Value::as_str) {
            status.peers_by_slug.insert(normalize_label(dns), entry);
         }
      }
   }

   Some(status)
}

/// Merges auto-discovered T3 Code peer links with optional manual `vigilia.toml` entries,
/// resolving Tailscale IPs by normalized label slug and deduplicating cleanly.
#[must_use]
pub fn resolve_fleet_peers(t3_links: &[T3PeerLink], manual_peers: &[ManualPeerConfig], ts: &TailscaleStatus) -> Vec<ResolvedPeerTarget> {
   let mut manual_by_slug: HashMap<String, &ManualPeerConfig> = HashMap::new();
   for peer in manual_peers {
      manual_by_slug.insert(normalize_label(&peer.label), peer);
   }

   let mut resolved = Vec::new();
   let mut seen_slugs: HashSet<String> = HashSet::new();

   for link in t3_links {
      let slug = normalize_label(&link.label);
      if !seen_slugs.insert(slug.clone()) {
         continue;
      }

      if let Some(override_cfg) = manual_by_slug.get(&slug) {
         let os_hint = ts.peers_by_slug.get(&slug).map_or(HostOs::Unknown, |p| p.os);
         resolved.push(ResolvedPeerTarget {
            id: link.environment_id.clone(),
            label: link.label.clone(),
            source: NodeSource::T3Linked,
            host: Some(override_cfg.host.clone()),
            port: override_cfg.port,
            bearer_token: override_cfg.bearer_token.clone(),
            os_hint,
            t3_last_reached_at: link.last_reached_at.clone(),
         });
      } else if let Some(ts_peer) = ts.peers_by_slug.get(&slug) {
         resolved.push(ResolvedPeerTarget {
            id: link.environment_id.clone(),
            label: link.label.clone(),
            source: NodeSource::T3Linked,
            host: Some(ts_peer.ip.clone()),
            port: DEFAULT_PORT,
            bearer_token: None,
            os_hint: ts_peer.os,
            t3_last_reached_at: link.last_reached_at.clone(),
         });
      } else {
         let dns_ip = resolve_via_magic_dns(&slug, DEFAULT_PORT);
         resolved.push(ResolvedPeerTarget {
            id: link.environment_id.clone(),
            label: link.label.clone(),
            source: NodeSource::T3Linked,
            host: dns_ip,
            port: DEFAULT_PORT,
            bearer_token: None,
            os_hint: HostOs::Unknown,
            t3_last_reached_at: link.last_reached_at.clone(),
         });
      }
   }

   for peer in manual_peers {
      let slug = normalize_label(&peer.label);
      if !seen_slugs.insert(slug.clone()) {
         continue;
      }
      let os_hint = ts.peers_by_slug.get(&slug).map_or(HostOs::Unknown, |p| p.os);
      resolved.push(ResolvedPeerTarget {
         id: format!("manual:{slug}"),
         label: peer.label.clone(),
         source: NodeSource::Manual,
         host: Some(peer.host.clone()),
         port: peer.port,
         bearer_token: peer.bearer_token.clone(),
         os_hint,
         t3_last_reached_at: None,
      });
   }

   resolved
}

fn extract_ipv4(ips_val: Option<&Value>) -> Option<String> {
   let arr = ips_val?.as_array()?;
   for item in arr {
      if let Some(ip_str) = item.as_str()
         && let Ok(IpAddr::V4(v4)) = ip_str.parse::<IpAddr>()
      {
         return Some(v4.to_string());
      }
   }
   None
}

fn parse_os(raw: &str) -> HostOs {
   match raw.to_ascii_lowercase().as_str() {
      "windows" => HostOs::Windows,
      "macos" | "darwin" => HostOs::Macos,
      "linux" => HostOs::Linux,
      _ => HostOs::Unknown,
   }
}

#[cfg(test)]
mod tests {
   use super::*;

   #[test]
   fn normalizes_labels_and_resolves_t3_plus_manual_peers() {
      assert_eq!(normalize_label("Dark Horse"), "dark-horse");
      assert_eq!(normalize_label("Dark-Horse.tail123.ts.net."), "dark-horse");

      let ts_json = r#"{
         "Self": {"HostName": "workstation", "TailscaleIPs": ["100.64.0.10", "fd7a::1"]},
         "Peer": {
            "k1": {"HostName": "Dark-Horse", "DNSName": "dark-horse.tail.ts.net.", "TailscaleIPs": ["100.83.9.85"], "OS": "macOS", "Online": true},
            "k2": {"HostName": "grogu", "TailscaleIPs": ["100.76.27.27"], "OS": "macOS", "Online": true}
         }
      }"#;
      let ts = parse_tailscale_status_json(ts_json).unwrap_or_else(|| panic!("valid ts json"));
      assert_eq!(ts.self_ip.as_deref(), Some("100.64.0.10"));

      let t3_links = vec![
         T3PeerLink {
            environment_id: "e1".to_owned(),
            label: "Dark Horse".to_owned(),
            last_reached_at: Some("2026-12-08T00:00:00Z".to_owned()),
            expires_at: None,
            fenced: false,
         },
         T3PeerLink {
            environment_id: "e2".to_owned(),
            label: "Darth".to_owned(),
            last_reached_at: None,
            expires_at: None,
            fenced: false,
         },
      ];
      let manual = vec![ManualPeerConfig {
         label: "Lore".to_owned(),
         host: "100.110.181.33".to_owned(),
         port: DEFAULT_PORT,
         bearer_token: None,
      }];

      let peers = resolve_fleet_peers(&t3_links, &manual, &ts);
      assert_eq!(peers.len(), 3);
      assert_eq!(peers[0].host.as_deref(), Some("100.83.9.85"));
      assert_eq!(peers[0].os_hint, HostOs::Macos);
      assert_eq!(peers[1].host, None);
      assert_eq!(peers[2].label, "Lore");
      assert_eq!(peers[2].source, NodeSource::Manual);
   }
}

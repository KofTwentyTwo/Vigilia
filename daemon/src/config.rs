//! Configuration model and `vigilia.toml` loader/generator.

use std::fs;
use std::path::{Path, PathBuf};

use anyhow::{Context, Result};
use serde::{Deserialize, Serialize};

/// Default HTTP/SSE listening port for `vigilia-daemon`.
pub const DEFAULT_PORT: u16 = 19773;

/// Default local `LiteLLM` gateway base URL (disabled until opted in).
pub const DEFAULT_LLM_BASE_URL: &str = "http://100.110.181.33:14001/v1";

/// Root configuration loaded from `vigilia.toml`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
pub struct VigiliaConfig {
   /// Listening port on `127.0.0.1` and the local Tailscale interface.
   pub port: u16,
   /// Optional display label override for this machine (defaults to system hostname).
   pub host_label: Option<String>,
   /// Optional path override to T3 Code's user data directory (containing `statev2.sqlite`).
   pub t3_data_dir: Option<PathBuf>,
   /// Optional path where an atomic JSON snapshot is written for sandboxed macOS fallback.
   pub snapshot_file: Option<PathBuf>,
   /// Shared bearer token required on remote Tailscale `/v1/peer` requests.
   pub peer_bearer_token: Option<String>,
   /// Explicit opt-in to allow unauthenticated `/v1/peer` requests over Tailscale.
   pub allow_unauthenticated_tailnet: bool,
   /// Idle threshold in seconds before entering Night Watch mode (default 300s / 5m).
   pub night_watch_idle_seconds: u64,
   /// Optional local-LLM mission digest settings.
   pub llm: LlmConfig,
   /// Optional manual peer definitions and T3 label → Tailscale address overrides.
   #[serde(default)]
   pub peers: Vec<ManualPeerConfig>,
}

/// Optional OpenAI-compatible local-LLM digest configuration.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
pub struct LlmConfig {
   /// Disabled by default so first launch is deterministic with zero inference calls.
   pub enabled: bool,
   /// OpenAI-compatible base URL (e.g. `http://100.110.181.33:14001/v1`).
   pub base_url: String,
   /// Model identifier to request (e.g. `qwen3.8-flash-next`).
   pub model: String,
   /// Optional API key / bearer token for the LLM gateway.
   pub api_key: Option<String>,
   /// Minimum cooldown between LLM calls in seconds (default 45s).
   pub cooldown_seconds: u64,
   /// Hard HTTP timeout in milliseconds (default 4000ms).
   pub timeout_ms: u64,
}

/// Manual peer entry or Tailscale address override for a T3 peer label.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ManualPeerConfig {
   /// Human display label (matches T3 `peer_environment_links.label` for overrides).
   pub label: String,
   /// Hostname or Tailscale IP (e.g. `100.110.181.33` or `lore`).
   pub host: String,
   /// Peer Vigilia daemon port (defaults to `19773`).
   #[serde(default = "default_port")]
   pub port: u16,
   /// Optional per-peer bearer token override (falls back to global `peer_bearer_token`).
   pub bearer_token: Option<String>,
}

const fn default_port() -> u16 {
   DEFAULT_PORT
}

impl Default for LlmConfig {
   fn default() -> Self {
      Self {
         enabled: false,
         base_url: DEFAULT_LLM_BASE_URL.to_owned(),
         model: "qwen3.8-flash-next".to_owned(),
         api_key: None,
         cooldown_seconds: 45,
         timeout_ms: 4000,
      }
   }
}

impl Default for VigiliaConfig {
   fn default() -> Self {
      Self {
         port: DEFAULT_PORT,
         host_label: None,
         t3_data_dir: None,
         snapshot_file: default_snapshot_file_path(),
         peer_bearer_token: None,
         allow_unauthenticated_tailnet: false,
         night_watch_idle_seconds: 300,
         llm: LlmConfig::default(),
         peers: Vec::new(),
      }
   }
}

impl VigiliaConfig {
   /// Returns the platform-appropriate default configuration directory (`~/.config/vigilia`
   /// or `%APPDATA%\Vigilia` / `~/Library/Application Support/Vigilia`).
   #[must_use]
   pub fn default_config_path() -> PathBuf {
      let base = dirs::config_dir().unwrap_or_else(|| PathBuf::from("."));
      base.join("Vigilia").join("vigilia.toml")
   }

   /// Resolves the T3 Code `statev2.sqlite` path.
   #[must_use]
   pub fn t3_sqlite_path(&self) -> PathBuf {
      if let Some(dir) = &self.t3_data_dir {
         return dir.join("statev2.sqlite");
      }
      let home = dirs::home_dir().unwrap_or_else(|| PathBuf::from("."));
      home.join(".t3").join("userdata").join("statev2.sqlite")
   }

   /// Loads `vigilia.toml` from `path`, creating a documented default template if absent.
   ///
   /// # Errors
   /// Returns an error if reading, writing the default template, or parsing TOML fails.
   pub fn load_or_create(path: &Path) -> Result<Self> {
      if !path.exists() {
         if let Some(parent) = path.parent() {
            fs::create_dir_all(parent).with_context(|| format!("failed to create config dir {}", parent.display()))?;
         }
         fs::write(path, default_toml_template()).with_context(|| format!("failed to write default config {}", path.display()))?;
         return Ok(Self::default());
      }
      let raw = fs::read_to_string(path).with_context(|| format!("failed to read config {}", path.display()))?;
      let parsed: Self = toml::from_str(&raw).with_context(|| format!("failed to parse TOML config {}", path.display()))?;
      Ok(parsed)
   }
}

/// Returns the default atomic snapshot path for macOS sandbox fallback.
#[must_use]
pub fn default_snapshot_file_path() -> Option<PathBuf> {
   dirs::data_local_dir().map(|d| d.join("Vigilia").join("snapshot.json"))
}

/// Renders the documented starter `vigilia.toml` template.
#[must_use]
pub fn default_toml_template() -> &'static str {
   r#"# Vigilia Telemetry Daemon Configuration
port = 19773
night_watch_idle_seconds = 300

# Security: Vigilia binds strictly to 127.0.0.1 + your Tailscale IP (never 0.0.0.0).
# Remote Tailscale peers must supply this shared bearer token unless you explicitly
# set allow_unauthenticated_tailnet = true.
# peer_bearer_token = "replace-with-shared-fleet-token"
allow_unauthenticated_tailnet = false

# Optional overrides:
# host_label = "Workstation"
# t3_data_dir = "/path/to/.t3/userdata"

[llm]
# Opt-in debounced local-LLM mission headline digest (deterministic templates when false).
enabled = false
base_url = "http://100.110.181.33:14001/v1"
model = "qwen3.8-flash-next"
cooldown_seconds = 45
timeout_ms = 4000
# api_key = ""

# Optional manual peers or T3 peer label -> Tailscale host overrides:
# [[peers]]
# label = "Lore"
# host = "100.110.181.33"
# port = 19773
"#
}

#[cfg(test)]
mod tests {
   use super::*;

   #[test]
   fn default_template_parses_cleanly() {
      let parsed: VigiliaConfig = toml::from_str(default_toml_template()).unwrap_or_else(|e| panic!("{e}"));
      assert_eq!(parsed.port, DEFAULT_PORT);
      assert!(!parsed.llm.enabled);
      assert_eq!(parsed.llm.base_url, DEFAULT_LLM_BASE_URL);
      assert!(!parsed.allow_unauthenticated_tailnet);
   }

   #[test]
   fn load_or_create_creates_template_and_reloads() {
      let dir = tempfile::tempdir().unwrap_or_else(|e| panic!("{e}"));
      let cfg_path = dir.path().join("vigilia.toml");
      let first = VigiliaConfig::load_or_create(&cfg_path).unwrap_or_else(|e| panic!("{e}"));
      assert!(cfg_path.exists());
      let second = VigiliaConfig::load_or_create(&cfg_path).unwrap_or_else(|e| panic!("{e}"));
      assert_eq!(first.port, second.port);
      assert_eq!(first.llm.enabled, second.llm.enabled);
   }
}

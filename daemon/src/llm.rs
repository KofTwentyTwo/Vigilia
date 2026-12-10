//! Hybrid Mission Spotlight headline synthesizer: deterministic templates +
//! optional change-triggered local-LLM digest (45s cooldown, 4s timeout).

use std::collections::hash_map::DefaultHasher;
use std::hash::{Hash, Hasher};
use std::time::{Duration, Instant};

use reqwest::redirect::Policy;
use serde::{Deserialize, Serialize};
use tracing::debug;

use crate::config::LlmConfig;
use crate::protocol::{HeadlineSource, OpsEvent, ThreadSummary};
use crate::scrubber::scrub_text;

/// Lower clamp for configured LLM HTTP request timeout in milliseconds.
const MIN_LLM_TIMEOUT_MS: u64 = 500;

/// Upper clamp for configured LLM HTTP request timeout in milliseconds.
const MAX_LLM_TIMEOUT_MS: u64 = 10_000;

/// TCP/TLS connection timeout in milliseconds for local LLM requests.
const LLM_CONNECT_TIMEOUT_MS: u64 = 1_500;

/// Lower bound in seconds for cooldown between consecutive LLM digest calls.
const MIN_LLM_COOLDOWN_SECONDS: u64 = 10;

/// Fixed message array length sent to the chat completions endpoint (system + user).
const CHAT_REQUEST_MESSAGE_COUNT: usize = 2;

/// Maximum completion token budget requested for one-line mission headlines.
const DIGEST_MAX_TOKENS: u32 = 48;

/// Sampling temperature used for concise deterministic mission headlines.
const DIGEST_TEMPERATURE: f32 = 0.2;

/// Maximum number of active threads included in the LLM digest prompt.
const PROMPT_MAX_THREADS: usize = 3;

/// Maximum number of recent ops events included in the LLM digest prompt.
const PROMPT_MAX_OPS: usize = 5;

/// Maximum number of active threads included in the activity deduplication hash.
const HASH_MAX_THREADS: usize = 4;

/// Maximum number of recent ops events included in the activity deduplication hash.
const HASH_MAX_OPS: usize = 5;

/// Stateful mission digest engine with state-hash deduplication and cooldown.
pub struct MissionDigestEngine {
   cfg: LlmConfig,
   client: reqwest::Client,
   last_state_hash: u64,
   last_llm_call: Option<Instant>,
   cached_llm_headline: Option<String>,
}

/// Request payload serialized to an `OpenAI`-compatible `/chat/completions` endpoint.
#[derive(Serialize)]
struct ChatRequest<'a> {
   model: &'a str,
   max_tokens: u32,
   temperature: f32,
   messages: [ChatMessage<'a>; CHAT_REQUEST_MESSAGE_COUNT],
}

/// Single role/content turn inside a [`ChatRequest`].
#[derive(Serialize)]
struct ChatMessage<'a> {
   role: &'a str,
   content: String,
}

/// Deserialized response envelope returned by `/chat/completions`.
#[derive(Deserialize)]
struct ChatResponse {
   choices: Vec<ChatChoice>,
}

/// Single completion candidate inside a [`ChatResponse`].
#[derive(Deserialize)]
struct ChatChoice {
   message: ChatChoiceMessage,
}

/// Assistant message text inside a [`ChatChoice`].
#[derive(Deserialize)]
struct ChatChoiceMessage {
   content: String,
}

impl MissionDigestEngine {
   /// Builds a new [`MissionDigestEngine`] from `[llm]` `cfg`, clamping HTTP timeouts and
   /// disabling redirects for predictable local-gateway calls.
   #[must_use]
   pub fn new(cfg: LlmConfig) -> Self {
      let timeout = Duration::from_millis(cfg.timeout_ms.clamp(MIN_LLM_TIMEOUT_MS, MAX_LLM_TIMEOUT_MS));
      let client = reqwest::Client::builder()
         .timeout(timeout)
         .connect_timeout(Duration::from_millis(LLM_CONNECT_TIMEOUT_MS))
         .redirect(Policy::none())
         .build()
         .unwrap_or_else(|_| reqwest::Client::new());
      Self {
         cfg,
         client,
         last_state_hash: 0,
         last_llm_call: None,
         cached_llm_headline: None,
      }
   }

   /// Produces the current Mission Spotlight headline and its [`HeadlineSource`] from
   /// `active_threads`, `recent_ops`, and `active_agent_count`.
   ///
   /// Never calls the LLM when idle or when `llm.enabled == false`, falling back to
   /// [`deterministic_headline`] if cooldown has not elapsed or the gateway fails.
   pub async fn synthesize(&mut self, active_threads: &[ThreadSummary], recent_ops: &[OpsEvent], active_agent_count: u32) -> (String, HeadlineSource) {
      if active_threads.is_empty() {
         self.cached_llm_headline = None;
         return ("NIGHT WATCH · All T3 agents standing by".to_owned(), HeadlineSource::Standby);
      }

      let fallback = deterministic_headline(active_threads, recent_ops, active_agent_count);
      if !self.cfg.enabled {
         return (fallback, HeadlineSource::Template);
      }

      let state_hash = hash_activity(active_threads, recent_ops);
      let cooldown = Duration::from_secs(self.cfg.cooldown_seconds.max(MIN_LLM_COOLDOWN_SECONDS));
      let cooldown_elapsed = self.last_llm_call.is_none_or(|t| t.elapsed() >= cooldown);

      if state_hash == self.last_state_hash
         && let Some(cached) = &self.cached_llm_headline
      {
         return (cached.clone(), HeadlineSource::Llm);
      }

      if !cooldown_elapsed {
         if let Some(cached) = &self.cached_llm_headline {
            return (cached.clone(), HeadlineSource::Llm);
         }
         return (fallback, HeadlineSource::Template);
      }

      self.last_llm_call = Some(Instant::now());
      match self.call_llm(active_threads, recent_ops).await {
         Some(summary) => {
            self.last_state_hash = state_hash;
            self.cached_llm_headline = Some(summary.clone());
            (summary, HeadlineSource::Llm)
         }
         None => (fallback, HeadlineSource::Template),
      }
   }

   /// Sends a bounded completion request summarizing `threads` and `ops` to the configured LLM gateway.
   ///
   /// Returns a secret-scrubbed single-line headline on HTTP success, or `None` on network,
   /// HTTP status, JSON decode, or empty-response failure.
   async fn call_llm(&self, threads: &[ThreadSummary], ops: &[OpsEvent]) -> Option<String> {
      let prompt = build_digest_prompt(threads, ops);
      let url = format!("{}/chat/completions", self.cfg.base_url.trim_end_matches('/'));
      let body = ChatRequest {
         model: &self.cfg.model,
         max_tokens: DIGEST_MAX_TOKENS,
         temperature: DIGEST_TEMPERATURE,
         messages: [
            ChatMessage {
               role: "system",
               content: "Summarize active software engineering work in one crisp tactical mission-control line (max 95 chars, no quotes, no markdown).".to_owned(),
            },
            ChatMessage { role: "user", content: prompt },
         ],
      };

      let mut req = self.client.post(&url).json(&body);
      if let Some(key) = &self.cfg.api_key
         && !key.is_empty()
      {
         req = req.bearer_auth(key);
      }

      let resp = req.send().await.ok()?;
      if !resp.status().is_success() {
         debug!(status = %resp.status(), "local LLM digest returned non-200");
         return None;
      }
      let parsed: ChatResponse = resp.json().await.ok()?;
      let text = parsed.choices.first()?.message.content.trim();
      if text.is_empty() { None } else { Some(scrub_text(text)) }
   }
}

/// Synthesizes a deterministic, secret-scrubbed zero-LLM fallback headline from
/// `active_threads`, `recent_ops`, and `active_agent_count`.
///
/// Returns a Night Watch standby string when `active_threads` is empty.
#[must_use]
pub fn deterministic_headline(active_threads: &[ThreadSummary], recent_ops: &[OpsEvent], active_agent_count: u32) -> String {
   let Some(primary) = active_threads.first() else {
      return "NIGHT WATCH · All T3 agents standing by".to_owned();
   };

   let branch_tag = primary.branch.as_deref().map_or_else(String::new, |b| format!(" ({b})"));
   let agent_word = if active_agent_count == 1 { "agent" } else { "agents" };
   let tail = recent_ops.first().map_or_else(|| primary.title.clone(), |op| format!("{:?} {}", op.verb, op.summary));

   scrub_text(&format!("ACTIVE · {}{} · {} {} · {}", primary.project, branch_tag, active_agent_count, agent_word, tail))
}

/// Formats up to [`PROMPT_MAX_THREADS`] active `threads` and [`PROMPT_MAX_OPS`] recent `ops`
/// into a compact newline-delimited prompt body for the local LLM.
fn build_digest_prompt(threads: &[ThreadSummary], ops: &[OpsEvent]) -> String {
   let mut lines = Vec::new();
   for t in threads.iter().take(PROMPT_MAX_THREADS) {
      lines.push(format!("Thread [{}]: {} ({})", t.project, t.title, t.status));
   }
   for op in ops.iter().take(PROMPT_MAX_OPS) {
      lines.push(format!("{:?} [{}]: {}", op.verb, op.project, op.summary));
   }
   lines.join("\n")
}

/// Computes a deterministic 64-bit state hash across the leading `threads` and `ops`
/// so unchanged activity reuses the cached LLM headline without another inference call.
fn hash_activity(threads: &[ThreadSummary], ops: &[OpsEvent]) -> u64 {
   let mut hasher = DefaultHasher::new();
   for t in threads.iter().take(HASH_MAX_THREADS) {
      t.thread_id.hash(&mut hasher);
      t.title.hash(&mut hasher);
      t.status.hash(&mut hasher);
   }
   for op in ops.iter().take(HASH_MAX_OPS) {
      op.id.hash(&mut hasher);
   }
   hasher.finish()
}

/// Unit tests for deterministic headlines and disabled-LLM fallback behavior.
#[cfg(test)]
mod tests {
   use super::*;
   use crate::protocol::{OpsStatus, OpsVerb};

   /// Active agent count fixture used to verify pluralization in deterministic headlines.
   const TEST_ACTIVE_AGENT_COUNT: u32 = 2;

   /// Verifies that [`deterministic_headline`] includes project, branch, agent count, and latest op.
   #[test]
   fn deterministic_headline_formats_active_thread() {
      let threads = vec![ThreadSummary {
         thread_id: "t1".to_owned(),
         title: "Build HUD".to_owned(),
         project: "Vigilia".to_owned(),
         branch: Some("main".to_owned()),
         status: "running".to_owned(),
         provider: "antigravity".to_owned(),
         model: Some("gemini".to_owned()),
         active_subagents: 1,
         updated_at: "2026-12-08T00:00:00Z".to_owned(),
      }];
      let ops = vec![OpsEvent {
         id: "e1".to_owned(),
         timestamp: "2026-12-08T00:00:00Z".to_owned(),
         verb: OpsVerb::Exec,
         status: OpsStatus::Running,
         project: "Vigilia".to_owned(),
         summary: "cargo test".to_owned(),
      }];

      let line = deterministic_headline(&threads, &ops, TEST_ACTIVE_AGENT_COUNT);
      assert!(line.contains("Vigilia (main)"));
      assert!(line.contains("2 agents"));
      assert!(line.contains("cargo test"));
   }

   /// Verifies that [`MissionDigestEngine::synthesize`] returns standby output when idle and LLM is disabled.
   #[tokio::test]
   async fn disabled_llm_returns_template_or_standby() {
      let mut engine = MissionDigestEngine::new(LlmConfig::default());
      let (standby, src) = engine.synthesize(&[], &[], 0).await;
      assert_eq!(src, HeadlineSource::Standby);
      assert!(standby.contains("NIGHT WATCH"));
   }
}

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

/// Stateful mission digest engine with state-hash deduplication and cooldown.
pub struct MissionDigestEngine {
   cfg: LlmConfig,
   client: reqwest::Client,
   last_state_hash: u64,
   last_llm_call: Option<Instant>,
   cached_llm_headline: Option<String>,
}

#[derive(Serialize)]
struct ChatRequest<'a> {
   model: &'a str,
   max_tokens: u32,
   temperature: f32,
   messages: [ChatMessage<'a>; 2],
}

#[derive(Serialize)]
struct ChatMessage<'a> {
   role: &'a str,
   content: String,
}

#[derive(Deserialize)]
struct ChatResponse {
   choices: Vec<ChatChoice>,
}

#[derive(Deserialize)]
struct ChatChoice {
   message: ChatChoiceMessage,
}

#[derive(Deserialize)]
struct ChatChoiceMessage {
   content: String,
}

impl MissionDigestEngine {
   /// Builds a new mission digest engine from `[llm]` configuration.
   #[must_use]
   pub fn new(cfg: LlmConfig) -> Self {
      let timeout = Duration::from_millis(cfg.timeout_ms.clamp(500, 10_000));
      let client = reqwest::Client::builder()
         .timeout(timeout)
         .connect_timeout(Duration::from_millis(1500))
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

   /// Produces the current Mission Spotlight headline + source.
   /// Never calls the LLM when idle or when `llm.enabled == false`.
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
      let cooldown = Duration::from_secs(self.cfg.cooldown_seconds.max(10));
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

   async fn call_llm(&self, threads: &[ThreadSummary], ops: &[OpsEvent]) -> Option<String> {
      let prompt = build_digest_prompt(threads, ops);
      let url = format!("{}/chat/completions", self.cfg.base_url.trim_end_matches('/'));
      let body = ChatRequest {
         model: &self.cfg.model,
         max_tokens: 48,
         temperature: 0.2,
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

/// Deterministic zero-LLM fallback headline synthesized from active T3 threads & ops.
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

fn build_digest_prompt(threads: &[ThreadSummary], ops: &[OpsEvent]) -> String {
   let mut lines = Vec::new();
   for t in threads.iter().take(3) {
      lines.push(format!("Thread [{}]: {} ({})", t.project, t.title, t.status));
   }
   for op in ops.iter().take(5) {
      lines.push(format!("{:?} [{}]: {}", op.verb, op.project, op.summary));
   }
   lines.join("\n")
}

fn hash_activity(threads: &[ThreadSummary], ops: &[OpsEvent]) -> u64 {
   let mut hasher = DefaultHasher::new();
   for t in threads.iter().take(4) {
      t.thread_id.hash(&mut hasher);
      t.title.hash(&mut hasher);
      t.status.hash(&mut hasher);
   }
   for op in ops.iter().take(5) {
      op.id.hash(&mut hasher);
   }
   hasher.finish()
}

#[cfg(test)]
mod tests {
   use super::*;
   use crate::protocol::{OpsStatus, OpsVerb};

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

      let line = deterministic_headline(&threads, &ops, 2);
      assert!(line.contains("Vigilia (main)"));
      assert!(line.contains("2 agents"));
      assert!(line.contains("cargo test"));
   }

   #[tokio::test]
   async fn disabled_llm_returns_template_or_standby() {
      let mut engine = MissionDigestEngine::new(LlmConfig::default());
      let (standby, src) = engine.synthesize(&[], &[], 0).await;
      assert_eq!(src, HeadlineSource::Standby);
      assert!(standby.contains("NIGHT WATCH"));
   }
}

//! Core library for `vigilia-daemon`: protocol models, always-on secret scrubbing,
//! read-only T3 Code `SQLite` ingestion, OS metrics, Tailscale resolution, LLM digest,
//! and hardened HTTP/SSE serving.

pub mod config;
pub mod demo;
pub mod llm;
pub mod metrics;
pub mod peers;
pub mod protocol;
pub mod scrubber;
pub mod server;
pub mod t3_reader;
pub mod tailscale;

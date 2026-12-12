//! Strictly read-only WAL `SQLite` reader for T3 Code's `statev2.sqlite`.

use std::collections::{HashMap, HashSet, VecDeque};
use std::path::Path;
use std::time::Duration;

use chrono::{DateTime, Utc};
use rusqlite::{Connection, OpenFlags, params};
use serde_json::Value;
use tracing::warn;

use crate::protocol::{CompletedTask, MAX_OPS_EVENTS, OpsEvent, OpsStatus, OpsVerb, ThreadSummary};
use crate::scrubber::{scrub_path, scrub_text};

/// `SQLite` busy timeout in milliseconds when reading T3 Code's WAL database concurrently.
const SQLITE_BUSY_TIMEOUT_MS: u64 = 250;

/// Maximum rows fetched per incremental `turn_items` poll after initial bootstrap.
const INCREMENTAL_OPS_QUERY_LIMIT: i64 = 80;

/// Maximum rows fetched during the initial bootstrap `turn_items` query.
const INITIAL_OPS_QUERY_LIMIT: i64 = 40;

/// Upper bound on tracked `(item_id -> signature)` deduplication entries before clearing.
const MAX_SEEN_ITEM_IDS: usize = 2_000;

/// Maximum active threads returned per poll from `orchestration_v2_projection_runs`.
const MAX_ACTIVE_THREADS_LIMIT: i64 = 8;

/// Maximum candidate completed rows queried prior to thread deduplication.
const RECENT_COMPLETED_QUERY_LIMIT: i64 = 28;

/// Maximum deduplicated recent completed tasks retained for Night Watch display and satellite parcel decay hydration.
const MAX_RECENT_COMPLETED_TASKS: usize = 7;

/// Column index for `turn_item_id` in `map_raw_item_row`.
const COL_ITEM_ID: usize = 0;
/// Column index for `thread_id` in `map_raw_item_row`.
const COL_ITEM_THREAD_ID: usize = 1;
/// Column index for `type` in `map_raw_item_row`.
const COL_ITEM_TYPE: usize = 2;
/// Column index for `status` in `map_raw_item_row`.
const COL_ITEM_STATUS: usize = 3;
/// Column index for `updated_at` in `map_raw_item_row`.
const COL_ITEM_UPDATED_AT: usize = 4;
/// Column index for `payload_json` in `map_raw_item_row`.
const COL_ITEM_PAYLOAD_JSON: usize = 5;

/// Column index for `environment_id` in `read_peer_links`.
const COL_PEER_ENV_ID: usize = 0;
/// Column index for `label` in `read_peer_links`.
const COL_PEER_LABEL: usize = 1;
/// Column index for `last_reached_at` in `read_peer_links`.
const COL_PEER_LAST_REACHED_AT: usize = 2;
/// Column index for `expires_at` in `read_peer_links`.
const COL_PEER_EXPIRES_AT: usize = 3;
/// Column index for `fenced` in `read_peer_links`.
const COL_PEER_FENCED: usize = 4;

/// Column index for `thread_id` in `read_active_threads`.
const COL_THREAD_ID: usize = 0;
/// Column index for `project_id` in `read_active_threads`.
const COL_THREAD_PROJECT_ID: usize = 1;
/// Column index for `title` in `read_active_threads`.
const COL_THREAD_TITLE: usize = 2;
/// Column index for `default_provider` in `read_active_threads`.
const COL_THREAD_DEFAULT_PROVIDER: usize = 3;
/// Column index for `updated_at` in `read_active_threads`.
const COL_THREAD_UPDATED_AT: usize = 4;
/// Column index for `payload_json` in `read_active_threads`.
const COL_THREAD_PAYLOAD_JSON: usize = 5;
/// Column index for `r.status` in `read_active_threads`.
const COL_RUN_STATUS: usize = 6;
/// Column index for `r.provider` in `read_active_threads`.
const COL_RUN_PROVIDER: usize = 7;

/// Column index for `t.thread_id` in `read_recent_completed`.
const COL_COMPLETED_THREAD_ID: usize = 0;
/// Column index for `t.title` in `read_recent_completed`.
const COL_COMPLETED_TITLE: usize = 1;
/// Column index for `t.project_id` in `read_recent_completed`.
const COL_COMPLETED_PROJECT_ID: usize = 2;
/// Column index for `r.completed_at` in `read_recent_completed`.
const COL_COMPLETED_AT: usize = 3;

/// Discovered T3 Code peer link from `peer_environment_links`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct T3PeerLink {
   /// Environment UUID from T3 Code.
   pub environment_id: String,
   /// Human display label (e.g., `"Dark Horse"`, `"Grogu"`).
   pub label: String,
   /// Last reached RFC 3339 timestamp, if recorded.
   pub last_reached_at: Option<String>,
   /// Expiration timestamp, if recorded.
   pub expires_at: Option<String>,
   /// True if link is fenced/inactive.
   pub fenced: bool,
}

/// Snapshot extracted from T3 Code's local `statev2.sqlite`.
#[derive(Debug, Clone, Default)]
pub struct T3StateSnapshot {
   /// Currently active threads (running, queued, preparing, waiting).
   pub active_threads: Vec<ThreadSummary>,
   /// Total count of active runs and subagents across all threads.
   pub active_agent_count: u32,
   /// Up to 3 most recently completed tasks.
   pub recent_completed: Vec<CompletedTask>,
   /// Linked peer environments discovered from `peer_environment_links`.
   pub peer_links: Vec<T3PeerLink>,
   /// Recent high-signal engineering ops events (newest first).
   pub ops_events: Vec<OpsEvent>,
   /// Timestamp of most recent T3 Code activity (used to compute Night Watch idle duration).
   pub last_activity_at: Option<DateTime<Utc>>,
}

/// Stateful incremental reader for T3 Code's `SQLite` projection tables.
pub struct T3Reader {
   last_item_updated_at: Option<String>,
   ops_ring: VecDeque<OpsEvent>,
   seen_item_ids: HashMap<String, String>,
}

impl Default for T3Reader {
   /// Returns a freshly initialized [`T3Reader`] via [`T3Reader::new`].
   fn default() -> Self {
      Self::new()
   }
}

impl T3Reader {
   /// Creates a new incremental T3 Code `SQLite` reader with an empty bounded ops ring buffer.
   #[must_use]
   pub fn new() -> Self {
      Self {
         last_item_updated_at: None,
         ops_ring: VecDeque::with_capacity(MAX_OPS_EVENTS),
         seen_item_ids: HashMap::new(),
      }
   }

   /// Polls `sqlite_path` strictly read-only and returns the latest [`T3StateSnapshot`].
   ///
   /// Degrades gracefully to cached ops events and empty state if the database is absent or locked.
   pub fn poll(&mut self, sqlite_path: &Path) -> T3StateSnapshot {
      if !sqlite_path.exists() {
         return T3StateSnapshot {
            ops_events: self.ops_ring.iter().cloned().collect(),
            ..T3StateSnapshot::default()
         };
      }

      match self.poll_inner(sqlite_path) {
         Ok(snap) => snap,
         Err(err) => {
            warn!(error = %err, path = %sqlite_path.display(), "T3 Code SQLite read skipped");
            T3StateSnapshot {
               ops_events: self.ops_ring.iter().cloned().collect(),
               ..T3StateSnapshot::default()
            }
         }
      }
   }

   /// Opens `sqlite_path` in read-only `query_only` mode, reads projection tables, advances the
   /// incremental ops ring, and returns the assembled [`T3StateSnapshot`] or a `rusqlite::Error`.
   fn poll_inner(&mut self, sqlite_path: &Path) -> rusqlite::Result<T3StateSnapshot> {
      let flags = OpenFlags::SQLITE_OPEN_READ_ONLY | OpenFlags::SQLITE_OPEN_NO_MUTEX;
      let conn = Connection::open_with_flags(sqlite_path, flags)?;
      conn.busy_timeout(Duration::from_millis(SQLITE_BUSY_TIMEOUT_MS))?;
      conn.pragma_update(None, "query_only", true)?;

      let projects = read_projects(&conn).unwrap_or_default();
      let peer_links = read_peer_links(&conn).unwrap_or_default();
      let active_subagents_by_thread = read_active_subagents(&conn).unwrap_or_default();
      let active_threads = read_active_threads(&conn, &projects, &active_subagents_by_thread).unwrap_or_default();
      let recent_completed = read_recent_completed(&conn, &projects).unwrap_or_default();

      let total_subagents: u32 = active_subagents_by_thread.values().copied().sum();
      #[allow(clippy::cast_possible_truncation)]
      let active_agent_count = (active_threads.len() as u32).saturating_add(total_subagents);

      self.poll_incremental_ops(&conn, &projects);

      let last_activity_at = compute_last_activity(&active_threads, &self.ops_ring, &recent_completed);

      Ok(T3StateSnapshot {
         active_threads,
         active_agent_count,
         recent_completed,
         peer_links,
         ops_events: self.ops_ring.iter().cloned().collect(),
         last_activity_at,
      })
   }

   /// Queries new or updated `turn_items` rows from `conn` using `projects` for display labels,
   /// deduplicating seen items and pushing parsed [`OpsEvent`] values into `self.ops_ring`.
   fn poll_incremental_ops(&mut self, conn: &Connection, projects: &HashMap<String, String>) {
      let thread_projects = read_thread_project_map(conn, projects).unwrap_or_default();

      let query = if self.last_item_updated_at.is_some() {
         "SELECT turn_item_id, thread_id, type, status, updated_at, payload_json \
          FROM orchestration_v2_projection_turn_items \
          WHERE updated_at >= ?1 \
            AND type IN ('file_change', 'command_execution', 'dynamic_tool', 'subagent', 'checkpoint', 'error', 'web_search') \
          ORDER BY updated_at ASC \
          LIMIT ?2"
      } else {
         "SELECT turn_item_id, thread_id, type, status, updated_at, payload_json \
          FROM ( \
             SELECT turn_item_id, thread_id, type, status, updated_at, payload_json \
             FROM orchestration_v2_projection_turn_items \
             WHERE type IN ('file_change', 'command_execution', 'dynamic_tool', 'subagent', 'checkpoint', 'error', 'web_search') \
             ORDER BY updated_at DESC \
             LIMIT ?1 \
          ) ORDER BY updated_at ASC"
      };

      let Ok(mut stmt) = conn.prepare(query) else {
         return;
      };

      let rows_result = if let Some(watermark) = &self.last_item_updated_at {
         stmt.query_map(params![watermark, INCREMENTAL_OPS_QUERY_LIMIT], map_raw_item_row)
      } else {
         stmt.query_map([INITIAL_OPS_QUERY_LIMIT], map_raw_item_row)
      };

      let Ok(rows) = rows_result else {
         return;
      };

      for row in rows.flatten() {
         let (item_id, thread_id, item_type, status, updated_at, payload_json) = row;
         let dedupe_sig = format!("{status}:{updated_at}");
         if self.seen_item_ids.get(&item_id).is_some_and(|prev| prev == &dedupe_sig) {
            continue;
         }
         self.seen_item_ids.insert(item_id.clone(), dedupe_sig);
         if self.seen_item_ids.len() > MAX_SEEN_ITEM_IDS {
            self.seen_item_ids.clear();
         }

         let project = thread_projects.get(&thread_id).cloned().unwrap_or_else(|| "T3".to_owned());

         if let Some(event) = parse_turn_item_payload(&item_id, &item_type, &status, &updated_at, &project, &payload_json) {
            self.ops_ring.push_front(event);
            while self.ops_ring.len() > MAX_OPS_EVENTS {
               let _ = self.ops_ring.pop_back();
            }
         }

         self.last_item_updated_at = Some(updated_at);
      }
   }
}

/// Pure, fuzz-tested parser turning a T3 Code `turn_items` row (`item_id`, `item_type`, `status`,
/// `updated_at`, `project`, and `payload_json`) into a secret-scrubbed [`OpsEvent`].
///
/// Returns `None` for prose types (`user_message`, `assistant_message`, `reasoning`) or unrecognized items.
#[must_use]
pub fn parse_turn_item_payload(item_id: &str, item_type: &str, status: &str, updated_at: &str, project: &str, payload_json: &str) -> Option<OpsEvent> {
   let payload: Value = serde_json::from_str(payload_json).unwrap_or(Value::Null);
   let ops_status = match status {
      "running" | "queued" | "starting" | "in_progress" => OpsStatus::Running,
      "failed" | "error" | "interrupted" => OpsStatus::Failed,
      _ => OpsStatus::Ok,
   };

   let (verb, raw_summary) = match item_type {
      "file_change" => {
         let file = payload
            .get("fileName")
            .or_else(|| payload.get("path"))
            .and_then(Value::as_str)
            .map_or_else(|| "workspace file".to_owned(), scrub_path);
         (OpsVerb::Edit, file)
      }
      "command_execution" => {
         let cmd = payload
            .get("input")
            .or_else(|| payload.get("command"))
            .or_else(|| payload.get("title"))
            .and_then(Value::as_str)
            .unwrap_or("shell command");
         (OpsVerb::Exec, scrub_text(cmd))
      }
      "dynamic_tool" => {
         let tool = payload.get("toolName").and_then(Value::as_str).unwrap_or("tool");
         let title = payload.get("title").and_then(Value::as_str).unwrap_or("");
         let combined = if title.is_empty() { tool.to_owned() } else { format!("{tool}: {title}") };
         (OpsVerb::Tool, scrub_text(&combined))
      }
      "web_search" => {
         let query = payload
            .get("patterns")
            .and_then(Value::as_array)
            .and_then(|arr| arr.first())
            .and_then(Value::as_str)
            .unwrap_or("web search");
         (OpsVerb::Tool, scrub_text(&format!("search: {query}")))
      }
      "subagent" => {
         let title = payload.get("title").and_then(Value::as_str).unwrap_or("subagent task");
         (OpsVerb::Agent, scrub_text(title))
      }
      "checkpoint" => {
         let count = payload.get("files").and_then(Value::as_array).map_or(0, Vec::len);
         (OpsVerb::Checkpoint, format!("checkpoint ({count} files)"))
      }
      "error" => {
         let title = payload.get("title").and_then(Value::as_str).unwrap_or("provider error");
         (OpsVerb::Err, scrub_text(title))
      }
      _ => return None,
   };

   Some(OpsEvent {
      id: item_id.to_owned(),
      timestamp: updated_at.to_owned(),
      verb,
      status: ops_status,
      project: scrub_text(project),
      summary: raw_summary,
   })
}

/// Tuple representation of a raw `orchestration_v2_projection_turn_items` query row.
type RawItemRow = (String, String, String, String, String, String);

/// Extracts a [`RawItemRow`] from a `rusqlite::Row` result of the `turn_items` query,
/// returning a `rusqlite::Error` if any expected column has an incompatible type.
fn map_raw_item_row(row: &rusqlite::Row<'_>) -> rusqlite::Result<RawItemRow> {
   Ok((
      row.get(COL_ITEM_ID)?,
      row.get(COL_ITEM_THREAD_ID)?,
      row.get(COL_ITEM_TYPE)?,
      row.get(COL_ITEM_STATUS)?,
      row.get(COL_ITEM_UPDATED_AT)?,
      row.get::<_, Option<String>>(COL_ITEM_PAYLOAD_JSON)?.unwrap_or_default(),
   ))
}

/// Reads active project IDs and secret-scrubbed titles from `projection_projects` on `conn`.
///
/// Returns a `project_id -> title` map or a `rusqlite::Error` if the table cannot be queried.
fn read_projects(conn: &Connection) -> rusqlite::Result<HashMap<String, String>> {
   let mut stmt = conn.prepare("SELECT project_id, title FROM projection_projects WHERE deleted_at IS NULL")?;
   let rows = stmt.query_map([], |row| Ok((row.get::<_, String>(0)?, row.get::<_, String>(1)?)))?;
   let mut map = HashMap::new();
   for (id, title) in rows.flatten() {
      map.insert(id, scrub_text(&title));
   }
   Ok(map)
}

/// Reads `thread_id -> project_name` mappings from `orchestration_v2_projection_threads` on `conn`,
/// resolving display names against `projects` and defaulting unknown projects to `"T3"`.
fn read_thread_project_map(conn: &Connection, projects: &HashMap<String, String>) -> rusqlite::Result<HashMap<String, String>> {
   let mut stmt = conn.prepare("SELECT thread_id, project_id FROM orchestration_v2_projection_threads")?;
   let rows = stmt.query_map([], |row| Ok((row.get::<_, String>(0)?, row.get::<_, Option<String>>(1)?)))?;
   let mut map = HashMap::new();
   for (tid, pid) in rows.flatten() {
      let pname = pid.and_then(|p| projects.get(&p).cloned()).unwrap_or_else(|| "T3".to_owned());
      map.insert(tid, pname);
   }
   Ok(map)
}

/// Reads all configured peer environment links from `peer_environment_links` on `conn`.
///
/// Returns a vector of [`T3PeerLink`] entries or a `rusqlite::Error` if the query fails.
fn read_peer_links(conn: &Connection) -> rusqlite::Result<Vec<T3PeerLink>> {
   let mut stmt = conn.prepare("SELECT environment_id, label, last_reached_at, expires_at, fenced FROM peer_environment_links")?;
   let rows = stmt.query_map([], |row| {
      Ok(T3PeerLink {
         environment_id: row.get(COL_PEER_ENV_ID)?,
         label: row.get(COL_PEER_LABEL)?,
         last_reached_at: row.get(COL_PEER_LAST_REACHED_AT)?,
         expires_at: row.get(COL_PEER_EXPIRES_AT)?,
         fenced: row.get::<_, Option<i64>>(COL_PEER_FENCED)?.unwrap_or(0) != 0,
      })
   })?;
   Ok(rows.flatten().collect())
}

/// Counts active (`running`, `starting`, or `queued`) subagents per `thread_id` on `conn`.
///
/// Returns a `thread_id -> active_subagent_count` map or a `rusqlite::Error` if the query fails.
fn read_active_subagents(conn: &Connection) -> rusqlite::Result<HashMap<String, u32>> {
   let mut stmt = conn.prepare(
      "SELECT thread_id, COUNT(*) FROM orchestration_v2_projection_subagents \
       WHERE status IN ('running', 'starting', 'queued') \
       GROUP BY thread_id",
   )?;
   let rows = stmt.query_map([], |row| Ok((row.get::<_, String>(0)?, row.get::<_, u32>(1)?)))?;
   let mut map = HashMap::new();
   for (tid, cnt) in rows.flatten() {
      map.insert(tid, cnt);
   }
   Ok(map)
}

/// Reads up to [`MAX_ACTIVE_THREADS_LIMIT`] deduplicated active threads from `conn`, enriching
/// each [`ThreadSummary`] with project titles from `projects` and counts from `subagents`.
fn read_active_threads(conn: &Connection, projects: &HashMap<String, String>, subagents: &HashMap<String, u32>) -> rusqlite::Result<Vec<ThreadSummary>> {
   let mut stmt = conn.prepare(
      "SELECT t.thread_id, t.project_id, t.title, t.default_provider, t.updated_at, t.payload_json, r.status, r.provider \
       FROM orchestration_v2_projection_runs r \
       JOIN orchestration_v2_projection_threads t ON t.thread_id = r.thread_id \
       WHERE r.status IN ('running', 'queued', 'starting', 'preparing', 'waiting') \
         AND t.deleted_at IS NULL \
       ORDER BY t.updated_at DESC \
       LIMIT ?1",
   )?;

   let rows = stmt.query_map([MAX_ACTIVE_THREADS_LIMIT], |row| {
      let thread_id: String = row.get(COL_THREAD_ID)?;
      let project_id: Option<String> = row.get(COL_THREAD_PROJECT_ID)?;
      let title: Option<String> = row.get(COL_THREAD_TITLE)?;
      let default_provider: Option<String> = row.get(COL_THREAD_DEFAULT_PROVIDER)?;
      let updated_at: String = row.get(COL_THREAD_UPDATED_AT)?;
      let payload_json: Option<String> = row.get(COL_THREAD_PAYLOAD_JSON)?;
      let run_status: String = row.get(COL_RUN_STATUS)?;
      let run_provider: Option<String> = row.get(COL_RUN_PROVIDER)?;

      let payload: Value = payload_json.as_deref().and_then(|s| serde_json::from_str(s).ok()).unwrap_or(Value::Null);

      let branch = payload.get("branch").and_then(Value::as_str).filter(|b| !b.is_empty()).map(scrub_text);
      let model = payload.get("modelSelection").and_then(|m| m.get("model")).and_then(Value::as_str).map(ToOwned::to_owned);

      let project = project_id.and_then(|p| projects.get(&p).cloned()).unwrap_or_else(|| "Workspace".to_owned());
      let clean_title = title.filter(|s| !s.trim().is_empty()).map_or_else(|| "Active T3 Session".to_owned(), |s| scrub_text(&s));

      Ok(ThreadSummary {
         active_subagents: subagents.get(&thread_id).copied().unwrap_or(0),
         thread_id,
         title: clean_title,
         project,
         branch,
         status: run_status,
         provider: run_provider.or(default_provider).unwrap_or_else(|| "agent".to_owned()),
         model,
         updated_at,
      })
   })?;

   let mut deduped = Vec::new();
   let mut seen = HashSet::new();
   for thread in rows.flatten() {
      if seen.insert(thread.thread_id.clone()) {
         deduped.push(thread);
      }
   }
   Ok(deduped)
}

/// Reads up to [`MAX_RECENT_COMPLETED_TASKS`] distinct recently completed tasks from `conn`,
/// mapping project identifiers via `projects`, preserving `thread_id` for parcel continuity, and scrubbing titles.
fn read_recent_completed(conn: &Connection, projects: &HashMap<String, String>) -> rusqlite::Result<Vec<CompletedTask>> {
   let mut stmt = conn.prepare(
      "SELECT t.thread_id, t.title, t.project_id, r.completed_at \
       FROM orchestration_v2_projection_runs r \
       JOIN orchestration_v2_projection_threads t ON t.thread_id = r.thread_id \
       WHERE r.status = 'completed' \
         AND r.completed_at IS NOT NULL \
         AND t.deleted_at IS NULL \
       ORDER BY r.completed_at DESC \
       LIMIT ?1",
   )?;

   let rows = stmt.query_map([RECENT_COMPLETED_QUERY_LIMIT], |row| {
      let thread_id: Option<String> = row.get(COL_COMPLETED_THREAD_ID)?;
      let title: Option<String> = row.get(COL_COMPLETED_TITLE)?;
      let project_id: Option<String> = row.get(COL_COMPLETED_PROJECT_ID)?;
      let completed_at: String = row.get(COL_COMPLETED_AT)?;
      let project = project_id.and_then(|p| projects.get(&p).cloned()).unwrap_or_else(|| "Workspace".to_owned());
      Ok(CompletedTask {
         thread_id: thread_id.filter(|id| !id.trim().is_empty()),
         title: scrub_text(title.as_deref().unwrap_or("Completed task")),
         project,
         completed_at,
      })
   })?;

   let mut out = Vec::new();
   for task in rows.flatten() {
      let is_dup = out.iter().any(|existing: &CompletedTask| match (&existing.thread_id, &task.thread_id) {
         (Some(a), Some(b)) => a == b,
         _ => existing.title == task.title,
      });
      if !is_dup {
         out.push(task);
         if out.len() >= MAX_RECENT_COMPLETED_TASKS {
            break;
         }
      }
   }
   Ok(out)
}

/// Computes the most recent UTC activity timestamp across `active_threads`, `ops`, and `completed`
/// to drive Night Watch idle detection, returning `None` when no timestamps are available.
fn compute_last_activity(active_threads: &[ThreadSummary], ops: &VecDeque<OpsEvent>, completed: &[CompletedTask]) -> Option<DateTime<Utc>> {
   if !active_threads.is_empty() {
      return Some(Utc::now());
   }
   let latest_op = ops.front().and_then(|e| DateTime::parse_from_rfc3339(&e.timestamp).ok()).map(|dt| dt.with_timezone(&Utc));
   let latest_done = completed.first().and_then(|c| DateTime::parse_from_rfc3339(&c.completed_at).ok()).map(|dt| dt.with_timezone(&Utc));

   match (latest_op, latest_done) {
      (Some(a), Some(b)) => Some(a.max(b)),
      (a, b) => a.or(b),
   }
}

/// Unit tests for T3 Code turn-item parsing and read-only `SQLite` polling.
#[cfg(test)]
mod tests {
   use super::*;

   /// Expected total active agent count (1 running thread + 1 running subagent) in fixture DB.
   const EXPECTED_ACTIVE_AGENT_COUNT: u32 = 2;

   /// Verifies [`parse_turn_item_payload`] drops prose items and maps scrubbed engineering verbs.
   #[test]
   fn filters_prose_and_maps_engineering_verbs() {
      assert!(parse_turn_item_payload("1", "assistant_message", "completed", "2026-12-08T00:00:00Z", "Vigilia", "{}").is_none());
      assert!(parse_turn_item_payload("2", "reasoning", "completed", "2026-12-08T00:00:00Z", "Vigilia", "{}").is_none());

      let edit = parse_turn_item_payload(
         "3",
         "file_change",
         "completed",
         "2026-12-08T00:00:00Z",
         "Vigilia",
         r#"{"fileName":"R:\\Git.Local\\Vigilia\\daemon\\src\\main.rs"}"#,
      )
      .unwrap_or_else(|| panic!("expected edit"));
      assert_eq!(edit.verb, OpsVerb::Edit);
      assert_eq!(edit.status, OpsStatus::Ok);
      assert_eq!(edit.summary, "daemon/src/main.rs");

      let exec =
         parse_turn_item_payload("4", "command_execution", "running", "2026-12-08T00:00:00Z", "Vigilia", r#"{"input":"API_TOKEN=secret123 cargo test"}"#).unwrap_or_else(|| panic!("expected exec"));
      assert_eq!(exec.verb, OpsVerb::Exec);
      assert_eq!(exec.status, OpsStatus::Running);
      assert!(!exec.summary.contains("secret123"));
   }

   /// Verifies [`T3Reader::poll`] extracts threads, subagents, peer links, and ops read-only from `SQLite`.
   #[test]
   fn polls_temporary_sqlite_database_read_only() {
      let dir = tempfile::tempdir().unwrap_or_else(|e| panic!("{e}"));
      let db_path = dir.path().join("statev2.sqlite");
      let conn = Connection::open(&db_path).unwrap_or_else(|e| panic!("{e}"));
      conn
         .execute_batch(
            "CREATE TABLE projection_projects (project_id TEXT, title TEXT, deleted_at TEXT);
          CREATE TABLE peer_environment_links (environment_id TEXT, label TEXT, last_reached_at TEXT, expires_at TEXT, fenced INTEGER);
          CREATE TABLE orchestration_v2_projection_threads (thread_id TEXT, project_id TEXT, title TEXT, default_provider TEXT, updated_at TEXT, deleted_at TEXT, payload_json TEXT);
          CREATE TABLE orchestration_v2_projection_runs (run_id TEXT, thread_id TEXT, provider TEXT, status TEXT, completed_at TEXT);
          CREATE TABLE orchestration_v2_projection_subagents (subagent_id TEXT, thread_id TEXT, status TEXT);
          CREATE TABLE orchestration_v2_projection_turn_items (turn_item_id TEXT, thread_id TEXT, type TEXT, status TEXT, updated_at TEXT, payload_json TEXT);
          INSERT INTO projection_projects VALUES ('p1', 'Vigilia', NULL);
          INSERT INTO peer_environment_links VALUES ('e1', 'Dark Horse', '2026-12-08T00:00:00Z', '2027-01-01T00:00:00Z', 0);
          INSERT INTO orchestration_v2_projection_threads VALUES ('t1', 'p1', 'Build Cyberdeck HUD', 'antigravity', '2026-12-08T00:00:00Z', NULL, '{\"branch\":\"main\"}');
          INSERT INTO orchestration_v2_projection_runs VALUES ('r1', 't1', 'antigravity', 'running', NULL);
          INSERT INTO orchestration_v2_projection_subagents VALUES ('s1', 't1', 'running');
          INSERT INTO orchestration_v2_projection_turn_items VALUES ('i1', 't1', 'file_change', 'completed', '2026-12-08T00:00:01Z', '{\"fileName\":\"src/lib.rs\"}');",
         )
         .unwrap_or_else(|e| panic!("{e}"));
      drop(conn);

      let mut reader = T3Reader::new();
      let snap = reader.poll(&db_path);
      assert_eq!(snap.active_threads.len(), 1);
      assert_eq!(snap.active_threads[0].project, "Vigilia");
      assert_eq!(snap.active_threads[0].branch.as_deref(), Some("main"));
      assert_eq!(snap.active_agent_count, EXPECTED_ACTIVE_AGENT_COUNT);
      assert_eq!(snap.peer_links.len(), 1);
      assert_eq!(snap.peer_links[0].label, "Dark Horse");
      assert_eq!(snap.ops_events.len(), 1);
      assert_eq!(snap.ops_events[0].verb, OpsVerb::Edit);
   }
}

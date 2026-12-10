//! Deterministic fuzz corpus and property tests (K22-TEST-25) exercising untrusted
//! protocol JSON parsing, T3 `turn_item` parsing, and secret scrubber invariants.

use vigilia_daemon::peers::parse_peer_response;
use vigilia_daemon::scrubber::{MAX_SUMMARY_CHARS, scrub_path, scrub_text};
use vigilia_daemon::t3_reader::parse_turn_item_payload;

#[test]
fn fuzz_corpus_never_panics_and_preserves_scrubber_invariants() {
   let corpus: &[&[u8]] = &[
      b"",
      b"{}",
      b"null",
      b"\xff\xfe\xfd\x00\x01\x02",
      br#"{"schemaVersion":1,"generatedAt":"2026-12-08T00:00:00Z","label":"X","os":"macos","cpuPercent":1e30,"ramPercent":-5,"ramUsedGb":1,"ramTotalGb":2,"activeAgents":0,"sparkline":[]}"#,
      br#"{"fileName":"C:\\repo\\.env.local","input":"Authorization: Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3OCJ9.sig1234567890"}"#,
      br#"{"input":"PASSWORD=hunter2 curl https://admin:topsecret@host/path?token=999999999999"}"#,
      br#"{"toolName":"shell","title":"sk-live-1234567890abcdefghijklmnop"}"#,
   ];

   for sample in corpus {
      let _ = parse_peer_response(sample);
      let as_str = String::from_utf8_lossy(sample);
      let scrubbed = scrub_text(&as_str);
      assert_eq!(scrubbed, scrub_text(&scrubbed));
      assert!(scrubbed.chars().count() <= MAX_SUMMARY_CHARS);
      assert!(!scrubbed.contains("hunter2"));
      assert!(!scrubbed.contains("topsecret"));
      assert!(!scrubbed.contains("sk-live-1234567890abcdefghijklmnop"));

      let p = scrub_path(&as_str);
      assert!(p.chars().count() <= MAX_SUMMARY_CHARS);

      for kind in ["file_change", "command_execution", "dynamic_tool", "subagent", "error", "checkpoint", "unknown"] {
         let _ = parse_turn_item_payload("fuzz", kind, "running", "2026-12-08T00:00:00Z", "P", &as_str);
      }
   }
}

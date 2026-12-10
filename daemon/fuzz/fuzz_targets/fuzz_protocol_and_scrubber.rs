#![no_main]

use libfuzzer_sys::fuzz_target;
use vigilia_daemon::peers::parse_peer_response;
use vigilia_daemon::scrubber::{MAX_SUMMARY_CHARS, scrub_path, scrub_text};
use vigilia_daemon::t3_reader::parse_turn_item_payload;

fuzz_target!(|data: &[u8]| {
   let _ = parse_peer_response(data);
   let text = String::from_utf8_lossy(data);
   let scrubbed = scrub_text(&text);
   assert_eq!(scrubbed, scrub_text(&scrubbed));
   assert!(scrubbed.chars().count() <= MAX_SUMMARY_CHARS);
   let _ = scrub_path(&text);
   for kind in ["file_change", "command_execution", "dynamic_tool", "subagent", "error", "checkpoint"] {
      let _ = parse_turn_item_payload("f", kind, "running", "2026-12-08T00:00:00Z", "P", &text);
   }
});

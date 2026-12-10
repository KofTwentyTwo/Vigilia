# Fuzzing Strategy (`K22-TEST-25`)

Vigilia parses untrusted or semi-trusted inputs at three boundaries:

1. **Remote peer JSON payloads (`/v1/peer`)** parsed into `PeerNodeTelemetry`.
2. **T3 Code SQLite `payload_json` blobs** parsed into `OpsEvent` records.
3. **Always-on secret scrubber (`scrubber::scrub_text`)** transforming arbitrary command lines, file paths, and titles before display or LLM summarization.

## Targets

Located under `daemon/fuzz/` (plus deterministic property/fuzz corpus replay tests integrated directly into `cargo test` so every PR exercises the corpus even on Windows/stable toolchains):

- `fuzz_protocol_and_scrubber`: Feeds arbitrary UTF-8 and raw byte sequences into `PeerNodeTelemetry` JSON parsing, `parse_turn_item_payload`, and `scrub_text`, asserting no panics, bounded output lengths, and idempotency (`scrub(scrub(x)) == scrub(x)`).

## Running

```bash
# Deterministic corpus & property replay (runs on all platforms in `cargo test`)
cd daemon && cargo test fuzz_corpus

# Continuous libFuzzer (nightly + cargo-fuzz)
cd daemon && cargo +nightly fuzz run fuzz_protocol_and_scrubber -- -max_total_time=60
```

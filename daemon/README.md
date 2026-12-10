# Vigilia Telemetry Daemon (`/daemon`)

Unprivileged, read-only Rust telemetry daemon (`vigilia-daemon`) powering both the Windows and macOS Vigilia 3D screen savers.

## Responsibilities

- **Local Hardware Telemetry (`src/metrics.rs`):** Collects CPU utilization, logical CPU core count (`cpuCores`), RAM usage & total RAM (`ramTotalGb`), and GPU utilization + VRAM (`gpuPercent`, `gpuVramGb` via `nvidia-smi` on Windows/Linux and unprivileged `ioreg` on macOS).
- **Read-Only T3 Code Ingestion (`src/t3_reader.rs`):** Incrementally tails `~/.t3/userdata/statev2.sqlite` using `SQLITE_OPEN_READ_ONLY` + `PRAGMA query_only = ON` (`250ms` busy timeout) for active threads, subagent counts, peer environment links, and rolling ops events.
- **Always-On Secret Scrubbing (`src/scrubber.rs`):** Redacts API keys, bearer tokens, JWTs, `KEY=VALUE` env pairs, URL credentials, and `.env`/`.pem`/`.key` paths before any event is streamed, cached, or summarized.
- **Tailscale Fleet Polling (`src/tailscale.rs`, `src/peers.rs`):** Resolves peer labels via `tailscale status --json` and polls `/v1/peer` over Tailscale with bearer authentication, 3-second timeouts, and 64 KB response caps.
- **Optional Local-LLM Mission Digest (`src/llm.rs`):** Disabled by default; when enabled, sends only secret-scrubbed summaries with a 4-second timeout and 45-second cooldown.
- **HTTP / SSE Server & Atomic Snapshot Fallback (`src/server.rs`):** Binds strictly to `127.0.0.1:19773` and the local Tailscale IP (never `0.0.0.0`) and atomically updates `snapshot.json` for sandboxed macOS `legacyScreenSaver` hosts.

## HTTP Endpoints

| Endpoint | Listeners | Description |
| --- | --- | --- |
| `GET /healthz` | Localhost + Tailscale | Liveness JSON (`status`, `version`, `schemaVersion`) |
| `GET /v1/snapshot` | Localhost only | Latest `VigiliaSnapshot` JSON (`?redacted=1` supported) |
| `GET /v1/stream` | Localhost only | Server-Sent Events (`event: snapshot`, `?redacted=1` supported) |
| `GET /v1/peer` | Localhost + Tailscale | Compact `PeerTelemetry` JSON (bearer-authenticated off localhost) |

## CLI Options

```bash
vigilia-daemon [OPTIONS]
  --demo                 Serve animated synthetic fleet telemetry
  --port <PORT>          Override bind port (default: 19773)
  --config <PATH>        Explicit path to vigilia.toml
  --host-label <NAME>    Override local host display label
```

## Build, Lint & Test

```bash
cd daemon
cargo fmt --check
cargo clippy --all-targets --all-features -- -D warnings -W clippy::pedantic
cargo test
cargo build --release --locked
```

Fuzzing corpus replay runs automatically inside `cargo test` (`tests/fuzz_corpus.rs`). See [docs/security/fuzzing.md](../docs/security/fuzzing.md).

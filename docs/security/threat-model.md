# Vigilia Threat Model

## Assets

1. **T3 Code local workspace metadata** (`~/.t3/userdata/statev2.sqlite`): project names, git branches, thread titles, tool invocations, and command prefixes.
2. **Credentials and secrets** that may incidentally appear inside T3 Code `command_execution` inputs, file paths, or error strings.
3. **Fleet topology & host telemetry** (Tailscale hostnames, IPs, CPU/RAM/GPU utilization, active workload headlines).
4. **Shared peer bearer token** stored in user-readable `vigilia.toml`.

## Trust Boundaries

| Boundary | Enforcement |
| --- | --- |
| Daemon ↔ T3 Code SQLite | Strictly read-only (`SQLITE_OPEN_READ_ONLY`, `PRAGMA query_only = ON`, `250ms` busy timeout). Never modifies or locks T3 Code state. |
| Daemon ↔ Local Screen Saver | Bound to `127.0.0.1:19773` (or local atomic snapshot file). Read-only endpoints only (`/healthz`, `/v1/snapshot`, `/v1/stream`). |
| Daemon ↔ Tailscale Peers | Bound strictly to the local Tailscale interface (never `0.0.0.0`). Requires constant-time verified `Authorization: Bearer <token>` by default on `/v1/peer`. Bounded response size (64 KB max) and 3-second connect/read timeouts; never follows HTTP redirects. |
| Daemon ↔ Optional Local LLM | Disabled by default (`enabled = false`). Only receives secret-scrubbed summaries, never raw tool output or file contents. 4-second hard timeout, 45-second minimum cooldown. |
| Screen Saver ↔ Physical Observer | Always-on secret scrubber strips tokens, keys, JWTs, `KEY=VALUE` secrets, URL credentials, and `.env`/`.pem`/`.key` filenames. Optional **Public / Redacted Mode** hides all repo, branch, file, and thread names. |

## Threats & Mitigations

- **Secret leakage on unattended monitor:** Mitigated by mandatory always-on scrubbing in `daemon/src/scrubber.rs` (tested + fuzz-targeted) plus toggleable Public/Redacted Mode (`?redacted=1` + renderer-side enforcement).
- **Unauthorized Tailnet scraping:** Mitigated by binding strictly to Tailscale IP (never LAN/public `0.0.0.0`), requiring a shared bearer token for `/v1/peer` by default, and keeping `/v1/peer` limited to hardware stats + one-line scrubbed headline (~2 KB).
- **Malicious or malformed peer JSON / SSE DoS:** Mitigated by 64 KB response caps, 3s timeouts, non-overlapping poll cycles, bounded ring buffers (max 120 ops items, max 60 sparkline points), and fuzz testing on protocol deserialization.
- **T3 Code database contention:** Mitigated by read-only WAL connection + 250ms busy timeout + watermarked incremental queries (never full-table scans).
- **Privilege escalation:** Zero elevated privileges required anywhere (`LaunchAgent` on macOS, logon Scheduled Task on Windows, `ioreg` instead of `sudo powermetrics`, `unsafe_code = forbid` in Rust).

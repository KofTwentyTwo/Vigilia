# Security Policy

## Reporting a Vulnerability

Please report security issues privately rather than opening a public issue.

- **Contact:** Security maintainer (`@JamesMaes`, KofTwentyTwo)
- **Scope:** `vigilia-daemon` HTTP/SSE endpoints, T3 Code SQLite read-only ingestion, secret scrubber bypasses, Tailscale peer authentication, and native `.scr` / `.saver` hosts.

## Security Boundaries

- `vigilia-daemon` is strictly read-only with respect to T3 Code (`SQLITE_OPEN_READ_ONLY`, `PRAGMA query_only = ON`) and never executes arbitrary commands from peers.
- `vigilia-daemon` never binds `0.0.0.0`; it binds only to `127.0.0.1` and (when available) the local Tailscale interface, enforcing bearer authentication on remote peer endpoints by default.
- See [docs/security/threat-model.md](docs/security/threat-model.md) for the full threat model and mitigations.

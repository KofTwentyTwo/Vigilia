# Vigilia Protocol (`/protocol`)

Shared versioned wire contract between `vigilia-daemon` (`/daemon`), the Windows Direct3D 11 + Direct2D screen saver (`/windows`), and the macOS Metal 3 + CoreText screen saver (`/macos`).

## Endpoints (`127.0.0.1:19773` & Local Tailscale IP)

| Endpoint | Binding | Auth | Description |
| --- | --- | --- | --- |
| `GET /healthz` | `127.0.0.1` + Tailscale | None | Liveness probe (`{"status":"ok","version":"0.1.0","schemaVersion":1}`) |
| `GET /v1/snapshot` | `127.0.0.1` only | None | Complete `VigiliaSnapshot` JSON (`?redacted=1` optional) |
| `GET /v1/stream` | `127.0.0.1` only | None | Server-Sent Events (`event: snapshot`, live cadence + ops bursts, `?redacted=1` optional) |
| `GET /v1/peer` | `127.0.0.1` + Tailscale | Bearer token off localhost (unless opted out) | Compact `PeerTelemetry` JSON (~2 KB) polled by other Vigilia fleet daemons |

## Hardware Capacity Fields (`NodeTelemetry` & `PeerTelemetry`)

Every online node publishes hardware capacity metadata used by both native 3D renderers to scale building heights and footprints proportionally:

- `ramTotalGb` (`number`): Total physical RAM in GiB
- `cpuCores` (`integer | null`, optional): Logical CPU core count
- `gpuVramGb` (`number | null`, optional): Total GPU VRAM (or Apple Silicon unified budget) in GiB

Older daemons omitting `cpuCores` or `gpuVramGb` remain 100% forward/backward compatible with `schemaVersion: 1`.

## Files

- [`snapshot.v1.schema.json`](snapshot.v1.schema.json) — JSON Schema (Draft 2020-12) for `VigiliaSnapshot`.
- [`palettes.json`](palettes.json) — Canonical hardware themes (`IBM Cobalt`, `S/360 Green`, `3279 Amber`) shared identically by Windows Direct3D 11 and macOS Metal 3.
- [`rendering-contract.md`](rendering-contract.md) — Cross-platform 3D GPU layout, part type IDs (`0..9`), telemetry uniform channels, monotonic ocean clocks, and 32-primitive footprint SDF specification.

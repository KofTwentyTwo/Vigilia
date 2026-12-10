# ADR-0001: Dual Native Screen Savers Sharing a Single Rust Telemetry Daemon

- **Date:** 2026-12-08
- **Status:** Accepted

## Context

Vigilia must run as a first-class native screen saver on both macOS (`.saver` `ScreenSaverView` inside sandboxed `legacyScreenSaver.appex`) and Windows (`.scr` handling `/s`, `/p <hwnd>`, `/c`), while continuously collecting OS hardware load (CPU, RAM, GPU), reading T3 Code's local `statev2.sqlite` database, polling linked fleet machines over Tailscale, and optionally running a debounced local-LLM mission digest.

## Decision

1. **Single cross-platform Rust daemon (`/daemon`)** running unprivileged on every fleet node (`:19773` bound strictly to `127.0.0.1` + Tailscale IP) with `unsafe_code = forbid`.
2. **Two fully native GPU screen savers** sharing a single versioned JSON/SSE wire contract and palette definitions in `/protocol`:
   - **Windows (`/windows`):** C# / .NET 10 using Direct2D + DirectWrite (`Vortice.Windows`), split into pure `Vigilia.Core` (100% test coverage) and thin `Vigilia.Windows` `.scr`.
   - **macOS (`/macos`):** Swift 6 + Metal (`Vigilia.saver` + `VigiliaPreview` via XcodeGen), zero third-party dependencies, following `MetalPOC`'s `Renderer` + `TextRasterizer` architecture.
3. **Dual transport resilience for macOS:** Primary SSE stream over `127.0.0.1:19773/v1/stream`, with automatic fallback to a daemon-maintained atomic JSON snapshot file in case `legacyScreenSaver` sandbox policies block loopback sockets.

## Consequences

- Zero WebView memory overhead and no macOS `WKWebView` / `legacyScreenSaver` sandbox crashes.
- Native 60 FPS GPU rendering with razor-sharp monospace text on both platforms.
- Requires maintaining layout/theme parity across Swift/Metal and C#/Direct2D, mitigated by shared `/protocol/palettes.json`, `/protocol/snapshot.v1.schema.json`, and identical 6-control settings surfaces.

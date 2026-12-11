# Changelog

All notable changes to **Vigilia** are documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.2.1] - 2026-12-11

### Added
- **Authenticode-Signed Windows Releases (Azure Artifact Signing):** Every tagged Windows release now signs `vigilia-daemon.exe`, `Vigilia.exe`, `Vigilia.scr`, `Vigilia.dll`, `Vigilia.Core.dll`, and `Vigilia-0.2.1-Windows-Setup.exe` via KofTwentyTwo's `kof22signing/releases` PublicTrust certificate (`CN=James Maes, O=James Maes, L=Chester, S=il, C=US`) with RFC3161 SHA-256 timestamping and strict `signtool verify /pa /all` verification before publication.

## [0.2.0] - 2026-12-11

### Added
- **Live FPS Counter:** Both Windows (`Direct3D 11 + Direct2D`) and macOS (`Metal 3 + CoreText`) screen savers now display a live smoothed FPS readout in the roaming status overlay, plus `--benchmark` CLI modes for repeatable GPU/HUD frame-time profiling.
- **Automated Gitea CI/CD & SemVer Release Pipeline:** Added strict Semantic Versioning validation (`scripts/Verify-Version.ps1`), native Gitea Actions self-hosted Windows/macOS CI + release publishing (`.gitea/workflows/build.yaml`), and built-in code-signing support for Windows Azure Artifact Signing and macOS Developer ID + Notarization (`docs/RELEASING.md`).

### Changed
- **25×+ GPU, CPU & HUD Performance Overhaul (Windows & macOS):**
  - Replaced per-pixel procedural FBM/noise loops across sky, building, floor, highway, and FX shaders with hardware bilinear sampling from a pre-baked `256×256` RGBA8 tileable noise texture.
  - Reordered world rendering for hardware Early-Z sky dome rejection, moved planar reflections to quarter-resolution alternating frames, switched bloom to 5-pass hardware-bilinear Gaussian blur, and enabled Apple Silicon native FP16 (`half3`/`half4`) shading on macOS.
  - Moved the Windows Direct2D HUD to a cached offscreen texture composited in the single final shader pass with pre-baked feathered scrim bitmaps and `O(1)` monospace width measurement, driven by dedicated per-monitor background render threads.
  - Achieved **25.4× faster** `2560×1440` (`0.42 ms/frame`) and **28.4× faster** `3840×2160` (`0.47 ms/frame`) rendering on Windows, and **`0.44 ms/frame`** pipelined rendering on Apple Silicon macOS.
- **100% macOS Visual Parity with Windows:** Upgraded macOS Metal 3 shaders to match Windows photorealistic smoked-glass curtain walls, 3D parallax interior rooms, anodized mechanical louvers, and dramatic camera framing.

### Fixed
- **Headless Windows Telemetry Service:** Configured `vigilia-daemon.exe` as a native Windows GUI-subsystem background service (`windows_subsystem = "windows"`) so zero console window ever appears on desktop sign-in or installation.
- **macOS `.pkg` Bundle Relocation Bug:** Added explicit non-relocatable component plist (`BundleIsRelocatable = false`) and legacy `VigiliaPreview.app` cleanup in `scripts/package-macos.sh` so upgrades always land cleanly in `~/Library/Screen Savers/Vigilia.saver` and `~/Applications/Vigilia Preview.app`.
- **Cross-Platform CI Build Determinism:** Declared `win-x64` RuntimeIdentifiers for locked NuGet restores, restored before `dotnet format`, simplified Swift 6 cubic Bezier sub-expressions for Xcode 16/Swift 6.0 compatibility, and set executable permissions on macOS shell scripts.

## [0.1.0] - 2026-12-10

### Added
- Initial public release of **Vigilia** for Windows (`Vigilia-0.1.0-Windows-Setup.exe`) and macOS (`Vigilia-0.1.0-macOS.pkg`, `Vigilia-0.1.0-macOS.dmg`).
- Unprivileged local Rust telemetry daemon (`127.0.0.1:19773` + optional authenticated Tailscale fleet pairing, zero AI tokens).
- Unified multi-monitor HDR 3D Mainframe Metropolis screen saver with OLED-safe roaming status overlay and Redacted Mode.

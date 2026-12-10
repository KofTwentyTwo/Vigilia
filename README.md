# Vigilia

Cross-platform **Windows (Direct3D 11 + Direct2D)** and **macOS (Metal 3 + CoreText)** HDR 3D screen saver visualizing live local hardware and engineering activity inside a zero-filler **3D Mainframe Metropolis**.

![Vigilia 3D Mainframe Metropolis](docs/design/previews/vigilia-hdr-panoramic.png)

[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)

| | |
| --- | --- |
| **Version** | `0.1.0` |
| **Platforms** | Windows 10/11 (`x64`) · macOS 14+ (`Apple Silicon`) |
| **Privacy** | 100% local · Zero AI tokens · No admin/root required |

## Install

Download the latest installer from the **[Releases](../../releases/latest)** page:

### Windows
1. Download **`Vigilia-0.1.0-Windows-Setup.exe`**.
2. Double-click to run the standard Windows Setup wizard.
   - Installs Vigilia and the local telemetry service for your user account (no administrator prompt required).
   - Sets **Vigilia** as your active Windows screen saver automatically.
   - Uninstall anytime from **Windows Settings → Apps → Installed Apps**.

### macOS
1. Download **`Vigilia-0.1.0-macOS.pkg`** (or **`Vigilia-0.1.0-macOS.dmg`** and double-click **Install Vigilia.pkg**).
2. Follow the standard macOS Installer wizard (no administrator password required).
3. Open **System Settings → Screen Saver** and select **Vigilia**.

*(Optional: For multi-machine Tailscale fleet pairing or building from source, see [docs/INSTALL.md](docs/INSTALL.md).)*

## Highlights

- **Unified Multi-Monitor Panoramic Scene:** Spans one continuous 3D skyline seamlessly across all connected displays (mixed portrait/landscape supported) with automatic screen-size zoom-out and a single anti-burn-in roaming status overlay.
- **Native HDR on Windows & macOS:** Automatic 16-bit FP16 scRGB HDR on Windows HDR displays and Metal 3 Extended Dynamic Range (EDR) on macOS HDR/XDR displays, with automatic SDR fallback.
- **Strictly Real-Entity Skyline (Zero Filler):** Every skyscraper represents a real machine or active workload, scaled proportionally by CPU cores, total RAM, and GPU VRAM.
- **100% Local & Burn-In Safe:** Zero AI tokens, always-on secret scrubbing, Public/Redacted Mode, OLED pixel drift, Night Watch dimming, and a continuously roaming status veil.

## Repository Layout

| Directory | Stack | Purpose |
| --- | --- | --- |
| [`daemon/`](daemon/README.md) | Rust 2024 (`unsafe_code = forbid`) | Unprivileged local background telemetry service (`127.0.0.1:19773` + Tailscale IP) |
| [`windows/`](windows/README.md) | C# / .NET 10 + Direct3D 11 + Direct2D | Native Windows `.scr` screen saver and `Vigilia.Core` |
| [`macos/`](macos/README.md) | Swift 6 + Metal 3 + CoreText | Native macOS `Vigilia.saver`, `Vigilia Preview.app`, and `VigiliaCoreTests` |
| [`protocol/`](protocol/README.md) | JSON Schema (Draft 2020-12) | Shared telemetry contract and hardware palettes |
| [`scripts/`](scripts/README.md) | Inno Setup, PowerShell & Bash | Native Windows Setup wizard & macOS `.pkg`/`.dmg` packagers |
| [`docs/`](docs/INSTALL.md) | Markdown | [Install Guide](docs/INSTALL.md), [ADRs](docs/adr/), [Security](docs/security/threat-model.md) |

## License

[MIT](LICENSE)

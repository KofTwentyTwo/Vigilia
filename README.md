# Vigilia

Cross-platform **Windows (Direct3D 11 + Direct2D)** and **macOS (Metal 3 + CoreText)** HDR 3D screen saver and standalone live desktop fleet monitor visualizing local hardware and engineering activity inside a zero-filler **3D Mainframe Metropolis**.

![Vigilia 3D Mainframe Metropolis](docs/design/previews/vigilia-hdr-panoramic.png)

[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)

| | |
| --- | --- |
| **Version** | `0.5.0` |
| **Tier** | Internal |
| **Standards** | Conforms to [KofTwentyTwo standards](https://git.kof22.com/KofTwentyTwo/standards) (`v1.0`) |
| **Platforms** | Windows 10/11 (`x64`) · macOS 14+ (`Apple Silicon`) |
| **Privacy** | 100% local · Zero AI tokens · No admin/root required |

## Install

Download the latest installer from the **[Releases](../../releases/latest)** page:

### Windows
1. Download **`Vigilia-0.5.0-Windows-Setup.exe`**.
2. Double-click to run the standard Windows Setup wizard.
   - Installs the **Vigilia** desktop fleet monitor in your **Start Menu**, the native **Vigilia** screen saver, and the local telemetry service for your user account (no administrator prompt required).
   - Sets **Vigilia** as your active Windows screen saver automatically.
   - Uninstall anytime from **Windows Settings → Apps → Installed Apps**.

### macOS
1. Download **`Vigilia-0.5.0-macOS.pkg`** (or **`Vigilia-0.5.0-macOS.dmg`** and double-click **Install Vigilia.pkg**).
2. Follow the standard macOS Installer wizard (no administrator password required).
   - Installs **`Vigilia.app`** into **`~/Applications/`** for live desktop fleet monitoring, **`Vigilia.saver`** into **`~/Library/Screen Savers/`**, and starts the local telemetry daemon automatically.
3. Open **System Settings → Screen Saver** and select **Vigilia** (or open **Vigilia** from your **Applications** folder anytime).

*(Optional: For multi-machine Tailscale fleet pairing, see [docs/INSTALL.md](docs/INSTALL.md).)*

## Usage

- **Standalone Live Fleet Monitor App:**
  - **Windows:** Open **Start Menu → Vigilia** to launch the live desktop monitor window (press **`C`** or **`Ctrl+,`** for native Windows 11 Settings, **`F11`** for borderless fullscreen on any monitor, **`1`/`2`/`3`** for camera angles, **`T`** for color themes, **`H`** for HUD density, **`R`** for Redacted Mode).
  - **macOS:** Open **Applications → Vigilia** to monitor your live fleet on the desktop (press **`⌘,`** for Settings, **`⌃⌘F`** for native Full Screen, **`1`/`2`/`3`** for camera angles, **`T`** for color themes, **`H`** for HUD density, **`D`** to toggle Demo Mode).
- **Screen Saver Settings:**
  - **Windows:** Open **Start Menu → Vigilia → Vigilia Settings** (or **Screen Saver Settings → Settings…**) for the native Windows 11 Fluent Settings & About dialog with live update checks.
  - **macOS:** Open **System Settings → Screen Saver → Vigilia → Options…**.

## Highlights

- **Unified Multi-Monitor Panoramic Scene:** Spans one continuous 3D skyline seamlessly across all connected displays (mixed portrait/landscape supported) with automatic screen-size zoom-out and a single anti-burn-in roaming status overlay.
- **Native HDR on Windows & macOS:** Automatic 16-bit FP16 scRGB HDR on Windows HDR displays and Metal 3 Extended Dynamic Range (EDR) on macOS HDR/XDR displays, with automatic SDR fallback.
- **Photorealistic Hardware-Scaled Skyline (Zero Filler):** Every skyscraper represents a real machine or active workload, with smoked-glass Memory, SSD, and HDD architectural annexes, rooftop telecom penthouses, volumetric mist halos, and load-reactive ocean surf.
- **100% Local & Burn-In Safe:** Zero AI tokens, always-on secret scrubbing, Public/Redacted Mode, OLED pixel drift, Night Watch dimming, and a continuously roaming status veil.

## Building from Source

### Prerequisites
- **Rust Daemon:** Rust `1.85+` (`rustfmt`, `clippy`).
- **Windows:** .NET 10 SDK (`x64`) and [Inno Setup 6](https://jrsoftware.org/isinfo.php).
- **macOS:** macOS 14+, Xcode 16+, and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

### Verify & Package
```bash
# 1. Rust telemetry daemon
cd daemon && cargo fmt --check && cargo clippy --all-targets --all-features --locked -- -D warnings && cargo test --locked
```

```powershell
# 2. Windows (.NET 10 + Direct3D 11 + Inno Setup)
pwsh -NoProfile -File scripts/package-windows.ps1
```

```bash
# 3. macOS (Swift 6 + Metal 3 + .pkg/.dmg)
./scripts/package-macos.sh
```

See [CONTRIBUTING.md](CONTRIBUTING.md) for coding conventions, DCO sign-off, and full verification commands, and [SECURITY.md](SECURITY.md) for vulnerability reporting and security boundaries.

## Repository Layout

| Directory | Stack | Purpose |
| --- | --- | --- |
| [`daemon/`](daemon/README.md) | Rust 2024 (`unsafe_code = forbid`) | Unprivileged local background telemetry service (`127.0.0.1:19773` + Tailscale IP) |
| [`windows/`](windows/README.md) | C# / .NET 10 + Direct3D 11 + Direct2D | Native Windows `.scr` screen saver, desktop monitor app, and `Vigilia.Core` |
| [`macos/`](macos/README.md) | Swift 6 + Metal 3 + CoreText | Native macOS `Vigilia.saver`, `Vigilia.app`, and `VigiliaCoreTests` |
| [`protocol/`](protocol/README.md) | JSON Schema (Draft 2020-12) | Shared telemetry contract and hardware palettes |
| [`scripts/`](scripts/README.md) | Inno Setup, PowerShell & Bash | Native Windows Setup wizard & macOS `.pkg`/`.dmg` packagers |
| [`docs/`](docs/INSTALL.md) | Markdown | [Install Guide](docs/INSTALL.md), [ADRs](docs/adr/), [Security](docs/security/threat-model.md) |

## License

[MIT](LICENSE)

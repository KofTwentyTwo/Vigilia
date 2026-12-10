# Vigilia

Cross-platform **Windows (`.scr` / Direct3D 11 + Direct2D)** and **macOS (`.saver` / Metal 3 + CoreText)** 3D GPU screen saver backed by a read-only **Rust telemetry daemon** (`vigilia-daemon`).

Vigilia visualizes live hardware load, inter-machine links, thermal bottlenecks, and real-time T3 Code engineering activity inside a photorealistic, zero-filler **3D Mainframe Metropolis** inspired by 1995 *Hackers* ("The Gibson") and IBM Z / System 360 architecture.

![Vigilia 3D Mainframe Metropolis](docs/design/live/verify-v6-flythrough.png)

[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)

| | |
| --- | --- |
| **Tier** | Internal ([KofTwentyTwo standards](https://github.com/KofTwentyTwo/standards)) |
| **Version** | `0.1.0` |
| **Platforms** | Windows 10/11 (`x64`) · macOS 14+ (`arm64` / `x86_64`) |

## Key Capabilities

- **Strictly Real-Entity Skyline (Zero Filler):** Every building represents a real machine or workload from live telemetry — the local host, discovered Tailscale/T3 peers (`online` and `t3_linked_no_telemetry` smoked-glass towers, `offline` steel lattice), active T3 Code threads (foreground compute pavilions), and the local LLM digest service when active.
- **Hardware-Resource Building Scaling:** Every fleet tower's height, horizontal footprint, spires, and orbital/shockwave rings scale logarithmically with actual machine capacity (**RAM GB, logical CPU cores, and GPU VRAM**).
- **Transparent Gossamer Links & Smooth Thermal Envelopes:** Active entities connect via semi-transparent parabolic energy arcs with restrained drifting data motes. Overloaded nodes (`>= 85%` CPU or GPU) trigger smoothly ramped, exponentially eased crimson shockwave rings (zero abrupt pop-in/out).
- **True Native HDR on Windows & macOS:** Automatic **scRGB 16-bit floating-point HDR** (`DXGI_FORMAT_R16G16B16A16_Float` + `RgbFullG10NoneP709`) on Windows HDR displays and **Metal 3 Extended Dynamic Range (EDR)** (`rgba16Float` + `extendedLinearDisplayP3`) on macOS HDR/XDR displays, with seamless SDR fallback.
- **Anti-Burn-In Roaming 60% Live Telemetry Overlay:** Resolution-independent floating HUD (`Fleet Telemetry`, `Mission Digest`, `Active Agents`, and `Live Ops / Code Stream`) that continuously glides across all four screen quadrants on a slow incommensurate Lissajous orbit with a 4-sided feathered veil, plus OLED pixel drift and Night Watch dimming.
- **Privacy & Security by Default:** Always-on secret scrubbing inside `vigilia-daemon`, Public / Redacted Mode (`R` or settings toggle), read-only SQLite access (`PRAGMA query_only = ON`), and zero `0.0.0.0` listeners.

## Repository Layout

| Directory | Stack | Purpose |
| --- | --- | --- |
| [`daemon/`](daemon/README.md) | Rust 2024 (`unsafe_code = forbid`) | Unprivileged background telemetry daemon (`:19773` on `127.0.0.1` + Tailscale IP) collecting CPU/RAM/GPU/VRAM specs, read-only T3 Code WAL state, Tailscale peers, and optional local-LLM digest |
| [`windows/`](windows/README.md) | C# / .NET 10 + Direct3D 11 + Direct2D (`Vortice.Windows`) | Native Windows `.scr` screen saver (`/s`, `/p <hwnd>`, `/c`, `--windowed`, `--demo`, `--capture`) and unit-tested `Vigilia.Core` |
| [`macos/`](macos/README.md) | Swift 6 + Metal 3 + CoreText (XcodeGen + SPM) | Native macOS `Vigilia.saver` bundle (`ScreenSaverView`), `VigiliaPreview.app` dev harness, and `VigiliaCoreTests` |
| [`protocol/`](protocol/README.md) | JSON Schema (Draft 2020-12) + JSON | Shared wire contract (`snapshot.v1.schema.json`) and canonical palettes (`palettes.json`) |
| [`scripts/`](scripts/README.md) | PowerShell & Bash | Unprivileged installers, uninstallers, and Release package builders (Windows `.zip`, macOS `.dmg` / `.pkg` / `.tar.gz`) |
| [`docs/`](docs/INSTALL.md) | Markdown | [Install & Packaging Guide](docs/INSTALL.md), [ADRs](docs/adr/), [Threat Model](docs/security/threat-model.md), [Fuzzing](docs/security/fuzzing.md) |

## Installation & Release Packaging

See **[docs/INSTALL.md](docs/INSTALL.md)** for full installation, Tailscale fleet pairing, and troubleshooting instructions.

### Windows (Unprivileged Local Install or Self-Contained Release Zip)

```powershell
# Build & package a self-contained redistributable release zip in dist/vigilia-0.1.0-win-x64.zip
pwsh -File scripts/package-windows.ps1

# Or build & install directly for the current user (%LOCALAPPDATA%\Vigilia + logon Scheduled Task)
pwsh -File scripts/install-windows.ps1 -ActivateScreenSaver

# Uninstall cleanly
pwsh -File scripts/uninstall-windows.ps1
```

For quick local windowed preview from the repo root, run `Launch-Vigilia.cmd`.

### macOS (Unprivileged Local Install or `.dmg` / `.pkg` Release Package)

```bash
# Build & package redistributable .dmg, .pkg, and .tar.gz installers in dist/
./scripts/package-macos.sh

# Or build & install directly for the current user (LaunchAgent + ~/Library/Screen Savers/Vigilia.saver)
./scripts/install-macos.sh

# Uninstall cleanly
./scripts/uninstall-macos.sh
```

## Developer Quick Start

### 1. Rust Telemetry Daemon

```powershell
cd daemon
cargo fmt --check
cargo clippy --all-targets --all-features -- -D warnings -W clippy::pedantic
cargo test
cargo run -- --demo
```

### 2. Windows Screen Saver

```powershell
cd windows
dotnet format Vigilia.slnx --verify-no-changes --no-restore
dotnet build Vigilia.slnx -c Release -p:Platform=x64 -warnaserror
dotnet test Vigilia.slnx -c Release -p:Platform=x64 --no-build
.\src\Vigilia.Windows\bin\Release\net10.0-windows10.0.19041.0\Vigilia.exe --validate-shaders
.\src\Vigilia.Windows\bin\Release\net10.0-windows10.0.19041.0\Vigilia.exe --windowed --demo
```

### 3. macOS Screen Saver (on macOS 14+ with Xcode 16+ & XcodeGen)

```bash
cd macos
swift test
xcodegen generate
xcodebuild -project Vigilia.xcodeproj -scheme VigiliaSaver -configuration Release build
xcodebuild -project Vigilia.xcodeproj -scheme VigiliaPreview -configuration Release build
```

### Windowed Mode Hotkeys

| Key | Action |
| --- | --- |
| `1` / `2` / `3` | Switch camera (`Flythrough` / `Grand Aerial` / `Canyon Dive`) |
| `T` | Cycle color theme (`IBM Cobalt` / `S/360 Green` / `3279 Amber`) |
| `S` | Trigger synthetic bottleneck surge test |
| `N` | Toggle Night Watch dimmed mode |
| `R` | Toggle Public / Redacted Mode |
| `ESC` | Exit |

## Security & Standards

- **Coding Standards:** Follows [KofTwentyTwo standards](https://github.com/KofTwentyTwo/standards) (Internal tier) — 3-space indentation (YAML 2-space), LF line endings (`.cmd` CRLF), warnings-as-errors across Rust (`unsafe_code = forbid`), C# (`Meziantou.Analyzer` + `EnforceCodeStyleInBuild`), and Swift 6 strict concurrency. See [CONTRIBUTING.md](CONTRIBUTING.md).
- **Security:** See [SECURITY.md](SECURITY.md), [docs/security/threat-model.md](docs/security/threat-model.md), and [docs/security/fuzzing.md](docs/security/fuzzing.md).
- **License:** [MIT](LICENSE).

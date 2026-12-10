# Vigilia Installation & Packaging Guide

This guide covers installing Vigilia from prebuilt release packages or building packages from source on **Windows** and **macOS**, plus pairing multiple machines over Tailscale.

No administrator or `sudo` privileges are required on either operating system.

---

## Windows Installation (`win-x64`)

### Prerequisites (Source Builds Only)

End users installing from the prebuilt self-contained zip (`vigilia-0.1.0-win-x64.zip`) need **no** .NET runtime or Rust toolchain — everything is bundled.

For building from source:
- Windows 10/11 (x64) with Direct3D 11 GPU
- [.NET 10 SDK](https://dotnet.microsoft.com/)
- [Rust toolchain](https://rustup.rs/) (1.85+)

### Option A: Install from a Release Zip Package

1. Extract `vigilia-0.1.0-win-x64.zip` to a temporary folder.
2. Double-click **`Install-Vigilia.cmd`** (or run in PowerShell):
   ```powershell
   pwsh -ExecutionPolicy Bypass -File .\Install-Vigilia.ps1 -ActivateScreenSaver
   ```
3. The installer will:
   - Copy `vigilia-daemon.exe` and the self-contained `Vigilia.scr` / `Vigilia.exe` bundle (including JetBrains Mono fonts) to `%LOCALAPPDATA%\Vigilia\bin\`.
   - Register and start an unprivileged logon Scheduled Task named `VigiliaTelemetryDaemon` listening on `http://127.0.0.1:19773` (and your local Tailscale IP if present).
   - Verify `http://127.0.0.1:19773/healthz`.
   - Optionally configure Windows Screen Saver (`HKCU\Control Panel\Desktop\SCRNSAVE.EXE`) when `-ActivateScreenSaver` is passed, and create a Start Menu shortcut for windowed viewing.

### Option B: Build & Install Directly from Source

```powershell
pwsh -File scripts/install-windows.ps1 -ActivateScreenSaver
```

### Option C: Build a Redistributable Windows Release Zip

```powershell
pwsh -File scripts/package-windows.ps1
```

Outputs:
- `dist/vigilia-0.1.0-win-x64/` — unpacked self-contained release folder
- `dist/vigilia-0.1.0-win-x64.zip` — redistributable archive containing binaries, fonts, `Install-Vigilia.cmd` / `.ps1`, `Uninstall-Vigilia.cmd` / `.ps1`, `Launch-Vigilia.cmd`, and docs
- `dist/SHA256SUMS.txt` — SHA-256 verification checksum

### Configuring & Testing on Windows

- **Open Settings Dialog:** `& "$env:LOCALAPPDATA\Vigilia\bin\saver\Vigilia.scr" /c`
- **Launch Windowed Preview (Live Daemon):** `& "$env:LOCALAPPDATA\Vigilia\bin\saver\Vigilia.exe" --windowed`
- **Launch Windowed Preview (Demo Mode):** `& "$env:LOCALAPPDATA\Vigilia\bin\saver\Vigilia.exe" --windowed --demo`
- **Windows Screen Saver Settings:** Open **Start → Change screen saver**, choose **Vigilia**, click **Settings…** to pick theme / Redacted Mode / multi-monitor mode, or **Preview**.

### Uninstalling on Windows

Double-click `Uninstall-Vigilia.cmd` from your install folder or run:

```powershell
pwsh -File scripts/uninstall-windows.ps1
# Add -PurgeConfig to also delete %APPDATA%\Vigilia\vigilia.toml and user settings
pwsh -File scripts/uninstall-windows.ps1 -PurgeConfig
```

---

## macOS Installation (`arm64` / `x86_64`)

### Prerequisites (Source Builds Only)

End users installing from a prebuilt `.dmg`, `.pkg`, or `.tar.gz` only need macOS 14 (Sonoma) or newer with a Metal 3 capable Mac.

For building from source:
- macOS 14+ with Xcode 16+ (Swift 6 + Metal 3)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)
- [Rust toolchain](https://rustup.rs/) (1.85+)

### Option A: Install from a Release `.dmg` or `.tar.gz` Package

1. Open `vigilia-0.1.0-macos-<arch>.dmg` (or extract `vigilia-0.1.0-macos-<arch>.tar.gz`).
2. Double-click **`Install-Vigilia.command`** (or run `./install-macos.sh --prebuilt <bundle-dir>`).
3. The installer will:
   - Install `vigilia-daemon` to `~/.local/bin/vigilia-daemon`.
   - Install `Vigilia.saver` to `~/Library/Screen Savers/Vigilia.saver` and clear quarantine xattrs.
   - Install `VigiliaPreview.app` to `~/Applications/VigiliaPreview.app` (if present in the bundle).
   - Register and start the unprivileged `LaunchAgent` at `~/Library/LaunchAgents/com.koftwentytwo.vigilia.daemon.plist`.
   - Verify `http://127.0.0.1:19773/healthz`.
4. Open **System Settings → Screen Saver** and select **Vigilia**.

### Option B: Install from a Native `.pkg` Installer

Run `vigilia-0.1.0-macos-<arch>.pkg` (built with `pkgbuild` by `scripts/package-macos.sh`) to install `vigilia-daemon`, `Vigilia.saver`, and the `LaunchAgent` into your user home directory without root privileges.

### Option C: Build & Install Directly from Source

```bash
./scripts/install-macos.sh
```

### Option D: Build Redistributable macOS Release Packages (`.dmg`, `.pkg`, `.tar.gz`)

```bash
./scripts/package-macos.sh
```

Outputs under `dist/`:
- `vigilia-0.1.0-macos-<arch>.dmg` — Finder disk image with `Vigilia.saver`, `VigiliaPreview.app`, `vigilia-daemon`, and double-clickable `Install-Vigilia.command` / `Uninstall-Vigilia.command`
- `vigilia-0.1.0-macos-<arch>.pkg` — native macOS user-domain installer package
- `vigilia-0.1.0-macos-<arch>.tar.gz` — compressed release tarball
- `SHA256SUMS.txt` — SHA-256 verification checksums

### Uninstalling on macOS

Double-click `Uninstall-Vigilia.command` or run:

```bash
./scripts/uninstall-macos.sh
# Pass --purge-config to also remove ~/.config/vigilia/
./scripts/uninstall-macos.sh --purge-config
```

---

## Fleet Telemetry & Tailscale Pairing (`vigilia.toml`)

Vigilia automatically discovers linked peers from local T3 Code environment links (`~/.t3/userdata/statev2.sqlite`) and resolves their IPs via Tailscale (`tailscale status --json`). To collect live CPU/RAM/GPU/VRAM telemetry from another machine:

1. Install and run `vigilia-daemon` on each fleet machine.
2. Create or edit `vigilia.toml`:
   - **Windows:** `%APPDATA%\Vigilia\vigilia.toml`
   - **macOS:** `~/Library/Application Support/Vigilia/vigilia.toml`
   - **Linux:** `~/.config/vigilia/vigilia.toml`
3. Configure a shared bearer token (recommended) and any manual peers:
   ```toml
   port = 19773
   peer_bearer_token = "replace-with-a-random-32-byte-secret"

   # Optional: manually add peers or pin Tailscale IPs for T3-linked peer labels
   [[peers]]
   label = "Dark Horse"
   host = "100.83.9.85"
   port = 19773

   # Optional: enable local LLM mission digest (disabled by default)
   [llm]
   enabled = false
   base_url = "http://127.0.0.1:11434/v1"
   model = "qwen2.5:7b-instruct"
   ```
4. Restart `vigilia-daemon`. Remote machines with live telemetry scale their 3D buildings automatically according to their reported CPU cores, total RAM, and GPU VRAM.

---

## Troubleshooting

- **Screen saver shows `DAEMON LINK LOST — RECONNECTING`:** Verify the daemon is running with `curl http://127.0.0.1:19773/healthz`. On Windows, check Task Scheduler (`VigiliaTelemetryDaemon`); on macOS, check `~/Library/Logs/vigilia-daemon.err.log`.
- **macOS `legacyScreenSaver` sandbox blocks localhost HTTP:** `vigilia-daemon` automatically writes an atomic snapshot file to `~/.local/share/vigilia/snapshot.json` (and `~/Library/Application Support/Vigilia/snapshot.json`), which `Vigilia.saver` falls back to automatically.
- **No GPU stats on Windows:** Ensure `nvidia-smi` is on `PATH` (standard NVIDIA driver install). CPU cores and total RAM are always collected via OS APIs.

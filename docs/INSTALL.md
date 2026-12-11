# Installing Vigilia

Vigilia uses standard, double-click native installers on both **Windows** and **macOS** — no terminal commands, runtimes, or administrator passwords required.

---

## Windows

1. Download **`Vigilia-0.2.0-Windows-Setup.exe`** from the Releases page.
2. Double-click **`Vigilia-0.2.0-Windows-Setup.exe`** and click through the Setup wizard.
   - Leave **"Set Vigilia as my active Windows screen saver"** checked to activate it right away.
   - Use **Start Menu → Vigilia → Vigilia Screen Saver Settings** to customize color theme, Redacted Mode, or multi-monitor mode.
   - Use **Start Menu → Vigilia → Vigilia Windowed Preview** to preview it in a resizable window anytime.
3. **To uninstall:** Open **Windows Settings → Apps → Installed Apps**, select **Vigilia Screen Saver**, and click **Uninstall**.

---

## macOS

1. Download **`Vigilia-0.2.0-macOS.pkg`** (or open **`Vigilia-0.2.0-macOS.dmg`** and double-click **Install Vigilia.pkg**).
2. Follow the macOS Installer wizard.
   - Installs into your user account (`~/Library/Screen Savers/Vigilia.saver` and `~/Applications/Vigilia Preview.app`) and starts the lightweight local telemetry service automatically.
3. Open **System Settings → Screen Saver**, scroll to the bottom, and choose **Vigilia**.
   - Click **Options…** to pick a color theme, toggle Redacted Mode, or switch between Unified Panoramic Span and Mirror mode.
4. **To uninstall:** Remove `Vigilia.saver` from `~/Library/Screen Savers/` and `Vigilia Preview.app` from `~/Applications/` (or run `./scripts/uninstall-macos.sh` from a source checkout).

---

## Optional: Pairing Multiple Machines over Tailscale

Vigilia works standalone out of the box (100% local, zero AI tokens). If you want multiple Macs and Windows PCs on your Tailscale network to display each other's live CPU, RAM, and GPU telemetry:

1. Install Vigilia on each machine.
2. Edit `vigilia.toml`:
   - **Windows:** `%APPDATA%\Vigilia\vigilia.toml`
   - **macOS:** `~/Library/Application Support/Vigilia/vigilia.toml`
3. Add the same shared `bearer_token` and your peer machines' Tailscale IPs:
   ```toml
   [tailnet]
   enabled = true
   port = 19773
   bearer_token = "replace-with-a-random-secret"
   allow_unauthenticated_tailnet = false

   [[peers]]
   label = "Grogu"
   tailscale_ip = "100.x.y.z"
   port = 19773
   ```

---

<details>
<summary><strong>Developer &amp; Source Build Instructions (Advanced)</strong></summary>

### Prerequisites
- **Windows:** .NET 10 SDK, Rust 1.85+, and [Inno Setup 6](https://jrsoftware.org/isinfo.php) (`winget install JRSoftware.InnoSetup`).
- **macOS:** macOS 14+, Xcode 16+, [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`), and Rust 1.85+.

### Building Native Installers from Source

**Windows (`dist/Vigilia-0.2.0-Windows-Setup.exe`):**
```powershell
pwsh -File scripts/package-windows.ps1
```

**macOS (`dist/Vigilia-0.2.0-macOS.pkg` & `dist/Vigilia-0.2.0-macOS.dmg`):**
```bash
./scripts/package-macos.sh
```

</details>

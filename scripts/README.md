# Vigilia Scripts (`/scripts`)

Unprivileged installers, uninstallers, and release packaging scripts for Windows and macOS.

| Script | Platform | Purpose |
| --- | --- | --- |
| [`install-windows.ps1`](install-windows.ps1) | Windows | Builds from source (or installs from `-PrebuiltDir`), copies `vigilia-daemon.exe` + self-contained `Vigilia.scr`/`Vigilia.exe` to `%LOCALAPPDATA%\Vigilia\bin\`, registers & starts logon Scheduled Task `VigiliaTelemetryDaemon`, verifies `/healthz`, and optionally activates Vigilia as the active Windows Screen Saver (`-ActivateScreenSaver`) |
| [`uninstall-windows.ps1`](uninstall-windows.ps1) | Windows | Stops daemon/saver, unregisters `VigiliaTelemetryDaemon`, restores screen saver registry key if pointing to Vigilia, removes `%LOCALAPPDATA%\Vigilia\bin\` and Start Menu shortcut (`-PurgeConfig` also deletes `%APPDATA%\Vigilia`) |
| [`package-windows.ps1`](package-windows.ps1) | Windows | Runs Release builds (`cargo build --release --locked` + self-contained `dotnet publish -c Release -r win-x64`), validates shaders, bundles `Install-Vigilia.cmd`/`.ps1`, `Uninstall-Vigilia.cmd`/`.ps1`, `Launch-Vigilia.cmd`, and docs into `dist/vigilia-0.1.0-win-x64.zip` with `SHA256SUMS.txt` |
| [`install-macos.sh`](install-macos.sh) | macOS | Builds from source (or installs from `--prebuilt <dir>`), installs `vigilia-daemon` (`~/.local/bin`), `Vigilia.saver` (`~/Library/Screen Savers`), optional `VigiliaPreview.app` (`~/Applications`), registers & starts `LaunchAgent`, and verifies `/healthz` |
| [`uninstall-macos.sh`](uninstall-macos.sh) | macOS | Unloads `LaunchAgent`, removes `vigilia-daemon`, `Vigilia.saver`, and `VigiliaPreview.app` (`--purge-config` also deletes `~/.config/vigilia`) |
| [`package-macos.sh`](package-macos.sh) | macOS | Builds Release `vigilia-daemon`, `Vigilia.saver`, and `VigiliaPreview.app` on macOS and produces redistributable `.dmg`, `.pkg` (user-domain), and `.tar.gz` installers plus `SHA256SUMS.txt` in `dist/` |

See [docs/INSTALL.md](../docs/INSTALL.md) for detailed usage instructions.

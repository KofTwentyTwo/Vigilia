# Vigilia macOS Screen Saver (`/macos`)

Native **macOS Swift 6 + Metal 3 + CoreText** 3D screen saver (`Vigilia.saver`) and windowed development harness (`VigiliaPreview.app`), built with zero third-party Swift dependencies.

## Targets

| Target | Defined In | Role |
| --- | --- | --- |
| `VigiliaCore` | `Package.swift` & `project.yml` | Pure `Sendable` Swift 6 protocol models, logarithmic hardware-resource scaling (`computeHardwareScale`), Catmull-Rom camera splines, SSE parser, atomic snapshot file fallback, palettes, and settings persistence |
| `VigiliaSaver` (`Vigilia.saver`) | `project.yml` | Native `ScreenSaverView` bundle with 4× MSAA Metal 3 HDR pipeline, flat integer-hashed PBR glass shaders, smooth thermal shockwave envelopes, CoreText 60% HUD rasterizer, and native Configure Sheet |
| `VigiliaPreview` (`VigiliaPreview.app`) | `project.yml` | Windowed interactive macOS app for live debugging and camera/theme hotkeys (`1/2/3`, `T`, `S`, `N`, `R`, `ESC`) |
| `VigiliaCoreTests` | `Package.swift` & `project.yml` | Swift Testing suite verifying protocol decoding, redaction, hardware scaling, camera clearances, and packet congestion physics |

## Sandbox Resilience

macOS `legacyScreenSaver.appex` runs inside an App Sandbox that can restrict loopback sockets depending on OS configuration. `TelemetryClient` connects to `http://127.0.0.1:19773/v1/stream` first and seamlessly falls back to the daemon's atomically updated JSON snapshot file (`~/.local/share/vigilia/snapshot.json` / `~/Library/Application Support/Vigilia/snapshot.json`).

## Build, Lint & Test (macOS 14+ / Xcode 16+)

```bash
cd macos
swift test
swiftlint --strict
xcodegen generate
xcodebuild -project Vigilia.xcodeproj -scheme VigiliaSaver -configuration Release build
xcodebuild -project Vigilia.xcodeproj -scheme VigiliaPreview -configuration Release build
```

To build redistributable macOS packages (`.dmg`, `.pkg`, `.tar.gz`) under `dist/`:

```bash
../scripts/package-macos.sh
```

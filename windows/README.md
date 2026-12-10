# Vigilia Windows Screen Saver (`/windows`)

Native **Windows Direct3D 11 + Direct2D/DirectWrite** 3D screen saver (`Vigilia.scr` / `Vigilia.exe`) built on .NET 10 and `Vortice.Windows`.

## Projects

| Project | Role |
| --- | --- |
| [`src/Vigilia.Core`](src/Vigilia.Core/) | Pure, platform-agnostic scene builder, logarithmic hardware-resource scaling (`ComputeHardwareScale`), Catmull-Rom camera splines, SSE telemetry client, snapshot redaction, and palette definitions |
| [`src/Vigilia.Windows`](src/Vigilia.Windows/) | WinForms + D3D11/D2D1 host handling `/s`, `/p <hwnd>`, `/c`, multi-monitor roles, 4× MSAA HDR rendering, flat integer-hashed PBR glass shaders, smooth thermal shockwave envelopes, 60% resolution-scaled Direct2D overlay, and settings dialog |
| [`tests/Vigilia.Core.Tests`](tests/Vigilia.Core.Tests/) | xUnit test suite covering protocol parsing, redaction, palettes, camera continuity, hardware scaling, packet congestion, and SSE framing |

## Command-Line Modes

| Arguments | Behavior |
| --- | --- |
| `/s` | Full-screen Windows screen saver mode (all monitors, wake guard active) |
| `/p <hwnd>` | Windows Screen Saver Control Panel mini-preview embedded inside `<hwnd>` |
| `/c` | Native Vigilia Settings configuration dialog |
| `--windowed [--demo] [--role primary\|secondary]` | Resizable windowed live or demo viewer with interactive hotkeys |
| `--validate-shaders` | Compiles all 15 embedded HLSL SM 5.0 shaders and exits `0` on success |
| `--capture <file.png> [--demo] [--width 1920] [--height 1080] [--camera flythrough\|aerial\|canyon]` | Renders a single off-screen HDR frame to PNG for automated visual verification |

## Build, Format, Test & Publish

```powershell
cd windows
dotnet format Vigilia.slnx --verify-no-changes --no-restore
dotnet build Vigilia.slnx -c Release -p:Platform=x64 -warnaserror
dotnet test Vigilia.slnx -c Release -p:Platform=x64 --no-build
.\src\Vigilia.Windows\bin\Release\net10.0-windows10.0.19041.0\Vigilia.exe --validate-shaders
```

To create a self-contained redistributable Windows package (`dist/vigilia-0.1.0-win-x64.zip`):

```powershell
pwsh -File ..\scripts\package-windows.ps1
```

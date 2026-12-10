# Contributing to Vigilia

Vigilia follows the [KofTwentyTwo standards](https://github.com/KofTwentyTwo/standards) (Internal tier).

## Conventions

- **Indentation:** 3 spaces everywhere (YAML at 2 spaces), LF line endings (except `.cmd`/`.bat` at CRLF).
- **Commits:** Conventional Commits (`feat:`, `fix:`, `docs:`, `chore:`) with DCO `Signed-off-by`.
- **Warnings as errors:** All Rust (`unsafe_code = forbid`), C#/.NET (`Meziantou.Analyzer` + `EnforceCodeStyleInBuild`), and Swift 6 targets build with warnings treated as errors.
- **Core coverage:** Pure core libraries (`daemon` core modules, `Vigilia.Core`, `VigiliaCore` Swift) target high unit-test coverage and zero platform UI dependencies.
- **ADRs:** Architectural decisions live in [`docs/adr/`](docs/adr/).

## Verification Checklist

1. **Daemon (Rust):**
   ```bash
   cd daemon
   cargo fmt --check
   cargo clippy --all-targets --all-features -- -D warnings -W clippy::pedantic
   cargo test
   ```
2. **Windows (.NET 10):**
   ```powershell
   cd windows
   dotnet format Vigilia.slnx --verify-no-changes --no-restore
   dotnet build Vigilia.slnx -c Release -p:Platform=x64 -warnaserror
   dotnet test Vigilia.slnx -c Release -p:Platform=x64 --no-build
   .\src\Vigilia.Windows\bin\Release\net10.0-windows10.0.19041.0\Vigilia.exe --validate-shaders
   ```
3. **macOS (Swift 6, on macOS 14+):**
   ```bash
   cd macos
   swift test
   swiftlint --strict
   xcodegen generate
   xcodebuild -project Vigilia.xcodeproj -scheme VigiliaSaver -configuration Release build
   xcodebuild -project Vigilia.xcodeproj -scheme VigiliaPreview -configuration Release build
   ```
4. **Release Packaging:**
   - Windows: `pwsh -File scripts/package-windows.ps1`
   - macOS: `./scripts/package-macos.sh`

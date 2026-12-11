# Releasing Vigilia

Vigilia follows strict [Semantic Versioning 2.0.0](https://semver.org/) (`vMAJOR.MINOR.PATCH`, with optional `-alpha.N` / `-beta.N` / `-rc.N` prerelease suffixes) and builds/publishes native Windows and macOS installers automatically on both **GitHub Releases** and **Gitea Releases**.

## Cutting a Release

1. Update the version to `X.Y.Z` across all three manifests:
   - `daemon/Cargo.toml` (`version = "X.Y.Z"`) — then run `cargo update --workspace` in `daemon/`
   - `windows/Directory.Build.props` (`<VersionPrefix>X.Y.Z</VersionPrefix>`)
   - `macos/project.yml` (`MARKETING_VERSION: "X.Y.Z"`, increment `CURRENT_PROJECT_VERSION`)
2. Add a `## [X.Y.Z] - YYYY-MM-DD` section to `CHANGELOG.md`.
3. Verify manifest alignment locally:
   ```powershell
   pwsh -NoProfile -File scripts/Verify-Version.ps1 -Tag vX.Y.Z
   ```
4. Commit on `main`, create an annotated tag, and push to both forges:
   ```powershell
   git tag -a vX.Y.Z -m "Vigilia vX.Y.Z"
   git push origin main vX.Y.Z
   git push github main vX.Y.Z
   ```

Both **GitHub Actions** (`.github/workflows/release.yml`) and **Gitea Actions** (`.gitea/workflows/build.yaml`) automatically verify tag ancestry + SemVer alignment, run Rust/Windows/macOS tests, build native installers, sign & notarize when signing credentials are configured, compute SHA-256 checksums, and publish the release with extracted `CHANGELOG.md` notes.

---

## Code Signing Configuration

Both `scripts/package-windows.ps1` and `scripts/package-macos.sh` support automatic code signing and verification when the variables/secrets below are configured on the repository (or `release` environment). Set `REQUIRE_WINDOWS_SIGNING=true` / `REQUIRE_MACOS_SIGNING=true` once configured so unsigned builds fail loudly.

### Windows — Azure Artifact Signing (`kof22signing`)

Uses KofTwentyTwo's existing Azure Artifact Signing account (`https://eus.codesigning.azure.net/`, account `kof22signing`, profile `releases`, subject `CN=James Maes, O=James Maes, L=Chester, S=il, C=US`).

| Kind | Name | Value |
| --- | --- | --- |
| Variable | `AZURE_TENANT_ID` | `4ebeb0ad-5782-487a-a1b4-5080255774cf` |
| Variable | `AZURE_SUBSCRIPTION_ID` | `8ef2479e-3346-4cba-93ad-101c6cd237a0` |
| Variable | `AZURE_CLIENT_ID` | Entra App client ID with `Artifact Signing Certificate Profile Signer` role on `kof22signing/releases` |
| Variable | `ARTIFACT_SIGNING_ENDPOINT` | `https://eus.codesigning.azure.net/` |
| Variable | `ARTIFACT_SIGNING_ACCOUNT` | `kof22signing` |
| Variable | `ARTIFACT_SIGNING_PROFILE` | `releases` |
| Variable | `ARTIFACT_SIGNING_SUBJECT` | `CN=James Maes, O=James Maes, L=Chester, S=il, C=US` |
| Variable | `REQUIRE_WINDOWS_SIGNING` | `true` (enforces signing) |
| Secret *(Gitea only)* | `AZURE_CLIENT_SECRET` | Entra App client secret (GitHub Actions uses secretless OIDC federated credential instead) |

### macOS — Apple Developer ID Signing & Notarization

Signs `vigilia-daemon`, `Vigilia.saver`, `Vigilia Preview.app`, and `Vigilia-<version>-macOS.dmg` with **Developer ID Application** (Hardened Runtime + secure timestamp), signs `Vigilia-<version>-macOS.pkg` with **Developer ID Installer**, and notarizes + staples both via `xcrun notarytool` + `xcrun stapler`.

| Kind | Name | Value |
| --- | --- | --- |
| Variable | `APPLE_SIGN_IDENTITY` | `Developer ID Application: MMLT Holdings LLC (7UC2HETAN9)` |
| Variable | `APPLE_INSTALLER_IDENTITY` | `Developer ID Installer: MMLT Holdings LLC (7UC2HETAN9)` *(create in Apple Developer Portal if not yet issued)* |
| Variable | `APPLE_API_KEY_ID` | App Store Connect API Key ID (for `notarytool`) |
| Variable | `APPLE_API_ISSUER_ID` | App Store Connect Issuer UUID |
| Variable | `REQUIRE_MACOS_SIGNING` | `true` (enforces signing) |
| Secret | `APPLE_DEV_ID_APP_P12_B64` | Base64-encoded `.p12` export of `Developer ID Application` cert + private key |
| Secret | `APPLE_DEV_ID_APP_P12_PASSWORD` | Password protecting `APPLE_DEV_ID_APP_P12_B64` |
| Secret | `APPLE_DEV_ID_INSTALLER_P12_B64` | Base64-encoded `.p12` export of `Developer ID Installer` cert + private key |
| Secret | `APPLE_DEV_ID_INSTALLER_P12_PASSWORD` | Password protecting `APPLE_DEV_ID_INSTALLER_P12_B64` |
| Secret | `APPLE_API_KEY_P8_B64` | Base64-encoded App Store Connect `.p8` key file |

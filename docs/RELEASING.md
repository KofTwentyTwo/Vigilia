# Releasing Vigilia

Vigilia follows strict [Semantic Versioning 2.0.0](https://semver.org/) (`vMAJOR.MINOR.PATCH`, with optional `-alpha.N` / `-beta.N` / `-rc.N` prerelease suffixes). All CI builds, tests, signing, and releases run natively on **Gitea Actions** (`git.kof22.com/KofTwentyTwo/Vigilia`) via KofTwentyTwo's self-hosted Windows (`kof-windows-amd64`) and Grogu runners (`kof-macos-arm64` for macOS branch builds and `kof-macos-arm64-release` for approved version tags). GitHub is maintained automatically as a read-only push mirror from Gitea.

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
4. Before tagging, verify that Grogu's protected account has Rust, XcodeGen and PowerShell 7.4 or later. Confirm the release controller can admit both `macos` and `release-notes` for the approved workflow and tag. Windows assets can become public while the Mac job is queued.
5. After the reviewed change merges, set `$approvedCommit` to the approved commit on `main`. Push only the signed tag to Gitea.
   ```powershell
   git tag -s vX.Y.Z -m "Vigilia vX.Y.Z" $approvedCommit
   git push origin refs/tags/vX.Y.Z
   ```

Gitea Actions (`.gitea/workflows/build.yaml`) automatically verifies SemVer tag alignment, runs Rust/Windows/macOS tests, builds native installers (`Vigilia-X.Y.Z-Windows-Setup.exe`, `Vigilia-X.Y.Z-macOS.pkg`, `Vigilia-X.Y.Z-macOS.dmg`), signs & notarizes when signing credentials are configured, computes SHA-256 checksums, and publishes the Gitea Release with extracted `CHANGELOG.md` notes.

Grogu checks PowerShell before packaging a release. After both platforms upload their assets, the protected `release-notes` job verifies Grogu before checkout, checks all five expected files and updates the title, notes and prerelease flag.

---

## Code Signing Configuration (Gitea Actions)

Configure Windows signing through the repository or organization settings. For macOS, provide the variables below through Grogu’s protected release environment. The shared workflow does not forward repository signing variables to the packaging script.

### Windows — Azure Artifact Signing (`kof22signing`)

Uses KofTwentyTwo's existing Azure Artifact Signing account (`https://eus.codesigning.azure.net/`, account `kof22signing`, profile `releases`, subject `CN=James Maes, O=James Maes, L=Chester, S=il, C=US`).

| Kind | Name | Value |
| --- | --- | --- |
| Variable | `AZURE_TENANT_ID` | `4ebeb0ad-5782-487a-a1b4-5080255774cf` |
| Variable | `AZURE_CLIENT_ID` | Entra App client ID with `Artifact Signing Certificate Profile Signer` role on `kof22signing/releases` |
| Variable | `ARTIFACT_SIGNING_ENDPOINT` | `https://eus.codesigning.azure.net/` |
| Variable | `ARTIFACT_SIGNING_ACCOUNT` | `kof22signing` |
| Variable | `ARTIFACT_SIGNING_PROFILE` | `releases` |
| Variable | `ARTIFACT_SIGNING_SUBJECT` | `CN=James Maes, O=James Maes, L=Chester, S=il, C=US` |
| Variable | `REQUIRE_WINDOWS_SIGNING` | `true` (enforces signing) |
| Secret | `AZURE_CLIENT_SECRET` | Entra App client secret for the Gitea host runner |

### macOS — Apple Developer ID Signing & Notarization (`james@kof22.com` / Team `UC9R3P8ZUU`)

Signs `vigilia-daemon`, `Vigilia.saver`, `Vigilia Preview.app`, and `Vigilia-<version>-macOS.dmg` with **Developer ID Application** (Hardened Runtime + secure timestamp), signs `Vigilia-<version>-macOS.pkg` with **Developer ID Installer**, and notarizes + staples both via `xcrun notarytool` + `xcrun stapler`.

> **Account status:** Paid Individual Apple Developer team **`UC9R3P8ZUU`** (`James Maes` / `james@kof22.com`). Generate a **Developer ID Application** and **Developer ID Installer** certificate in Apple Developer Portal under team `UC9R3P8ZUU`, and configure them and the notarization credentials only in the protected release account on Grogu. Keep them out of the system keychain and ordinary builds. Leave the job queued until the controller admits the approved tag and workflow.

| Kind | Name | Value |
| --- | --- | --- |
| Variable | `APPLE_SIGN_IDENTITY` | `Developer ID Application: James Maes (UC9R3P8ZUU)` |
| Variable | `APPLE_INSTALLER_IDENTITY` | `Developer ID Installer: James Maes (UC9R3P8ZUU)` |
| Variable | `APPLE_API_KEY_ID` | App Store Connect API Key ID (for `notarytool`) |
| Variable | `APPLE_API_ISSUER_ID` | App Store Connect Issuer UUID |
| Variable | `REQUIRE_SIGNING` | Set to `true` to require both Developer ID identities. |
| Variable | `REQUIRE_NOTARIZATION` | Set to `true` to require signing and a notarization profile or API key. |
| Secret / Keychain | `APPLE_API_KEY_PATH` / `APPLE_NOTARY_PROFILE` | App Store Connect `.p8` key path or stored `notarytool` profile accessible only to the protected release account on Grogu |

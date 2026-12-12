# Security Assurance & Best Practices Scope

## Repository Classification

- **Repository:** `KofTwentyTwo/Vigilia` (primary forge: <https://git.kof22.com/KofTwentyTwo/Vigilia>)
- **Tier:** Internal
- **Owner:** James Maes (`@KofTwentyTwo`)
- **Standards Version:** KofTwentyTwo standards v1.0

## OpenSSF Best Practices Applicability (`K22-REPO-12`)

Vigilia is classified as an **Internal** tier repository hosted primarily on KofTwentyTwo's self-hosted Gitea forge (with automated mirror). Under KofTwentyTwo's repository standards, OpenSSF Best Practices enrollment is mandatory for public Product repositories and optional (`SHOULD`) for Internal tier repositories.

Vigilia still upholds core security engineering practices across all three stacks:

- **Rust (`daemon/`):** `unsafe_code = "forbid"`, strict `clippy::pedantic` + `-D warnings`, locked `Cargo.lock`, `deny.toml`, always-on secret scrubbing, read-only SQLite ingestion, and deterministic fuzz corpus testing (`daemon/tests/fuzz_corpus.rs`).
- **C# / .NET 10 (`windows/`):** `TreatWarningsAsErrors`, `EnforceCodeStyleInBuild`, `Meziantou.Analyzer`, `NuGetAuditMode=all`, committed `packages.lock.json`, and Authenticode code signing via Azure Artifact Signing on release tags.
- **Swift 6 (`macos/`):** Strict concurrency (`complete`), `SWIFT_TREAT_WARNINGS_AS_ERRORS = YES`, `.swift-format`, `.swiftlint.yml`, and zero third-party Swift package dependencies (`Package.resolved`).
- **Threat Model & Fuzzing:** Documented in [threat-model.md](threat-model.md) and [fuzzing.md](fuzzing.md).

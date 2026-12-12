# Security Policy

## Reporting a vulnerability

**Do not open a public issue for a security problem.**

Report it privately through GitHub's
[private vulnerability reporting](https://github.com/KofTwentyTwo/Vigilia/security/advisories/new)
(the repository's **Security** tab, then **Report a vulnerability**), or contact the
security maintainer directly.

Security contact: **James Maes** ([@KofTwentyTwo](https://github.com/KofTwentyTwo)),
maintainer.

Please include the affected version, how to reproduce it, and the impact you see.

## What to expect

KofTwentyTwo follows coordinated vulnerability disclosure. Timeframes are counted
from the day the report arrives and come from the
[KofTwentyTwo security program](https://github.com/KofTwentyTwo/standards/blob/main/policies/security-program.md):

| Step | Target |
| --- | --- |
| Acknowledge the report | 7 days |
| Assess it: confirm or reject, with a severity | 14 days |
| Release a fix for a CRITICAL vulnerability | 7 days |
| Release a fix for a HIGH vulnerability | 30 days |
| Release a fix for a MEDIUM vulnerability | 90 days |
| Release a fix for a LOW vulnerability | The next release |
| Publish the advisory (GitHub Security Advisory, CVE where applicable) | When the fix ships, or 90 days after the report, whichever comes first |

Reporters are credited in the advisory unless they ask not to be.

## Supported versions

| Version | Security fixes |
| --- | --- |
| 0.6.x | Yes |
| Older | No; upgrade to the latest release |

Only the latest minor release receives security fixes; a release line ends when the
next minor version is released.

## Security Boundaries

- `vigilia-daemon` is strictly read-only with respect to T3 Code (`SQLITE_OPEN_READ_ONLY`, `PRAGMA query_only = ON`) and never executes arbitrary commands from peers.
- `vigilia-daemon` never binds `0.0.0.0`; it binds only to `127.0.0.1` and (when available) the local Tailscale interface, enforcing bearer authentication on remote peer endpoints by default.
- See [docs/security/threat-model.md](docs/security/threat-model.md) for the full threat model and mitigations.

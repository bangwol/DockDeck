# Security Policy

## Supported channels

DockDeck has no stable binary release yet. Security fixes target the default
branch and, when one exists, the latest tagged GitHub preview release. Manually
dispatched GitHub Actions artifacts are temporary QA builds, not supported
release channels. Older previews are not maintained.

## Dependency updates

Dependabot checks Swift packages weekly and GitHub Actions on weekdays.
Keep each action pinned to a full commit SHA with its exact release tag in
a trailing comment (`# vX.Y.Z`). [Dependabot alerts do not cover SHA pins](https://docs.github.com/en/code-security/reference/supply-chain-security/dependency-graph-supported-package-ecosystems).

The [Action security workflow](.github/workflows/action-security.yml) checks
tag matches and published upstream advisories for the Actions ecosystem daily
and on pull requests that change `.github/`. Review any matches or unsupported
version ranges against the upstream advisory. For urgent fixes, update the pin
and tag together without waiting for the seven-day version update cooldown.

## Reporting a vulnerability

Use [GitHub private vulnerability reporting](https://github.com/bangwol/DockDeck/security/advisories/new). Do not disclose a suspected vulnerability in a public issue before a fix is available.

Include the affected commit or preview version, macOS version, reproduction steps, and expected impact. Remove API keys, tokens, account identifiers, terminal output containing secrets, and unrelated logs before submitting.

# Releases and versioning

DockDeck is a pre-1.0 project. Public binaries are technical previews until a
Developer ID-signed and notarized build is available. The root `VERSION` file is
the single source of truth for the app's three-part version.

## 0.1.9 preview integration

This preview updates the repository's security checks. App behavior and
Swift dependencies are unchanged from `v0.1.8-preview.1`.

- [#68](https://github.com/bangwol/DockDeck/pull/68) updates the CodeQL
  action to `4.39.7` to address
  [GHSA-r4rr-x8p7-qv2x](https://github.com/github/codeql-action/security/advisories/GHSA-r4rr-x8p7-qv2x).
- [#69](https://github.com/bangwol/DockDeck/pull/69) adds a daily check of
  pinned GitHub Actions against release tags and upstream security advisories.
  Dependabot now checks for Actions updates on weekdays. See the
  [dependency update policy](../SECURITY.md#dependency-updates).

The [v0.1.9-preview.1 release](https://github.com/bangwol/DockDeck/releases/tag/v0.1.9-preview.1)
provides `DockDeck-0.1.9-macos-universal-unsigned.zip` and its SHA-256 checksum.
The ad-hoc signed app supports Apple silicon and Intel Macs running macOS 13
or later. It is not notarized.

## 0.1.8 preview integration

This preview includes the changes since `v0.1.7-preview.1` in
[#58](https://github.com/bangwol/DockDeck/pull/58),
[#59](https://github.com/bangwol/DockDeck/pull/59),
[#64](https://github.com/bangwol/DockDeck/pull/64),
[#65](https://github.com/bangwol/DockDeck/pull/65), and
[#66](https://github.com/bangwol/DockDeck/pull/66).

- [Antigravity](modules/usage.md#antigravity) now requires CLI 1.5.22 or later.
  Background quota checks use `agy usage --json` to avoid opening a browser
  when authentication fails. Checks run every 10–20 minutes and allow 10 seconds
  for the network to reconnect after wake.
- In **Settings → Decks**, use the drag handles to arrange cards, click a
  module name to configure it, and expand **Deck Profiles** for saved layouts.
  Compact panels have a lighter tint and a default corner radius of 15 pt.
- Press `⇧⌘F` to [find a module](modules/catalog.md#finding-modules-and-settings)
  and `⌘Return` to open its details. Press `⌘F` to search Settings. Both searches
  match localized descriptions. Switching to Terminal or clearing a deck
  closes the previous module's detail window.
- GitHub Inbox refreshes changed notification pages. Terminal forwards link
  requests and terminal events through the clipboard guard. SwiftTerm is
  updated to `1.99.6`.
- Background Git and Docker queries, redirects and Quick Action URLs have
  tighter limits. Revoking access clears private GitHub and calendar data.
  SwiftPM builds inherit fewer environment variables, and preview builds,
  attestations and publication use separate permissions.

The [v0.1.8-preview.1 release](https://github.com/bangwol/DockDeck/releases/tag/v0.1.8-preview.1)
provides `DockDeck-0.1.8-macos-universal-unsigned.zip` and its SHA-256 checksum.
The macOS 13+ app and its Claude bridge include Apple silicon and Intel slices.
The app remains ad-hoc signed and unnotarized.

## 0.1.7 preview integration

This preview collects the changes merged since `v0.1.6-preview.1`:
[#56](https://github.com/bangwol/DockDeck/pull/56) and
[#61](https://github.com/bangwol/DockDeck/pull/61).

- Decks fold as the Dock expands instead of hiding. Each side shrinks
  independently from a full panel to an 84 pt status capsule and a 28 pt edge
  tab, then expands when room returns. Folded controls open module details or
  restore the existing terminal session.
- Usage adds an opt-in [Antigravity](modules/usage.md#antigravity) provider.
  When enabled, DockDeck runs the installed official CLI in headless mode and
  shows the Gemini 5-hour and weekly limits, plus third-party limits once they
  are used. DockDeck never reads Antigravity credentials.
- Usage rows adapt when three providers share the panel, and
  **Settings → Usage → Layout** adds a Columns layout with one provider per
  column. Rows remains the default.

CodeQL steps use version `4.39.3`. Toolchain and platform requirements are
unchanged from 0.1.6: source builds require Xcode 26.6 or later, the app
supports macOS 13 or later, and the preview includes native Apple silicon and
Intel binaries.

The public preview tag is `v0.1.7-preview.1`. See the
[GitHub Release](https://github.com/bangwol/DockDeck/releases/tag/v0.1.7-preview.1)
for `DockDeck-0.1.7-macos-universal-unsigned.zip`, its checksum, and the changes
since the previous public preview. The app remains ad-hoc signed and unnotarized.

## 0.1.6 preview integration

This preview collects the fixes merged since `v0.1.5-preview.1`, including
[#47](https://github.com/bangwol/DockDeck/pull/47),
[#52](https://github.com/bangwol/DockDeck/pull/52), and
[#53](https://github.com/bangwol/DockDeck/pull/53).

- Quick Actions and Startup open in the requested Settings pane and remain
  selected when Settings reopens.
- GitHub Inbox counts failure, timeout, startup-failure, and action-required
  conclusions among the 100 most recent completed Actions runs within seven
  days. Conditional notification requests use the shared serialized broker.
  Actions errors remain visible while refreshed notifications are retained.
- Terminal output cannot read the Mac clipboard through OSC 52. Explicit paste
  and terminal copy remain supported.
- Weather preserves its forecast and in-flight request when only the refresh
  interval changes.
- Queued Claude Usage probes are cancelled before launch when monitoring stops,
  the system sleeps, Claude is disabled, or the watchdog expires. All-day
  Reminders use local calendar days, including daylight saving transitions.

SwiftTerm is updated to `1.99.2`. Source builds require Xcode 26.6 or later, or
matching Command Line Tools with Swift 6.3 or later. Tests, Swift CodeQL, and
preview packaging use Xcode 26.6. The app still supports macOS 13 or later and
includes native Apple silicon and Intel binaries.

The public preview tag is `v0.1.6-preview.1`. See the
[GitHub Release](https://github.com/bangwol/DockDeck/releases/tag/v0.1.6-preview.1)
for `DockDeck-0.1.6-macos-universal-unsigned.zip`, its checksum, and the changes
since the previous public preview. The app remains ad-hoc signed and unnotarized.

## 0.1.5 preview integration

The 0.1.5 preview collected the changes merged since `v0.1.4-preview.2`:
[#36](https://github.com/bangwol/DockDeck/pull/36),
[#41](https://github.com/bangwol/DockDeck/pull/41),
[#43](https://github.com/bangwol/DockDeck/pull/43), and
[#45](https://github.com/bangwol/DockDeck/pull/45).

- Background refresh and Dock tracking follow deck/detail visibility and pause
  while the display or login session is inactive. Schedule reads coalesce during
  bursts; stopped Music and Local Ports work is cancelled.
- Terminal sessions, usage probes, and other owned commands receive bounded
  cleanup during cancellation, replacement, and app shutdown, including their
  child process groups.
- Usage meters retain quota percentages when reset timestamps are invalid.
  Codex reconnects when its output closes early, and Claude probes clean up after
  successful reads, cancellation, and failed refreshes.
- Diagnostics copy supported, shorter CLI update commands, including
  `codex update` and `brew upgrade gh`, with package-manager fallbacks for other
  installations.
- SwiftTerm moves to the upstream `1.99.0` preview before 2.0. Terminal API and
  process-lifecycle integration are updated, alongside macOS 27 menu and
  Quick Actions icon compatibility fixes.

The 0.1.5 app targets macOS 13 or later and retains universal Apple silicon and
Intel binaries. Its source builds require Swift 6.2 or later (Xcode 26 or later).
Tests, Swift CodeQL, and preview packaging used Xcode 26.3. CodeQL steps used
version `4.38.3` and were grouped for Dependabot updates; artifact uploads used
`actions/upload-artifact` `7.0.2`.
Universal packaging checks each required architecture separately for compatibility
with Xcode 27's `lipo`.

The published package is `DockDeck-0.1.5-macos-universal-unsigned.zip` with a
matching `.sha256` file. It remains ad-hoc signed and unnotarized. The public tag
is [v0.1.5-preview.1](https://github.com/bangwol/DockDeck/releases/tag/v0.1.5-preview.1).

## 0.1.4 preview integration

This patch includes the 0.1.3 integration below and the subsequent controls,
settings, refresh scheduling, and window behavior improvements.

- Decks use the Dock's window level and hide during full-screen apps and
  presentations. Terminal sessions keep running; closing Settings cannot
  restore a terminal that has since been hidden.
- Module refresh deadlines survive activity and power changes. Elapsed-time
  calculations, in-flight probes, and replacement Focus Timer sessions are
  more reliable, with less redundant background work.
- Settings preserve the selected System Stats metric order and show CLI update
  guidance for the detected installation. Terminal controls, compact panels,
  themes, and accessibility are refined.
- SwiftTerm is updated to 1.19.0. Preview binaries retain native Apple silicon
  and Intel support, localized resources, and App Intents metadata.

The public preview tag is `v0.1.4-preview.2`. See the
[GitHub Release](https://github.com/bangwol/DockDeck/releases/tag/v0.1.4-preview.2)
for the app ZIP, checksum, and changes since the previous public preview.
The app remains ad-hoc signed and unnotarized.

## 0.1.3 integration

This patch combines the completed stability review and module/workflow updates.
Network is now part of [System Stats](modules/system-stats.md), with automatic
migration of existing decks and selectable GPU utilization. Existing modules
add detailed readings, hourly weather, container metrics, favorites, filters,
and clearer refresh/error states.

The release adds [Local Ports](modules/local-ports.md), saved deck profiles and
validated backups, explicit Quick Actions, three Custom Tiles, searchable
modules/settings, readable compact layouts, core Korean/English controls, and
[native Shortcuts actions](integrations/shortcuts.md). It also fixes packaged
resource lookup, input/output bounds, ambiguous profile names, and cancellation
and bounded app-exit cleanup of owned background commands.

[Launch at Login](getting-started.md#install-and-start-at-login) now uses the
native macOS registration and preserves the existing choice across updates.
The legacy LaunchAgent is backed up and removed after migration. New installs
leave login launch off; pending macOS approval remains visible to the user.

Apple silicon remains the primary target. The universal app retains native
Intel compatibility and includes localized resources and App Intents metadata.
Source installation rejects translated terminals to prevent an Intel-only
installation on Apple silicon. GPU readings remain driver-dependent.
Preview signing and notarization limitations below continue to apply; this
version integration does not itself create a tag or publish a GitHub Release.

## Version policy

DockDeck uses patch-only preview increments for now. Feature work and release
versioning are separate:

| Change | Version action |
| --- | --- |
| Documentation, tests, or internal refactoring only | No version change |
| Goal PR (features, fixes, UI, tests, and docs for one goal) | No version change; review and merge the accumulated goal together |
| Release integration PR | Increment the patch version exactly once (`0.1.0` → `0.1.1`) for all selected changes already on `main` |
| Another build of the same base version | Keep `VERSION`; increment only the preview sequence |

Use one branch and one PR per user-visible goal. Related features, module
updates, UI work, and fixes stay on that branch as separately tested local
commits. Do not create a branch or PR for every module or commit. Start a new
goal from synchronized `main`; use `<type>/<short-kebab-case-goal>` branches.
Split only for a requested or independently deliverable scope.

Before pushing, review the accumulated diff and prepare a single Conventional
Commit PR title and description covering the final goal and validation. Once a
push is authorized, push the tested commits together and update that same PR
for review fixes. Do not push after every local commit. Feature work reaches
`main` through the goal PR, preferably by squash merge.

When the selected work is ready to distribute, create a release integration
branch from the latest `main`; update `VERSION` and release-facing documentation
there, then run the release and package checks. This is one release checkpoint,
not a reason to split the goal into feature-by-feature PRs. Do not reserve
versions on unfinished feature branches.

Preview sequence numbers belong to Git tags, not `VERSION`. For example,
`VERSION` remains `0.1.1` for `v0.1.1-preview.1` and
`v0.1.1-preview.2`. Increment the preview number for another build of the same
base version. Do not move or reuse a published tag. Minor and major increments
remain reserved until this policy is explicitly revised.

Merging a PR does not automatically publish a binary. Create a preview tag only
when the accumulated `main` state is ready for a tested preview release.

`1.0.0` is reserved for a stable feature and settings contract plus a
Developer ID-signed, notarized distribution path.

## Architecture support

Apple silicon is the primary development and runtime validation target. Keep
native Intel compatibility in the universal preview: both DockDeck and its
bundled Claude bridge contain `arm64` and `x86_64` slices. The package check
rejects a missing slice. Source installation builds for the current Mac and
rejects a translated terminal to avoid installing an Intel-only app on Apple
silicon. Neither bundled executable needs Rosetta on Apple silicon.

Apple's [Rosetta transition notice](https://developer.apple.com/news/?id=w5ngl9k2)
states that macOS 27 is the last release with general Rosetta support and that
macOS 26.4 and later may warn when translated apps run. A universal binary runs
natively on either processor; carrying an Intel slice does not itself require
Rosetta. Forcing that slice to run on Apple silicon can trigger the warning.
Use the native app for normal installation and runtime checks.

Intel support currently shares the same implementation and needs no extra
dependencies. Retain it while the supported toolchain can build both slices;
reassess at a release checkpoint if that requires separate architecture-specific
maintenance. Intel cross-compilation is checked, but does not replace testing
on a physical Intel Mac. Hardware-dependent GPU readings remain optional on
both architectures. User-installed CLIs are separate integrations; choose their
native versions on Apple silicon.

## Preview artifacts

A tagged preview publishes:

- GitHub-generated source ZIP and TAR archives.
- `DockDeck-<version>-macos-universal-unsigned.zip`, containing an ad-hoc signed
  universal app for Apple silicon and Intel Macs.
- A matching `.sha256` checksum.
- GitHub build-provenance attestation for the app ZIP.

The app ZIP is not notarized. macOS may require **System Settings → Privacy &
Security → Open Anyway**, and an update may require Accessibility approval
again. Installing from source with `./scripts/install.sh` remains the preferred
preview path.

To use a downloaded preview, verify its checksum, quit DockDeck, extract the ZIP,
and replace `~/Applications/DockDeck.app` with the included app. Open it from
that location, then check Accessibility and **Settings → Startup**. Replacing
the app leaves existing preferences and saved deck profiles in place. Xcode
Command Line Tools are needed only when building from source.

A DMG is intentionally deferred. It would improve presentation but would not
remove Gatekeeper warnings from an ad-hoc signed app. Add DMG packaging only
after Developer ID signing and notarization are available.

The preview workflow builds and tests with read-only repository access. A
separate job attests the verified ZIP digest. On a preview tag, a fresh runner
checks the downloaded ZIP against that digest before publishing the release.
Manual branch runs retain the ZIP and checksum as workflow artifacts for 14 days.

## Publishing a preview

1. Confirm `main` is clean and synchronized with `origin/main`.
2. Confirm `VERSION` matches the base version in the planned tag.
3. Run the release test and package checks:

   ```bash
   ./scripts/swiftpm.sh test --build-system native -c release -Xswiftc -warnings-as-errors
   ./scripts/package.sh
   ```

4. Choose the next unused preview sequence, then create and push an annotated
   tag:

   ```bash
   version="$(tr -d '[:space:]' < VERSION)"
   preview=1
   tag="v${version}-preview.${preview}"
   git tag -a "$tag" -m "DockDeck ${version} Preview ${preview}"
   git push origin "$tag"
   ```

5. Wait for the Preview Release workflow. Confirm that the GitHub Release is
   marked as a prerelease and contains the ZIP and checksum.
6. Download the published assets and verify them:

   ```bash
   version="$(tr -d '[:space:]' < VERSION)"
   artifact="DockDeck-${version}-macos-universal-unsigned.zip"
   shasum -a 256 -c "${artifact}.sha256"
   gh attestation verify "$artifact" -R bangwol/DockDeck
   ```

If a published preview is defective, keep its tag immutable and publish the
fix with the next preview sequence or patch version.

## Future stable distribution

A stable public binary requires an Apple Developer Program membership,
`Developer ID Application` signing with hardened runtime and timestamping,
Apple notarization, ticket stapling, and Gatekeeper verification. Add that path
alongside the existing preview workflow rather than weakening preview labels or
publishing an unnotarized artifact as stable.

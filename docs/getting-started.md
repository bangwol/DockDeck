# Getting started

DockDeck is a technical preview for macOS 13 or later. Build from source below,
or use the [downloaded preview](releases.md#preview-artifacts). A Developer
ID-signed and notarized stable binary is not available yet.

## Requirements

| Requirement | Used for |
| --- | --- |
| Xcode 26.6 or later, or matching Command Line Tools with Swift 6.3 or later | Building DockDeck and SwiftTerm |
| Accessibility permission | Precise Dock geometry and display tracking |
| [Codex CLI](https://github.com/openai/codex), signed in | Codex Usage values |
| [Claude Code](https://code.claude.com/docs/en/installation), signed in | Claude Usage values |
| [Antigravity CLI](https://antigravity.google/docs/install) (`agy` 1.5.22 or later), signed in | Antigravity Usage values (off until enabled) |
| [GitHub CLI](https://cli.github.com/), signed in | Project Pulse and GitHub Inbox |
| Docker CLI and a running local engine | Docker module |
| Built-in macOS Music app | Music module |

The build tools are required only for source installation. Each optional
integration can remain disabled until its dependency is ready.

## Install and start at login

```bash
git clone https://github.com/bangwol/DockDeck.git
cd DockDeck
./scripts/install.sh
```

The installer builds and signs `~/Applications/DockDeck.app` and starts DockDeck
immediately. It builds for the current Mac's native architecture and rejects a
terminal running through Rosetta; on Apple silicon, turn off **Open using
Rosetta** for that terminal and restart it before installing. See the
[architecture policy](releases.md#architecture-support) for Intel compatibility.

Fresh installs leave **Launch at Login** off. Change it in
**Settings → Startup** or the app menu; macOS may require approval in
**System Settings → General → Login Items**. Turning it off keeps the current
app running and removes the next-login registration. Reinstalling preserves
the choice, including a pending approval. Resetting DockDeck preferences does
not change this macOS setting.

An existing loaded DockDeck LaunchAgent is migrated to `SMAppService.mainApp`;
an unloaded legacy agent stays off. The old plist is backed up under
`~/Library/Application Support/DockDeck/legacy-login.*` and removed from
LaunchAgents after successful migration, preventing duplicate launches.
If registration fails, the installer retains the legacy configuration.

The installer prefers the sole Apple
Development identity in the login Keychain. A stable app path and signing
identity help macOS retain Accessibility approval across rebuilds.

If there is no single Apple Development identity, the installer creates a
self-signed local fallback. macOS can request Accessibility approval again after
a fallback-signed rebuild. To choose another installed identity:

```bash
DOCKDECK_SIGNING_IDENTITY="certificate name or SHA-1 hash" ./scripts/install.sh
```

Review the installer before running it. No certificate name or account data is
written to the repository.

## Permissions

Grant DockDeck access under **System Settings → Privacy & Security →
Accessibility**. Without it, DockDeck remains usable in fixed fallback
positions. A bottom-aligned Dock is tracked precisely; side-aligned Docks use
the fallback layout.

Schedule requests Calendar and Reminders separately and only when their buttons
are pressed. Service Monitor can prompt for Local Network access when checking a
private or local address. Music requests Automation access only after you enable
the module and press **Connect**. DockDeck does not require Full Disk Access,
Screen Recording, or Location access.

## Deck basics

Settings are divided into **General**, **Modules**, and **Interface**. Active
cards appear in the Left and Right Decks in cycle order; hidden cards stay in
the two-column **Inactive Modules** tray.

- Click a module name to open its settings, even when the module is inactive.
- Drag a card by its `≡` handle to reorder it, move it to the other Deck, or hide
  it in the tray. The layout changes when you drop the card.
- Drag an inactive card into a Deck to enable it there.
- Checking **Show** places a module in the Deck with fewer active cards, with a
  left-side tie break.
- Either Deck may be empty and therefore hidden. At least one module remains
  enabled so Settings stays reachable.
- DockDeck remembers the selected module in each Deck and the last Settings page.

## Manual and automatic navigation

Scroll over a compact Deck to cycle through every enabled module. Terminal uses
the wheel for module navigation while compact and for terminal scrollback while
focused or expanded.

Automatic Slide is off by default. Under **Settings → Decks**, mark at least two
modules in a Deck as **Auto** and choose a 5–300 second interval. The Deck header
shows when you need one more selection. Participating
Decks advance together on one shared timer. Selecting an unchecked module pauses
that Deck while the other can continue.

Auto Slide waits while a participating panel is hovered, a menu or detail view
is open, Settings is open, the display is off, or the Mac is locked. Terminal
participates only while compact, idle, and unfocused. Returning from interaction
starts a complete interval before the next transition. Reduce Motion is
respected.

## Panel controls

Decks use the Dock's window level so normal app windows and their shadows do not
cover the modules. When macOS reports full-screen or presentation mode (the Dock
is disabled, or both the Dock and menu bar are automatically hidden), decks and
their permission hint hide until that mode ends. Terminal sessions keep running.
Ordinary Dock auto-hide still follows the Dock. Settings uses a normal window
level and stays in its own desktop Space. The theme picker opens above the deck
and closes when full-screen or presentation mode starts.

Full-size docked panels have a 15 pt corner radius by default. Docked panels
use a light theme tint over the macOS material. Adjust both under
**Settings → Appearance → Panel Surface**.

As Dock magnification leaves less room, each side independently folds from a full
panel (at least 160 pt) to an 84 pt status capsule, then a 28 pt edge tab. If a tab
cannot fit beside the Dock, it moves just above the Dock at the screen edge.
Panels expand automatically when enough space returns, with 12 pt of extra room
to avoid flickering at a boundary. Click a capsule or tab to open the module's
detail window, or to focus Terminal. A folded terminal keeps its session and
normal terminal dimensions. Hover a capsule to identify its displayed metric;
Usage shows the first enabled provider's first limit and the configured
used/remaining display mode. Unavailable usage data is shown as `--`.

With magnification enabled, DockDeck follows geometry every 0.1 seconds while
the pointer is near the bottom edge, and briefly after it leaves. Away from the
Dock, geometry reads retain the ordinary 3-second cadence.

| Action | Result |
| --- | --- |
| Scroll over a compact Deck | Select the previous or next enabled module |
| Click Terminal | Focus and expand the terminal |
| Click outside focused Terminal | Return it to the Dock |
| Drag an expanded Terminal edge | Resize it; DockDeck remembers the result |
| Double-click a read-only module | Open a resizable detail view |
| Click Music transport buttons | Previous, play or pause, and next track |
| Right-click a Deck | Navigate, refresh, or open Settings |
| `⌘,` | Open Settings |
| `⌘F` in Settings | Focus the settings search field |
| `⇧⌘F` in DockDeck | [Find an enabled module](modules/catalog.md#finding-modules-and-settings) |
| `⌘Return` in Find Module | Open the selected read-only module's detail window |
| `⌘R` | Refresh eligible visible data |
| `⌘T` | Open the terminal theme picker |
| `⌘E` | Toggle large-terminal mode |
| `⌘W` | Close the active DockDeck utility window |

Terminal-specific behavior is documented in the [Terminal guide](modules/terminal.md).

## Run without installing

```bash
./scripts/swiftpm.sh test --build-system native
./scripts/swiftpm.sh run --build-system native DockDeck
```

Enable Dock geometry diagnostics when investigating placement:

```bash
DOCKDECK_DEBUG=1 ./scripts/swiftpm.sh run --build-system native DockDeck
```

Music Automation requires the packaged usage description and entitlement, so
test that module with `./scripts/install.sh`, not `./scripts/swiftpm.sh run DockDeck`.

## Development verification

Regular CI and preview packaging use macOS 26 with Xcode 26.6.
The built app runs on macOS 13 or later.
Scheduled and manual CI runs also check Xcode 27.2 on the `xcode-27` runner.
Runner images change over time; consult each run's OS and Xcode versions
and also verify the installed app's interactions on macOS 27.

Use the native SwiftPM build system consistently for builds, tests, and packaging.
The native build system retains the build behavior and bundle layout expected
by the installation and packaging scripts.
If SDK 27 reports a missing `SwiftUIMacros` plugin with Command Line Tools,
select a matching full Xcode installation; its SwiftUI compiler plugins are
needed by the new `@State` implementation.

```bash
./scripts/swiftpm.sh test --build-system native -c release -Xswiftc -warnings-as-errors
```

## Update or uninstall

Pull the desired source revision and run `./scripts/install.sh` again to rebuild
and restart the installed app.

```bash
./scripts/uninstall.sh
```

The uninstall script stops DockDeck and removes its login registration. It leaves the installed app, local
signing certificate, preferences, and build output in place. Remove those
separately only when you intend to discard them.

For local distributable bundles, checksums, preview tags, and notarization
requirements, see [Releases and versioning](releases.md).

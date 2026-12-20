# Usage

The Usage module shows supported Codex, Claude, and Antigravity quota windows.
Each provider can be enabled independently under **Settings → Usage**.
Antigravity stays off until you enable it.

## Values and layout

Percentages and bars show **remaining** capacity by default. Select **Used**
under **Settings → Usage → Values** to invert both the number and filled bar.
For example, the same quota appears as either 22% remaining or 78% used.

Each meter shows the provider-supplied reset time in the Mac's local time zone.
A provider with one returned window uses a two-column header: usage is centered
in the first column and its reset time in the second. Providers with two or
three windows place each reset below its matching bar.

Three providers at the default Dock height leave rows too short for a separate
reset line. A row with one or two windows then shows each reset beside its label
when it fits, shortened to `HH:mm` today or `M/D` on another day. A row with
three windows shows labels and bars only. Hover a meter or open the detail
window for the full reset time. A taller Dock restores the stacked layout.

Select **Columns** under **Settings → Usage → Layout** to give each provider a
column instead of a row. Provider marks line up along the top, and every bar has
the same length, so providers compare at a glance. Columns show labels, bars,
and percentages; reset times stay in the hover text and the detail window.
Provider names appear when every column has room for them, and a panel too
narrow for bars shows the percentages alone. To keep the bars long, two-part
labels close up (`3P 5h` reads `3P5h`) and a full meter reads `100` without the
percent sign. **Rows** is the default.

Resets later today use `HH:mm`; a different day uses `M/D HH:mm`. `--` means
that the provider did not supply a timestamp or supplied one outside the supported
calendar range. Invalid reset times do not affect the quota percentage. Hover a
meter for its full localized reset date and time.

### Even-use pace marker

Enable **Even-use pace** under **Settings → Usage** to place a thin marker on
each bar. The marker shows how much of that window would be used (or remain) if
capacity were consumed evenly from the inferred window start to its supplied
reset time. Hover the bar to compare the current value with that pace.

The marker is a planning reference, not a forecast or plan recommendation. It
appears only for a live window with both a known duration and a future reset
time. DockDeck hides it for stale data, expired windows, missing reset times,
and Fable values whose duration is not supplied.

## Codex

Codex supplies `resetsAt` through its
[app-server rate-limit response](https://learn.chatgpt.com/docs/app-server#6-rate-limits-chatgpt).
DockDeck displays whichever 5-hour and weekly windows the signed-in account
returns and uses their returned durations instead of guessing the account plan.
OpenAI documents a shared 5-hour window for local and cloud tasks and notes that
weekly limits may also apply in the
[Codex pricing guide](https://learn.chatgpt.com/docs/pricing).

DockDeck runs the locally installed official Codex CLI as a long-lived app-server
subprocess. Rate-limit notifications update the displayed values even when no
refresh request is pending. Unrelated notifications are ignored. It does not
read browser cookies or browser credential stores.

Transport input is consumed in bounded chunks on a serial queue, with a 1 MiB
message limit; a fast writer cannot accumulate an unbounded queue of output.
Stopping the provider cleans up its process group before launching a replacement.
Cleanup runs off the main thread and participates in the app's bounded shutdown.
If the app-server closes its output while still running, DockDeck stops it and
retries with the existing restart backoff instead of repeatedly timing out.

## Claude

Choose a source under **Settings → Usage → Claude Refresh**:

| Mode | Behavior |
| --- | --- |
| **Automatic `/usage`** (default) | Runs the installed official Claude Code CLI briefly at launch, after a manual refresh, when a Deck menu opens, after the display or login session wakes, and at a randomized 10–20 minute interval. |
| **Status line only** | Never starts Claude in the background. It reads only the optional bridge cache produced after normal responses in a local Claude Code session. |

Automatic mode asks Claude Code's built-in
[`/usage` command](https://code.claude.com/docs/en/commands) for the account
windows. It first uses a bounded direct invocation and falls back to an
off-screen pseudo-terminal when the installed version requires interactive
rendering. No Terminal window appears, no Claude process is kept alive, and
tools are disabled for the probe. The process exits after capture.

Automatic probes stop while the display sleeps or the macOS login session is
locked. Running and queued probes are cancelled, and one fresh probe normally
runs after the system becomes active. Disabling Claude or Usage, switching to
**Status line only**, or reaching the watchdog timeout also cancels queued probes
before they can launch the CLI. If a returned 5-hour or weekly limit is exhausted,
background probes instead wait until the latest blocking reset plus a short
grace period. A missing reset time backs off to one probe per hour. An exhausted
Fable allowance does not pause checks for the other models.

Click the compact Usage panel or press `⌘R` to request a manual refresh. Codex
and the optional status-line cache are checked immediately. A Claude `/usage`
probe starts only when another probe is not running and the previous one began
at least 60 seconds ago. A running probe absorbs further requests; after it
finishes, requests inside the remaining cooldown share one probe scheduled for
the boundary. Rapid panel clicks within 0.75 seconds are ignored, so they cannot
fan out provider work. The manual request overrides the exhausted-limit delay
after the cooldown. DockDeck does not install a global keyboard or pointer idle
monitor.

Each command path has a fixed runtime limit, and the Usage store adds a 40-second
watchdog. Pipe capture is closed explicitly after the Claude process exits, so a
descendant process cannot leave refresh permanently waiting for end-of-file. If
a transient probe fails, the last valid values remain visible as stale data and
the hover detail reports the latest refresh error.
Completed, cancelled, and timed-out probes clean up their owned process group or
terminal session, with a bounded force-termination fallback for unresponsive children.
App shutdown includes in-flight probes in its existing two-second cleanup wait
and rejects new probes once shutdown begins.

The command can return 5-hour, weekly, and plan-specific Fable windows. DockDeck
shows `FBL` only when Claude returns that value and never estimates it.
[Fable availability is plan-specific](https://support.claude.com/en/articles/15424964-claude-fable-models-on-your-plan).

The optional bridge receives the documented 5-hour and 7-day
[`rate_limits` fields](https://code.claude.com/docs/en/statusline#available-data)
after a normal Claude assistant response. A cache older than ten minutes is
stale. When both sources are present, the newer source wins matching windows;
an `/usage`-only Fable window is retained.

See [Configure Claude Code monitoring](../integrations/claude-code.md) for mode
selection, optional bridge setup, privacy details, and troubleshooting.

The detail window uses the same remaining-capacity warning colors as the compact
panel in both Remaining and Used modes. It also shows the last successful
observation, refresh errors alongside cached values, the approximate next check,
and a manual refresh button. Manual refresh retains the existing probe cooldown.

## Antigravity

Enable **Antigravity** under **Settings → Usage → Providers** to show Google
Antigravity plan limits. DockDeck checks `agy --version` and uses the
[standalone quota command](https://antigravity.google/docs/cli/commands/usage/)
in the official Antigravity CLI 1.5.22 or later.

```text
agy usage --json
```

The CLI fetches quota data without starting a model turn or saving a
conversation. DockDeck does not read Antigravity tokens or the macOS Keychain
item, and it does not call Google endpoints itself. As of 2026-12-02, Google's
[Antigravity FAQ](https://antigravity.google/docs/faq) and
[Additional Terms](https://antigravity.google/terms) allow other tools to run
the unmodified CLI through supported interfaces such as
[headless mode](https://antigravity.google/docs/cli/headless), and still
prohibit using Antigravity credentials directly in third-party software. Review
the current terms before enabling the provider.

DockDeck looks for `agy` in `/opt/homebrew/bin`, `/usr/local/bin`,
`~/.local/bin`, and then `PATH`. Set `DOCKDECK_ANTIGRAVITY_PATH` to use another
location. The provider shows `SET UP` if the CLI is missing, too old, or has
an unrecognized version. DockDeck never falls back to print mode, which can
open a browser when silent authentication fails. The provider uses the
installed Antigravity app's icon, or a letter when the app is not installed.

The panel shows the Gemini 5-hour and weekly limits. Limits for third-party
models appear as `3P 5h` and `3P 7d` only after they have been used. The compact
panel shows up to three meters, the tightest third-party limit first, and the
detail window lists all of them. The CLI reports only a rolling placeholder
reset for an unused limit, so DockDeck shows 100% without a reset time.

A probe runs when the provider is enabled, at launch, and then at a randomized
15–30 minute interval. On wake, DockDeck gives the network 10 seconds to
reconnect before running a due probe. A later scheduled check keeps its
original time. Click the compact panel, press `⌘R`, or use
the detail window's refresh button for a manual refresh. Probes stay at least
60 seconds apart. Opening a Deck menu does not start a probe.

When the CLI requests sign-in, the provider shows `SIGN IN` and pauses
background checks without opening a browser. The pause persists after
DockDeck restarts. Run `agy` in a terminal to sign in, then refresh manually or
turn the provider off and on. Other failures keep the last values as stale data
and retry on the normal schedule.

The version check is limited to 3 seconds and 4 KiB of output. The quota
command is limited to 30 seconds and 256 KiB of output. Sleep, lock,
disabling the provider, and app shutdown cancel a running probe and stop its
process group.

## Provider states and colors

Provider marks show data state without adding a detached status dot:

- Full-color mark: current data
- Muted mark: loading or cached data past its freshness window
- Muted mark with a diagonal slash: sign-in, setup, or connection required

Hover a provider mark for its exact status and source detail. VoiceOver labels
include the same status.

Capacity colors follow the remaining amount:

- More than 50% remaining: selected text color
- 20–50% remaining: orange
- Less than 20% remaining: red

## Local files and process boundaries

The optional Claude bridge stores only `rate_limits` and an observation
timestamp in:

```text
~/Library/Application Support/DockDeck/claude-rate-limits.json
```

The cache directory uses `0700` permissions and the file uses `0600`
permissions.

Automatic mode uses this private working directory:

```text
~/Library/Application Support/DockDeck/ClaudeProbe
```

The working directory uses `0700` permissions. DockDeck records each random
session ID in an empty local marker before launching the probe and removes that
exact transcript after the process exits. Before later runs, it retries cleanup
for recorded sessions older than one minute, up to 64 markers per pass. This
recovers interrupted probes without deleting unrecorded sessions; cleanup skips
symbolic-link project directories and transcripts. Markers contain no captured
output. Captured output is capped at 256 KiB and is not persisted or logged.
DockDeck removes
`ANTHROPIC_*` and `CLAUDE_CODE_OAUTH_TOKEN*` overrides from the child
environment. Authentication remains owned by the installed Claude Code CLI;
DockDeck does not read token files, browser sessions, or undocumented account
endpoints.

Antigravity probes run in this empty private working directory, so project
rules, hooks, and MCP servers are not loaded:

```text
~/Library/Application Support/DockDeck/AntigravityProbe
```

The directory uses `0700` permissions and the CLI writes nothing to it. DockDeck
sets `AGY_CLI_DISABLE_AUTO_UPDATE=true` for the child process so a background
probe does not start a CLI update. Captured output is not persisted or logged.
The sign-in pause is stored as a single flag in macOS preferences.

# Terminal

DockDeck embeds a persistent
[SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) login shell. It uses a
compact `% ` prompt without changing the user's normal shell startup files.

## Compact and focused modes

Click the compact terminal to focus and expand it. Click elsewhere to return it
to the Dock. Drag within 8 points of any expanded edge or corner to resize it;
DockDeck remembers those proportions for the next expansion.

While a Deck is compact, hover it and scroll up or down to cycle through its
enabled modules, including Terminal. Focused and large Terminal modes reserve
the wheel for normal terminal scrollback. Right-click a compact Deck to select a
module directly. Optional Automatic Slide can rotate checked modules, including
Terminal. Terminal rotates only while it is compact, visible,
unfocused, and not hovered. Clicking or enlarging it pauses automatic slides;
returning it to the Dock starts a complete interval before rotation resumes.
Automatic selection never takes keyboard focus.

`⌘E` selects Terminal and toggles a separate, fixed 75% large-terminal mode.
The menu action changes to **Return Terminal to Dock** while that mode is
active.

Running `exit` starts a fresh DockDeck login shell. Use `⌘Q` to quit the
application.

Disabling Terminal or quitting DockDeck stops the shell and jobs in its terminal
session, including background jobs in separate process groups. Save work before
closing the session. Cleanup allows one second for normal termination, then
force-stops remaining processes, with a two-second total limit. A closed terminal
connection alone is not treated as proof that its process exited. Independent
processes and daemons detached into another session are not stopped.

## Keyboard shortcuts

| Shortcut | Action |
| --- | --- |
| `⌘E` | Toggle the manual large terminal mode |
| `⌘T` | Open the theme picker |
| `⌘,` | Open the shared settings panel |
| `⇧⌘F` | Find an enabled module |
| `⌘R` | Refresh active module data and Dock layout |
| `⌘W` | Close the Settings window or theme picker |
| `⌘Q` | Quit DockDeck |

DockDeck reserves those Command-key shortcuts plus the standard `⌘C`, `⌘V`,
and `⌘A` editing shortcuts. `Ctrl` combinations, Option/Meta, Esc, Tab, arrow
keys, Home/End, Delete, and F1–F12 continue through SwiftTerm's normal input
handling. Option acts as Meta by default. Page Up and Page Down follow terminal
scrolling behavior unless the running application requests cursor-key handling.

Terminal output cannot read the Mac clipboard through OSC 52 queries. Use `⌘V`
to explicitly paste clipboard contents into the session. OSC 52 copy requests
and normal `⌘C`/`⌘V` behavior remain supported.

Command-click to open a link in the terminal. Detected relative paths use the
local working directory reported by the shell when available. Custom URL
schemes require confirmation.

## Settings and local files

Use **Settings → Terminal** to configure the focused size, font, and font size
(9–14 pt); tint and corner radius live under **Settings → Appearance**. The
theme picker provides 20 terminal themes.

DockDeck writes a small zsh startup hook to:

```text
~/Library/Caches/DockDeck/Shell/.zshenv
```

It preserves the user's normal zsh startup files and changes only the DockDeck
terminal prompt. The directory uses `0700` permissions and the hook uses `0600`
permissions.

**Open Project in Terminal.app…**, in the Terminal menu and settings, opens the
selected local Project Pulse folder using macOS's native application-opening
API. If no valid local folder is selected, a folder chooser appears. It sends
no shell text to the existing DockDeck session. The Terminal menu also shows
the last shell-start reason, including exit status and repeated rapid-exit
suppression. A failed shell still requires the existing click-to-retry action.

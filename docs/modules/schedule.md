# Schedule and Reminders

Schedule combines read-only macOS Calendar events with optional incomplete
Reminders. Enable the module under **Settings → Decks**, then configure each
source independently under **Settings → Schedule**.

## What the panel shows

The compact panel chooses one relevant item in this order:

1. A timed event happening now
2. The most recently overdue Reminder
3. An all-day event happening now
4. The next event or due Reminder, whichever comes first

Current events include an elapsed-time bar. Reminder rows show their due state,
date or time, and list name. DockDeck reads incomplete Reminders due within the
last seven days or next 48 hours; items without a due date are not shown. The
same 48-hour horizon applies to upcoming Calendar events.

All-day Reminders show Today, Tomorrow, Later, or Overdue using local calendar
days. A Reminder due today stays due today until the next day; it does not show
hours late just because midnight has passed.

Calendar events can show a compact video button. DockDeck selects only HTTPS
conference links from the event URL, location, or a bounded portion of its
notes. Supported hosts include Around, Amazon Chime, BlueJeans, FaceTime,
Google Meet, Jitsi Meet, Microsoft Teams, Webex, Whereby, and Zoom. URLs with
embedded credentials, plain HTTP, unrelated hosts, and lookalike domains are
ignored. Opening a link uses the user's default browser or native handler.

## Permissions

Calendar and Reminders have separate macOS permissions and separate **Request
Access** buttons. DockDeck does not trigger either prompt at launch, when the
module is enabled, or when **Include due reminders** is switched on. A prompt
appears only after its matching button is pressed.

Current macOS EventKit APIs require full access to fetch either data set even
for a read-only app. DockDeck never calls EventKit save, edit, completion, or
delete APIs. If access was denied, change it under **System Settings → Privacy &
Security → Calendars** or **Reminders**, then use **Check Again**.

When DockDeck detects that a source has lost read access, it clears that
source's cached items and calendar or list names immediately. It checks access
again before displaying results from a pending read. The other authorized
source remains available.

Google and other accounts appear only when they expose their Calendar or
Reminder data to macOS under **System Settings → Internet Accounts**. Signing
into a provider in Safari alone does not connect it to EventKit.

## Selection and privacy

Calendar and Reminder-list selectors are independent. DockDeck retains item
titles, times, all-day state, source names, and an accepted meeting URL only in
memory. Local preferences contain the selected source identifiers, the all-day
and Reminders switches, and refresh interval; event and Reminder contents are
never persisted, logged, or sent over the network.

Disabling Schedule stops its timer, removes its EventKit observer, releases the
event store, cancels an outstanding Reminder fetch, and clears both in-memory
item lists. At most one query is in flight; repeated refreshes are combined into
one follow-up using the latest source selection. Hidden Schedule panels keep
the selected polling interval so EventKit changes remain timely; macOS Low Power
Mode doubles that interval.

The detail agenda groups unfinished events and reminders into Happening now,
Overdue, Today, Tomorrow, and Later, using local calendar days across daylight
saving changes. All-day reminders become overdue on the following day.
**Open Calendar** and **Open Reminders** launch the original apps; they do not
modify an item or promise selection of a particular event. Meeting links remain
available beside events. Detail rows cover the fetched window (up to 100 events
and 100 reminders), rather than only the first six of each source.

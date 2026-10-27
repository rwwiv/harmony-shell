# Harmony launcher and qs-dmenu

Quickshell 0.3.1 picker and resident search launcher. Super+Space opens a compact
search bar; results appear after typing. The previous Walker binding remains commented out in Hyprland.
Other Walker/Elephant menus are unchanged.

Run these yourself: the menu takes keyboard focus until Enter or Escape.

```sh
printf '%s\n' '󰒙  Audioengine 2+' '󰋋  Headphones' '󰍬  Microphone' | qs-dmenu -p 'Audio…'
printf '%s\n' jpg png webp | qs-dmenu -p 'Format…' --width 295 --maxheight 300
qs-dmenu --inputonly -p 'Name…' --width 400
harmony-launcher
```

Type to filter, use Up/Down or Tab/Shift+Tab to move (wrapping), Enter to select,
Escape or a click outside to cancel, or click a row to select. Outside-click
dismissal uses Hyprland's focus-grab protocol. Actual pointer movement highlights the hovered
row; typing selects the first filter match, and navigation keys take priority
until the pointer moves again. List reflow and scrolling beneath a stationary
pointer do not change selection. Geometry changes reset the pointer baseline
to avoid treating a recentered window as mouse movement. Page Up/Page Down move by the visible row count,
clamping at either end. Unphased wheel notches move 84px over 220ms
with OutCubic easing, including events labelled as touchpad input by Wayland.
These local tokens live in `PickerStyle.qml`. Rapid notches accumulate their
distance; reversing starts from the current position without a jump. The captured
Wayland wheel signature also includes 15 pixels per 120 angle units despite its
TouchPad/Finger label; whole notches with that exact ratio use the same wheel path
and never launch release momentum. Other pixel or phased touchpad input cancels
wheel animation immediately. `mouseWheelStep: 0` in
`Picker.qml` restores native wheel distance and animation; phased mouse wheels
always use native ListView scrolling. Touchpad
pixels use `TouchpadScrollController.qml`, with release momentum adapted from
[DankListView](https://github.com/AvengeMedia/dank-qml-common/blob/660b04470bb7937b970c862024bcadd7000e6a89/DankCommon/Widgets/DankListView.qml)
(MIT notice in `LICENSE.dank-scroll`). Finger movement is immediate, without
upstream's extra in-gesture acceleration. Recent velocity drives frame-based
friction after release; platform-supplied momentum does not get a second tail.
Pausing before release clears stale velocity. Typing, keyboard navigation,
clicking a row, and reopening cancel motion.

`touchpadScrollScale: 3.5` in `Picker.qml` starts with DankListView's upstream
speed. It is local tuning, not runtime auto-detection of compositor scaling. Set
`touchpadMomentum: false` to restore fully native scrolling. Devices without
scroll phases release via WheelHandler's inactivity timeout. Matching is
case-insensitive, with contiguous matches ahead of fuzzy subsequence matches.
It is not intended to reproduce Walker's ranking exactly.

In stdin mode, only the original selected line is printed to stdout, preserving
icons, tabs, and spaces. Typed input is returned in input-only mode. Neither mode
executes input or interprets it as markup. Exit status is 0 for selection (including an empty string),
1 for cancellation/empty stdin, 2 for errors, and 130 for interruption.
Diagnostics go to stderr. Do not use this as a password prompt: input is visible.

Search keeps typing focus while navigation changes the selected result. Results
expose list-item roles, full visible names and metadata, selected state, and a
press action shared with pointer activation. Search's accessible description
includes the keyboard contract and current selection. Qt's polite accessibility
announcement reports selection changes without moving focus; unchanged selection
is not repeated when result counts change or delegates reflow. Input-only mode
describes accepting typed text instead of hidden results. No query or selection
text is added to logs.

Supported Walker-style flags: `--dmenu` (no-op), `-p`/`--prompt`, `--inputonly`,
`--width`, `--minheight`, and `--maxheight`. Heights apply to the results area;
the search box, padding, and footer are additional. Dimensions are logical pixels
and clamped to the screen. Selection input is limited to 10000 lines and 4 Mi
characters; NULs are rejected. Stdin is read to EOF before opening the menu.

## Applications

`harmony-launcher` uses Quickshell's `DesktopEntries.applications` catalogue,
which excludes Hidden/NoDisplay entries. It does not read stdin. Names and icons
are shown, with desktop IDs appended to duplicate names. Search covers names,
generic names, keywords, and desktop IDs, preferring name matches over metadata.

Hide individual apps with `~/.config/harmony/launcher-exclusions.txt` (under
`$XDG_CONFIG_HOME` when set). List one case-sensitive desktop filename per line,
for example `openchamber.desktop`; blank lines and lines beginning with `#` are
ignored. The `.desktop` suffix is optional. Changes reload automatically without
editing app-managed desktop entries. A missing file means no exclusions; other
read failures log a warning and retain the previous list.

Super+Space (or a second `harmony-launcher`) hides an open launcher. Escape, click-out, and
selection also hide it; its process and app catalogue remain resident. Opening
again clears the query and selection and restores keyboard focus to search.
Only the first invocation initializes Qt and scans standalone icons. The warm
path is one IPC call, with no palette reads or icon scans. No-argument invocation
uses a small shell client instead of starting Python. Explicit arguments and
cold-start recovery use the full Python CLI. Set `QS_LAUNCHER_FAST_PATH=0` to
bypass the shell optimization. Both paths validate acknowledgements and do not
replay timed-out or ambiguously successful toggles. The shell path requires
coreutils `timeout` and bounds IPC to two seconds. Empty Auto queries
skip result matching and create no result delegates; icons load asynchronously.
Set `searchFirst: false` in `Launcher.qml` to restore the empty-query app list.

### Wheel diagnostics

`QS_SCROLL_TRACE=1` enables warning-level `harmony-scroll` records at the host,
picker, and list boundaries. Records contain wheel deltas, device type, phase,
pointer coordinates, and viewport state before delivery and 120ms after the last
event. They omit query text, keyboard input, and result identities. Tracing is
off by default. `blocking: false` leaves native delivery intact; headless tests
compare the same wheel sequences with tracing on and off.

Run these yourself: stopping closes the launcher, and toggling opens it with
keyboard focus. Environment changes require a new resident process; exporting
variables on a warm `harmony-launcher` invocation only changes the IPC client's
environment.

```sh
harmony-launcher stop
QS_SCROLL_TRACE=1 QT_LOGGING_RULES='qt.quick.flickable.wheel.debug=true' harmony-launcher start
quickshell log --path ~/.config/quickshell/dmenu/Launcher.qml --rules 'qt.quick.flickable.wheel.debug=true'
harmony-launcher
```

Confirm `harmony-scroll enabled`, enter a query with overflowing results, wait
for results to settle, then scroll over the list. Close with Escape and read:

```sh
quickshell log --path ~/.config/quickshell/dmenu/Launcher.qml --rules 'qt.quick.flickable.wheel.debug=true'
```

Qt 6.11.2's `qquickflickable.cpp` defines that exact category and logs the native
event source in `wheelEvent`. QML's WheelEvent does not expose that source; the
warning trace reports device type instead. Inactive WheelHandlers skip an initial
zero-delta begin, so absence of that one phase is expected. No host records with
tracing confirmed points upstream of these QML observers, including the native
input mask; host records without list records narrow it to item delivery. List
records expose bounds, interactivity, and viewport movement. Missing debug logs
alone do not prove missing wheel events.

Disable tracing by restarting without either variable:

```sh
harmony-launcher stop
env -u QS_SCROLL_TRACE -u QT_LOGGING_RULES harmony-launcher start
```

One-shot stdin pickers also accept `QS_SCROLL_TRACE=1`; they report picker/list
boundaries to stderr and their own Quickshell log.

```sh
harmony-launcher start  # start hidden, without taking keyboard focus
harmony-launcher stop   # hide and stop; active launch handoff finishes first
quickshell log --path ~/.config/quickshell/dmenu/Launcher.qml
```

Hyprland's `hyprland.start` hook in `~/.config/hypr/lua/autostart.lua` runs
`harmony-launcher start` to preload at login. `start` is idempotent and does not
open or close an already-running launcher. Cold startup uses a kernel lock plus Quickshell's
duplicate-instance guard. The empty lock file in `$XDG_RUNTIME_DIR` deliberately
(`harmony-launcher.lock`) remains until logout; closing its descriptor releases the lock, so no stale PID
file can block startup. Do not delete a lock file while another invocation runs.

Enter or a click hides the picker and launches the selected desktop ID through
`uwsm-app -t scope -- systemd-cat --identifier=harmony-launcher -- gtk-launch -- ID`,
in a new process session. GTK/GIO handles
desktop-file execution rather than interpreting `Exec` ourselves. Quickshell's
own `execute()` is not used because version 0.3.1 ignores terminal requirements
and field codes. Explicit scope mode keeps handoff errors observable even when
`UWSM_APP_UNIT_TYPE` defaults to service mode. `systemd-cat` connects application
output directly to the journal: applications outlive the helper, and inheriting
its QProcess pipes would kill writers with SIGPIPE after the helper exits.
GTK/GIO diagnostics and later application output are available with
`journalctl --user -t harmony-launcher`. Nonzero handoff status still reaches
the resident launcher's error log, with that journal lookup.

Apps mode emits nothing on stdout. Exit 0 acknowledges the toggle/warmup/stop
request, not an eventual application launch. IPC/startup errors go to stderr
with exit 2; ambiguous/time-out toggles are not replayed.

The resident process defers quitting until stop-request cleanup has returned,
including nested stop requests, so cancellation cannot quit during its IPC
acknowledgement. The queued quit callback rechecks active workers before exiting;
no fixed delay is added.
It logs asynchronous launch errors and sends the same desktop feedback used for file
opens. Helper-start errors are explicit; unsuccessful handoffs say the launch is
not confirmed, since the application may already have started. Feedback neither
reopens the launcher nor retries the launch. Its Python helper bounds handoff to 15 seconds
and warns that an app might already have started if it times out. Stop cancels
queued selections with a log and lets the active handoff finish before exiting.
`uwsm-app`, `systemd-cat`, and `gtk-launch` must be installed. `harmony-launcher` supports
default/explicit `toggle`, `start`, and `stop`, plus the display options.
`qs-dmenu` retains stdin selection and `--inputonly`; it no longer accepts
`--apps`, `--warmup`, or `--stop`.

Verify a normal GUI app, a Terminal=true entry, and a D-Bus-activated app from
your desktop. Terminal selection is delegated to GTK/GIO and should be checked
against your preferred terminal.

## Modes and calculator

Mode routing is separate from providers and presentation. `SearchMode.js`
resolves a query for Auto, Apps, Files, or Calculator; `Launcher.qml` currently
selects Auto through its `searchMode` property. A future dropdown can select a
mode, or a prefix parser can select the mode and strip the prefix before provider
dispatch. Neither UI has been committed to or added yet.

In Auto, math-like input replaces app/file results with a Numbat calculation.
Detection requires a numeric/known-math operand plus an operator or conversion
marker (`->`, `→`, or ` to `), or a recognized math function. Examples:

```text
12 * 1.2
200 * 15%
10 km to mi
25 celsius -> fahrenheit
sqrt(2)
sin(30°)
```

Ordinary names such as `foo-bar`, `src/file`, `C++`, `1password-cli`, and ISO dates
stay in search. Incomplete input like `1 +` stays in calculator mode without an
actionable result. Removing the math pattern returns to normal search. Detection
is intentionally conservative; explicit Apps/Files modes bypass it entirely.

Enter copies a valid result to the clipboard and hides the launcher. It does not
paste or execute the result. Use `to` or `->` for conversion: Numbat's `in` means
inches, not the English conversion word.

Calculations use a 60ms debounce, a fresh subprocess, and a 750ms deadline. User
init files are disabled; the launcher-owned profile in
`calculator/numbat/config.toml` disables currency fetching and sets 12 significant
digits without digit separators. Your personal Numbat config is untouched.
Only expression syntax/basic math calls are accepted, not imports, declarations,
or scripts. Invalid input and non-finite results such as NaN are not copyable.
Query text is passed over stdin and omitted from logs. Currency conversions and
custom init-defined functions/units are not part of this initial integration.

File and calculator providers share the cancellation/stale-response lifecycle
in `QueryProvider.qml`; mode selection activates only the needed provider.

## Indexed file search

Typing at least two characters searches indexed filenames after a **75ms**
debounce. App results remain immediate and always precede file results. File rows
show a filename and path; Enter opens the selected path with its desktop handler.
Filename search uses literal, case-insensitive substrings. Exact/prefix filename
matches sort ahead of other substring matches, with at most 20 filename results.

After **600ms** without typing, Auto/Files modes also search indexed document
contents. Up to 20 content matches follow filename results, labelled **File
contents**, with duplicate file URIs removed. Apps remain first, and late results
preserve the selected app or file and the scrolled viewport. Content responses arriving before filename
search finishes wait for it to settle. No prefix is needed. Apps-only and
Calculator modes do not run content search. Set `contentSearchEnabled: false` in
`Launcher.qml` to restore filename-only behavior.

Content matching uses LocalSearch FTS restricted to `nie:plainTextContent` in
`tracker:Documents`, joined to file metadata in `tracker:FileSystem`. Unicode
letters/numbers form literal tokens; punctuation, quotes, and underscores are
separators. All tokens must match, in any order. `OR`, `NOT`, and other operators
are searched as words, never executed as query syntax. The installed engine
applies prefix matching to the final token, along with its own case folding,
stemming and stop-word behavior. Filename/path display is plain text; extracted
text and snippets are not returned to the UI.

File results are restricted to `~/Documents`, `~/Downloads`, `~/Desktop`,
`~/Pictures`, and `~/Developer/memory`. Edit `SEARCH_ROOTS` in `file_search.py`
to change these literal home locations (XDG directory overrides are not used).
The query filters directory URI prefixes before ranking and limiting results,
so indexed repositories and build output outside these roots cannot crowd out
matches. Missing directories are harmless and are not created. This is a
launcher-only filter: LocalSearch indexing settings stay unchanged, and no
index rebuild is needed.

The search helper uses LocalSearch's existing graphs. It
does not walk home or activate the indexer. A non-activating D-Bus owner lookup
pins the existing service before querying. Unavailable service, timeout, and
errors appear in the footer while app results remain usable.

Each provider runs at most one query at a time; filename and content helpers can
overlap. New input cancels both predecessors and pending debounce timers; generation
checks discard late results. Arriving files do not reset a manually selected app.
Closing the launcher cancels search, and stopping waits for that cleanup. Query
text goes over stdin, not command arguments, and is not included in diagnostics.
The private query worker has a two-second deadline and prepared SPARQL bindings.

File opening uses a separate bounded GIO handoff, which resolves stale/missing
files at activation time. Failed opens are logged and produce a desktop
notification. File-handler output uses the same independent journal streams as
application launches. Timed-out opens are not retried automatically.

LocalSearch must be enabled separately; see `~/.config/tracker/README.md`.
Its settings now include the explicitly approved `tracker` and `numbat` config
directories. Existing index coverage/freshness controls what can be found.
Content search only finds text that LocalSearch has extracted. Metadata-only
files, unindexed directories, unsupported document formats, and image-only PDFs
are not guaranteed searchable. No OCR, filesystem scanning, reindexing, or
automatic service activation is performed. The directory allowlist does not
cause directories to be indexed.

## Appearance

- 644px default width. Empty Auto search shows only the search field and padding,
  with no results or footer. Typing reveals a fixed 350px results area, including for zero matches.
  `--maxheight` changes that fixed height; explicit `--minheight 0` opts back
  into shrinking to fit. Input-only mode still omits the results area.
- Integrated 56px search row with persistent magnifier and `Search…` placeholder.
  One quiet outer edge replaces the nested input border.
- Hack Nerd Font Mono typography: 20px bold query, 18px bold results, 12px regular
  metadata, and 11px regular hints. Placeholder/search icon remain at 50% opacity;
   footer stays at 25% while idle, searching/calculating, and settled; errors use 50%
   with Harmony's muted red (`#de6e7c`) for the status text.
- The panel uses the unlightened theme base (default `#1c1917`)
  at 75% opacity and the original muted text palette.
- Faint ambient shadow on every edge: 24px blur, zero offset, 10% opacity. The
  transparent 24px margin is excluded from mouse input; `--width` still sets
  the visible panel width. Set `shadowEnabled: false` in `PickerSurface.qml`
  to disable it.
- The launcher-specific Hyprland `ignore_alpha = 0.5` blurs the 75%-opaque
  panel but excludes the shadow, preventing a blurred halo. Global dimming
  and other layer rules are unchanged. Reload Hyprland after changing this rule.
- Query and app labels share a 56px left edge; icons sit at 20px. Result rows
  have a 48px minimum height and an 8px viewport inset.
- Original 7%-opacity selected-row tint is the default. Optional inversion is
  controlled by `invertSelection` in `PickerStyle.qml`; leave it `false` for
  the muted appearance. See [the design guide](../DESIGN.md).
- Launcher and stdin/input-only pickers always use 8px frame and 4px selection
  corners, intentionally ignoring the panel's `appearance.roundedCorners` setting.
  Each process root fixes its engine-local `PopupStyle.roundedCorners` to `true`
  for shared controls; `PickerStyle.cornerScale` is independently fixed at 1.
  These roots own no panel settings watcher and do not write settings.
  Shadows follow the same frame radius. The 1px outer edge uses theme border RGB
  at 10% opacity, shared with the OSD's edge treatment.
  Names and optional metadata form a centered block with a 4px gap and at least
  6px vertical padding. Single-line labels stay centered in the same row height.
- Overflowing list edges fade over 20px through an alpha mask, leaving the
  translucent surface unchanged. At the start/end, the corresponding edge stays
  unfaded. Set `listEdgeFade: false` in `Picker.qml` to disable it; software-only
  rendering falls back to clipping. Fade size lives in `PickerStyle.qml`.
  The mask lives in `components/ListEdgeFade.qml`; the launcher's file is a compatibility wrapper.
- Palette read on resident startup (or each stdin picker invocation) from `~/.config/harmony/current/theme/walker.css`.
  If unavailable or unsupported, defaults are used with a stderr warning.
- Application icon theme comes from Harmony's `icons.theme`, passed only to
  the picker process via `QS_ICON_THEME`. An explicitly set `QS_ICON_THEME`
  overrides that choice. Missing theme configuration warns and uses `hicolor`.
- Icons resolve through Qt's selected theme first, then standalone SVG/PNG/XPM
  files directly in XDG icon/pixmap roots, then the generic application icon.
  This covers unthemed files such as `/usr/share/icons/xpra.png` without scanning
  entire theme trees. Absolute icon paths are supported and URL-encoded.

The `qs-dmenu` Hyprland layer rule mirrors Walker's blur/dimming settings but
uses a simple compositor fade with the existing layer fade timings. There is no
QML opening/closing opacity or slide animation. The resident launcher retains
180ms InOutCubic result expansion. Its window
reserves the expanded height so the search field stays in place while results
grow downward, without compositor resize round trips. Input focus and the input
mask are released immediately on close; Hyprland handles the visual fade. Stdin
pickers use the same compositor fade but still size their windows to their content.
Pointer-selected row fills use the shared 80ms hover/release and 40ms press
feedback. Selection targets, text, keyboard feedback, and activation stay
immediate. Inverse selection switches colors immediately to preserve contrast.
Set `animationsEnabled: false` in `Launcher.qml` or `shell.qml` to disable QML
decorative motion, including result expansion, and settle active transitions.
This local setting does not control Hyprland's compositor fade or functional
wheel/touchpad scrolling; it is not an automatic system reduced-motion setting.
Reload Hyprland from your desktop terminal after installing it:

```sh
hyprctl reload && hyprctl configerrors
```

Qt and GTK font metrics/shading can differ; exact visual parity needs a desktop
comparison. This does not implement Walker providers, previews, actions, or
live theme updates. Restart with `harmony-launcher stop` and then `harmony-launcher` after
changing the palette/icon theme or installing standalone icons. QML source
watching stays enabled in resident mode during styling work.

Stdin/input-only invocations remain independent one-shot Quickshell processes,
with private temporary request/response files removed when they exit. SIGINT,
SIGTERM, and SIGHUP interrupt and reap their child; SIGKILL cannot be cleaned up
by any process. Quickshell itself may retain its normal runtime logs.

`qs-dmenu` and the launcher's full Python entry point (`launcher_entry.py`)
import `launcher_cli.py` for shared theme, process, and IPC helpers. The default
resident shortcut bypasses that module through the shell fast path.

## Checks

Focused presentation/motion checks (inert picker fixtures):

```sh
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software /usr/lib/qt6/bin/qmltestrunner -input tests/tst_style.qml
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software /usr/lib/qt6/bin/qmltestrunner -input tests/tst_picker.qml
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software /usr/lib/qt6/bin/qmltestrunner -input tests/tst_launchersurface.qml
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software /usr/lib/qt6/bin/qmltestrunner -input tests/tst_corners.qml
python3 -B -m unittest discover -s tests -p test_corner_settings.py -v
```

These include intermediate rendered pointer fills, immediate activation during
motion, inverse-selection contrast, interruption/opt-out, and stable host/search
geometry. Full checks and synthetic preview:

```sh
PYTHONDONTWRITEBYTECODE=1 python3 tests/render_style_preview.py ~/Pictures/dmenu-preview.png
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -p 'test_*.py' -v
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software /usr/lib/qt6/bin/qmltestrunner -input tests
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests
/usr/lib/qt6/bin/qmllint -W 0 -I /usr/lib/qt6/qml WheelTrace.qml PickerStyle.qml ListEdgeFade.qml TouchpadScrollController.qml Picker.qml PickerSurface.qml LauncherSurface.qml shell.qml Launcher.qml LauncherState.qml QueryProvider.qml FileSearch.qml CalculatorSearch.qml
```

The preview uses production `PickerSurface` components with inert synthetic data,
a 160px results viewport, and no compositor blur. It refuses to replace an existing image.

Picker tests also check accessible roles, names, metadata, selection changes with
typing focus retained, press callbacks for stdin/apps/files/calculations, and one
Return activation. `test_launch_feedback.py` executes the production launch
callbacks in Qt's JavaScript engine with inert process/state fakes; no notification
is sent. It covers helper-start failure, nonzero/crashed handoff, uncertain outcome
wording, focus release, shutdown, and no retry/reopen. CLI worker tests retain
argument validation and timeout coverage. These checks do not verify Orca speech
or native notification delivery.

Tests cover the CLI contract/cleanup with a fake non-GUI child and the actual
picker UI headlessly, including Page Up/Page Down and actual wheel events. A
PySide6 test (skipped if unavailable) injects phased touchpad wheel events and
checks pixel input, release momentum, interruption, and native fallback. A
windowless Quickshell integration test reads fixture desktop files and verifies
IDs, metadata, duplicate names, and Hidden/NoDisplay filtering. Real application
launches and Wayland focus/blur still require a manual desktop check. The RHI
run additionally verifies rendered shadow alpha and transparent corners; that
shader-specific check is skipped with the software backend. Resident IPC tests
use a separate private runtime and a windowless fixture, never the live launcher.
Filename/content query tests use an in-memory TinySPARQL fixture, including
literal FTS operators, content-only column scope, root filtering before LIMIT,
availability, and deduplication. Lifecycle tests use a fake search helper to
check debounce, mode routing, cancellation, startup inactivity, and stale replies.
Neither queries the user's real index nor activates it.
Calculator tests evaluate real Numbat expressions with currency fetching disabled
and test cancellation, invalid input, offline-profile validation, and mode routing.

Handoff regression tests launch a private non-GUI fixture, close helper output
pipes, then require the descendant to survive writing both stdout and stderr.
They reap their own descendants and remove their temporary files. To also test
installed UWSM/GTK with a private desktop entry (no windows or real apps):

```sh
PYTHONDONTWRITEBYTECODE=1 HARMONY_TEST_REAL_HANDOFF=1 python3 -m unittest discover -s tests -p test_launch_handoff.py -v
```

This opt-in check requires the UWSM app daemon already running and a usable GTK
display connection. It does not restart services or use persistent desktop files.

Desktop acceptance checks: open with Super+Space, type immediately, clear back
to the compact bar, and rapidly toggle closed/open. Search should keep focus
and its vertical position. With enough matches to scroll, check slow and fast
touchpad gestures, reverse direction, and use an arrow key to return to keyboard
navigation. Check any platform-provided momentum stops when typing. Click
outside on the same monitor and another monitor, then reopen. Check
stdin cancellation returns exit 1. Focus grabs and end-to-end opening latency
are not verified by the headless suites.

With Orca running, check both stdin and application search: Up/Down, Tab/Shift+Tab,
and page navigation should announce the selected name and visible metadata while
typing stays in search. Check accessible result activation, single Enter
activation, filtering to no results, and late file-result arrival without repeated
speech for an unchanged selected app. This native screen-reader check remains
user-run; headless attached-property tests cannot establish what Orca announces.

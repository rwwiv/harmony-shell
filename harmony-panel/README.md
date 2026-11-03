# Harmony panel

Standalone Quickshell 0.3.1 configuration. Manual launches use comparison mode;
the prepared systemd unit enables primary-panel mode when the user activates it.
Status monitoring is read-only; controls change settings only on explicit use.

The supported entrypoints are `../panel.qml` and `../notifications.qml`, sharing
the parent Quickshell configuration root while running as independent processes.
This directory holds implementation and helper files; `PanelShell.qml` owns the
shell composition. Its `shell.qml` is a compatibility launcher, not the systemd
or IPC target. Helper paths are injected from the entrypoint so they do not
depend on the process working directory or the former subfolder config root.

Launch from a terminal:

```sh
quickshell --no-duplicate --path ~/.config/quickshell/panel.qml
```

A full-width, 38-logical-pixel-high bar appears directly below
Waybar on every Quickshell screen, with no outer gap or horizontal frame padding.
This temporary comparison layout reserves no desktop space. Normal
exclusion respects Waybar's existing reservation without hardcoding its height;
the Top layer sits above ordinary application windows. Fullscreen state switches
the bar to Bottom so showing it cannot cover an existing fullscreen window;
unknown fullscreen placement also uses Bottom. Each screen owns its bar,
same-screen popup and focus grab; collectors and command runners
are shared at the shell root. Only one popup group (root plus optional connectivity
child) is open globally: switching
screens closes the old popup before opening the new one, and removing its screen
clears ownership. Screen additions/removals follow `Quickshell.screens`. Hidden
tests cover screen binding and reloads; physical hotplug and cross-monitor input
routing still require desktop verification. Stop it with Ctrl+C in that terminal.
The native host, half-opacity background, and input region span the screen with
opposing horizontal anchors. Status icons stay right-aligned. The 和 Control Center
trigger leads the right-aligned system icon group; the clock stays screen-centered and workspace
buttons stay left-aligned. Tray icons open from the leading bar module and remain
in Control Center until its grid is retired. Native and background widths stay stable through
content changes and animation endpoints. Popup palettes support live semantic
configuration with Zenbones defaults and optional accent emphasis.

### Desktop-study layout

The approved Controls arrangement is the default layout. It exposes DND and Keep
awake, Capture/Record selection and the existing tray. Bluetooth and Tailscale use
their own exclusive bar popovers, so the right group reads 和 · Tailscale ·
Bluetooth · network · microphone · volume · battery.
Night light and dark appearance are not added by this build.

The settings key `panel.studyLayout` (default `true`, [live configuration](#live-configuration))
selects it. `"panel": {"studyLayout": false}` restores the previous Controls
arrangement (title, Bluetooth and Tailscale split tiles, adjacent child card) and
the five-module bar, live and without a restart. It is the rollback until a
later commit removes the key and the legacy menu together.
The key changes Controls/bar placement only; it does not undo the independently
approved Audio, Battery, Bluetooth, Session or palette changes.

`HARMONY_DESKTOP_STUDY` and `HARMONY_CONNECTIVITY_CONTROLS` are no longer read. A
value left in the user manager's environment is ignored; clear it yourself with
`systemctl --user unset-environment HARMONY_DESKTOP_STUDY`, and remove any
`Environment=` service override that set either variable.

Recording has Stop only while confirmed active. Elapsed video time remains
unavailable until reliable recorder metadata exists; process age is not used as
a substitute.

The watched `appearance.popup` settings contract below is the theme-engine input;
no theme-switch hook or additional daemon is installed. Preserve other settings
when generating its palette. Accent emphasis defaults on and affects active modes,
not independent semantic status dots or launcher/OSD silhouettes.

### Systemd cutover

`~/.config/systemd/user/harmony-panel.service` follows the existing Waybar unit's
graphical-session lifecycle. It sets `HARMONY_PANEL_PRIMARY=1`, reserving 36px
instead of the manual comparison mode's zero reservation. It restarts on failure
after three seconds. No service activation is performed by editing these files.
The existing UWSM session environment export remains in place.

Run these commands yourself, in order. Stop the existing comparison instance
before enabling the service so `--no-duplicate` cannot leave it unsupervised.
If no comparison instance is running, skip the `quickshell kill` command.

```sh
systemd-analyze --user verify ~/.config/systemd/user/harmony-panel.service
systemctl --user daemon-reload
quickshell kill --path ~/.config/quickshell/panel.qml
systemctl --user disable --now waybar.service
systemctl --user enable --now harmony-panel.service
systemctl --user status harmony-panel.service --no-pager
journalctl --user -u harmony-panel.service -b -n 50 --no-pager
```

Check one top row, 36px reserved space on every monitor, popup alignment, and
the recording indicator with a recording you start and stop yourself.
Rollback:

```sh
systemctl --user disable --now harmony-panel.service
systemctl --user enable --now waybar.service
```

Existing `restart-waybar` directly launches Waybar, bypassing its disabled unit;
avoid that helper after cutover. Waybar reload/output keybindings still target Waybar.
For Harmony restart use `systemctl --user restart harmony-panel.service`.

### Calendar events

The clock calendar shows event dots and a five-day rolling agenda from
enabled, selected Evolution Data Server calendars. Google Calendar opens in the
browser for editing; Harmony never creates, edits or deletes calendar objects.
`harmony-menu calendar` sends one `calendar toggle` request to the running panel:

```sh
quickshell ipc --path ~/.config/quickshell/panel.qml call -- calendar toggle
```

The keyboard route opens on the focused screen, falling back to the first, with
focus and its ring on today. A second call closes Calendar on any screen before
checking opening guards. Opening refuses while the bar or that screen's clock is
hidden, no host exists, or Capture is busy or committed to its handoff. Admission
closes Session, Capture and Reminder before opening the shared popover. Another
popover switches in place on that screen or closes on the previous screen.
The wrapper accepts no argument, has a two-second deadline and one-second kill
grace, exits 0 only for `true`, and exits 2 otherwise without a retry, Walker or
cold start. No keyboard binding is installed.

Opening starts today; selecting a date starts the five-day range there. Day headings
stick while scrolling, with the shared touchpad controller and discrete wheel steps.
Events mode reserves a 360×712px card, even for empty or unavailable results.
The agenda takes the height left below the six-week 36px-cell grid and above the
fixed footer. A wrapping header status takes space from the agenda, not the footer.
Short hosts shrink the agenda to one heading plus one row; below that floor the
outer frame scrolls. The navigator header puts previous and next before the month,
with tooltips naming each direction and descriptions naming the target month.
Status wrapping is measured against all twelve localized month titles for the year.
Day headings use Heading text (13px, weight 600), with Today or Tomorrow when true,
and No events in the trailing slot only when the day is known empty. There is no
section fill or inset. Event titles use Content text (15px system), one line with
a tooltip when cut; times use Quiet text (13px Dank Mono), formatted `hh:mm AP`.
An ongoing one-day event reads Now · until followed by its end time. Multi-day
all-day events name their inclusive end on their first visible agenda day only.
Day gaps are 16px and event gaps 8px. Sticky headings clip rows beneath them.
Quiet Open Google Calendar and Go to today commands share the footer, with 32px
targets and Content-size labels. The shared indicator appears on movement,
hover or drag and hides after its hold without a fade.
The selected month's six-week query already covers all five agenda days, including
month/year boundaries. Days outside a received snapshot remain Unknown.
Pointer month navigation fades the grid and agenda together on one content entrance.
`appearance.calendarMonthFadeTogether: false` selects the comparison form: only the grid fades,
and the agenda stays opaque, settling any previous day-selection fade. The default
is together. This boolean applies live through the existing settings file, without
a restart. Changing it settles current motion rather than replaying a transition.
Within a month, pointer selection fades the agenda and swaps the chip immediately;
date-only selection blends the chip. Keyboard changes paint immediately without
fades, including autorepeat. Today's outline remains as an inner ring when selected.
An outside-month day press guards the replacement grid against its second
double-click; the stationary month arrows still accept two presses as two months.
Completed helper prefetches reach the UI before navigation, so a buffered month
stays unmarked while its pipe reply arrives.
GOA/EDS own authentication. Runtime dependencies are `python-gobject`,
`evolution-data-server` (including ECal introspection), and `libical` introspection
(4.0 on this system, 3.0 on older EDS). Account setup remains in Online Accounts.

One root-owned `calendar_monitor.py` process receives bounded six-week ranges over
stdin. ECal expands recurrence, exclusions and detached exceptions; timed events
use the local timezone, all-day dates keep their exclusive end. Reads run away
from the UI, refresh every minute, and have a 25-second helper deadline plus a
panel watchdog. Navigation never waits. Source changes immediately discard the
reader's old snapshot. Changed agenda rows from background refreshes wait while
the pointer is in the region plus 16px; a navigation reply bypasses that hold.
Failed v2 refreshes retain an in-memory snapshot marked as a failed
read, independently of Offline; unknown results never say “No events.” A helper
exit clears details because source
membership can no longer be watched. Nothing is persisted by Harmony; EDS may maintain
its own cache. Logs contain only fixed failure codes, never event/account data.
Retries back off to one minute. `HARMONY_CALENDAR_EVENTS=0` restores date-only mode.
V2 is the default; `HARMONY_CALENDAR_V2=0` restores the complete version-1 path
after a panel restart, including its old stale-as-Offline behavior and no range
cache. The temporary flag remains until V35 and V36 pass.

The helper accepts protocol v2 and retains protocol v1 for rollback.
V2 opens EDS clients without waiting for their remote-connected state, then
queries the available events. It does not request a refresh or bypass EDS;
sync and account status remain separate from the read. V1 keeps its existing
connection wait.
V2 retains opened EDS clients across month navigation and refreshes. Source/account
configuration changes invalidate them on the serialized worker; read failures and
backend death discard affected clients before the next read. Navigation dispatches
without the legacy QML/helper delays, including during a pending source-change
debounce. Source/event-change bursts coalesce for 150ms. V1 retains both original
delays and per-read connections.

The v2 helper prefetches exact six-week month grids for twelve months either side
of the viewed month (25 grids), nearest first, after the foreground reply. Civil
date arithmetic preserves the requested weekday alignment; the 1971–2100 limits
also bound each grid's end. Recentering retains overlapping chunks and evicts those
outside the new window. Navigation cancels background work, serves a held chunk
without an EDS query, and prioritizes an unheld foreground range before resuming
prefetch. Non-cancellable ECal UID reads can still delay a cache miss until they
return or the existing helper deadline expires. This does not establish live UI
latency.

The buffer holds at most 25 chunks, 8,192 event records and 8 MiB of serialized
event JSON in total; Python objects have additional bounded overhead. Every chunk
and wire reply still obeys the 42-day, 2,048-event and 1 MiB limits. Failed, partial,
cancelled or oversized reads are not buffered. Budget-limited or failed prefetches
wait for navigation or the next minute refresh rather than spinning. The minute
refresh drops buffered chunks, refreshes the foreground, then replenishes them.
An oversized prefetched chunk reports non-terminal `prefetch_limit` without
discarding the healthy foreground or other held chunks. Retiring any view also
invalidates its buffered coverage, even when navigation superseded the failed
read; the current foreground is re-read through replacement coverage.

Each retained client owns an ECal view with initial object notifications disabled.
Its first read waits for the view's initial completion under the same 25-second
deadline, so no buffered snapshot predates live change coverage. Subsequent reads
reuse the ready view.
Added, modified and removed events invalidate both helper and QML-held details;
transient client/account connection changes also invalidate details without
reconnecting healthy clients. Account facts are recomputed on cache hits, not
replayed from chunks. Watch failures and backend death clear details and report
`calendar_watch_failed`; repeated watch failures fall back to the minute refresh.
Disconnected callbacks cannot invalidate replacement watches. Shutdown disconnects
handlers and releases views through ECal's asynchronous disposal, without blocking
the main loop on its non-cancellable synchronous Stop call. Nothing survives a
helper restart.

Range-wide ECal expansion is not used: EDS 3.60's `get_objects_sync()` drops the
range query's error and omits its timezone argument, so it cannot preserve the
explicit read-failure and floating/all-day filtering contracts. Per-UID expansion
continues to let ECal merge detached recurrence exceptions.
V1 payloads and failure behavior are unchanged. V2 separates real collection
accounts (`provider`, `state`, `selected`) from an aggregate `offline` boolean,
so a selected offline client needs no invented account. An unrelated disconnected
collection is omitted; sign-in needs remain visible even without selected
calendars. V2 isolates failed selected calendars in `unreadable`, preserves other
calendars' events, and skips malformed occurrences with constant diagnostics.
Only a failed refresh after a success is `stale`; `loading` distinguishes a new
range or source invalidation, and `range` rejects unsupported years without
exiting. All-day `spanFirst`/`spanLast` preserve unclipped dates. V2 text keeps
joiners and unassigned characters while removing control, surrogate, private-use
and bidi-override/isolate characters. Account identity and native error text do
not cross the protocol boundary.

The v2 client keeps at most three recently used range snapshots in memory. A
held range appears immediately and stays unmarked while its replacement loads;
it also holds up to 25 ready foreground or speculative chunks, independently
bounded to 8,192 event records and 8 MiB of serialized event JSON measured as UTF-16.
Speculative replies carry `preload: true`, the foreground request id, and its
`generation` (the helper epoch). They enter only that generation's cache after
its ready reply, never replace the visible snapshot or extend a watchdog, and
never enter the v1 path. Navigation displays the exact requested range, not the
old month's details. An unheld range is Unknown. A source-change loading reply
invalidates every held range, even when its request has been superseded. Event-change loading replies
do the same, fencing speculative replies until the next ready generation.
After a ready foreground reply, the helper replays still-held chunks under that
request and epoch, one bounded reply per low-priority idle turn. This replaces
old-id preloads that reached the pipe before navigation but the UI correctly
rejected afterward, without rereading EDS. New navigation, invalidation, refresh
and shutdown cancel the replay queue; each turn rechecks chunk membership and
current account facts before emitting, and input/foreground work takes priority.
Helper exit, terminal diagnostics and watchdog
termination also clear both the visible snapshot and cache. Restarting is
Unknown until a reply; three consecutive starts without a usable reply become
Unavailable, including after further navigation, until a usable reply arrives.
`registry_unavailable`, `output_limit` and `bridge_unavailable`
are immediately Unavailable. Any non-loading snapshot reply, including a stale
reply, resets backoff. Only allowlisted constant diagnostic codes enter the
journal, once per code change as `harmony-panel: calendar <code>`; malformed
output is redacted and restarts the reader. Further diagnostics cannot extend
an interruption's forced-kill deadline. No request is sent outside the
1971 to 2100 bounds. Title validation counts up to 160 Unicode codepoints,
not UTF-16 units, matching the helper's bound.

`Calendar.snapshotState` separates Ready, Unknown, Offline, Needs action,
Refresh failed, unreadable calendars, Unavailable and No calendars. Needs action
retains each sign-in account's provider and selected-calendar fact.
`Calendar.presentation` maps those facts to one header status and at most two
condition lines inside the reserved agenda region, with failures first. Sign-in
takes precedence over Offline in the header. Its line says Google or Account
events aren't shown when none of the sign-in accounts owns a selected calendar,
otherwise events can't update; multiple accounts use Some events. A failed refresh
keeps rows with "Couldn't refresh events."; unreadable counts name the affected
calendars. A read failure without held data says "Couldn't read calendars." and hides
the list. "Events unavailable" and "No calendars to show." also hide the list.
Sign-in and No calendars condition rows offer compact Quiet Open Online Accounts in their trailing
lane, described as "Opens Online Accounts". It runs the `accounts.online` catalogue
command through the shell's Online Accounts runner. Calendar requests dismissal
only on successful launch-helper completion, not merely helper startup. Start or
completion failure keeps the popup open and replaces the condition text with
"Couldn't open. Try again." in error ink; the command label stays unchanged.
While pending, its accessible description adds Pending immediately and its drawn
label becomes "Opening…" after the shared 200ms delay, within the reserved width.

Open Google Calendar requests dismissal when its URL launcher returns true. A false
result keeps both footer labels and shows "Couldn't open the browser." directly
above the footer in error ink, taking space from the agenda inside the reserved
680px content height, so the footer stays fixed. An accounts failure replaces its
condition text without moving its command. A retry clears its own failure; a fresh
opening clears both. Closing drops Calendar's ownership of the pending result,
not the helper, so a late result neither dismisses a later opening nor adds a stale failure.
Runner diagnostics remain independent of popup lifetime. Go to today never requests
dismissal. These are request/result contracts, not proof that an external app mapped
or took focus. Native V36 (browser dismissal/focus and Online Accounts window
matching) remains owner verification, as do the Google sign-in repair and V37.
Unknown shows five headings with no empty claims; after 200ms the first heading's
trailing slot carries static waiting dots. A held range never gains a waiting mark.
An unchanged refresh preserves rows, current row and scroll position; changes
wait while the pointer is in the agenda's 16px freeze margin, except navigation replies.
Left and Right do nothing inside the agenda; Page keys scroll without moving the
current row, hiding its tooltip when it leaves the viewport.
The private offscreen `test_calendar_state_native.py` fixtures exercise the
shell's actual CalendarState flag binding with fake helpers, never EDS accounts.

Read-only metadata verification on 2026-10-01 found two selected calendars (local
and contacts), no Google CalDAV calendar, and one enabled Google collection
awaiting credentials. EDS recorded the last credential request as `rejected`,
without an underlying error. GOA reported calendar access enabled and no attention
needed; both Secret Service collections were unlocked. The rejection's underlying
cause (for example, revoked consent or missing permissions) remains unknown.
Google event delivery needs account/EDS credential recovery outside Harmony.
No sign-in or account changes were performed. Empty agendas keep all five headings
inside the same bounded viewport as populated agendas.

Focused offline checks (synthetic events only):

```sh
python3 -B -m unittest discover -s tests -p test_calendar_monitor.py -v
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests/tst_Calendar.qml
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests/tst_CalendarPresentation.qml
/usr/lib/qt6/bin/qmllint -W 0 -I /usr/lib/qt6/qml CalendarState.qml CalendarMenu.qml ClockButton.qml PanelInstance.qml shell.qml
python3 -B tests/render_calendar_preview.py ~/Pictures/harmony-calendar-agenda-refined.png
```

Reload Harmony yourself with `systemctl --user restart harmony-panel.service`
if automatic configuration reload has not picked up the change. Live Google
sync, browser handoff, and compositor layout remain user-run checks.

### Show/hide

**Super+Shift+Space** (Toggle top bar) toggles Harmony on every monitor through
one root-owned IPC target. The panel must already be running:

```sh
quickshell ipc --path ~/.config/quickshell/panel.qml call -- bar toggle
quickshell ipc --path ~/.config/quickshell/panel.qml call -- bar hide
quickshell ipc --path ~/.config/quickshell/panel.qml call -- bar show
quickshell ipc --path ~/.config/quickshell/panel.qml call -- bar visible
```

The `--` keeps Quickshell 0.3.1 from interpreting the `show` method as its CLI
subcommand. `visible` reports the shared requested visibility. Hiding closes the current
popup, including tray context menus, and releases its focus grab before unmapping
the bars. Unmapped bars release their layer-shell reservation; showing restores
the primary mode's 36px reservation. Services stay
alive; showing does not reopen a popup or request focus. Repeated show/hide calls
are harmless. Visibility is transient and starts shown on process startup.
If IPC cannot find an instance, inspect `systemctl --user status harmony-panel.service`
and `quickshell ipc --path ~/.config/quickshell/panel.qml show`; the keybind
does not launch another instance.

### Native OSD (staged, opt-in)

The compatibility entry point `harmony-swayosd-client` now supports Harmony's
native OSD. Routing remains SwayOSD until the enable file exists. No service is
started, stopped, disabled or uninstalled by the router. Unsupported legacy
options still go to SwayOSD; current volume, brightness, keyboard, custom-message
and player bindings are covered, including `uni-brightness`'s DDC path.

Native routing requires primary-panel mode (`HARMONY_PANEL_PRIMARY=1`, already
set by the panel service). Manual comparison mode stays on SwayOSD because another
bar's reservation displaces Harmony; its screen-global OSD offset is not resolved.
After loading this panel revision in primary mode, run these yourself:

```sh
quickshell ipc --path ~/.config/quickshell/panel.qml call -- osd ready
# Continue only when this prints true.
mkdir -p ~/.config/harmony-panel
touch ~/.config/harmony-panel/native-osd
hyprctl reload
hyprctl configerrors
```

If the running panel has not loaded the endpoint, restart it yourself with
`systemctl --user restart harmony-panel.service` first. The Lua reload picks up
the `harmony-osd` blur/fade rule, matching `qs-dmenu`. For one invocation,
`HARMONY_NATIVE_OSD=1` enables native routing and `HARMONY_NATIVE_OSD=0` forces
legacy routing. Rollback is `rm ~/.config/harmony-panel/native-osd`; the original
wrappers and Lua file are also saved under
`~/.local/state/harmony-panel/osd-migration-20260930-2230/`.

Bars use Top normally and Bottom during fullscreen, with a fixed 38px native
surface and input region. Unlike Bottom, Top avoids invalidating Hyprland's
background blur cache on every bar commit during normal desktop use. Bottom
keeps remapped bars below existing fullscreen windows on Hyprland 0.56.2.
Primary bars reserve 38px; comparison bars reserve nothing and do not admit native
feedback. Clock, workspaces, indicators and popover placement use the same height.

Each screen has one normally unmapped 300×44 logical-pixel Overlay host for all feedback.
Feedback is horizontally centered, with its center at 80% of the screen's logical
height, independent of bar visibility and fullscreen state. The OSD uses
ordinary application-background blur (`ignore_alpha = 0`); the OSD-only xray
trial has been removed.
Its empty input region,
`WlrKeyboardFocus.None` and `focusable: false` make it passive. `OsdSurface.qml`
also declares Ignore exclusion followed by `exclusiveZone: 0`; the native setter
resets the exclusion mode to Normal, so the final mode depends on binding
application order (not checked live).
[native-v0.3.2: /usr/lib/qt6/qml/Quickshell/Wayland/quickshell-wayland.qmltypes;
src/wayland/wlr_layershell/wlr_layershell.hpp:147-153; owner compositor check outstanding]
It never opens, copies, reveals or reserves space for a bar
and never participates in popup coordination or focus grabs. The rounded
surface uses `PopupStyle.osdSurface`, with the launcher's 1px edge and no shadow or title.
Its RGB follows the live popup palette, darkened by `1.18` to remove the
default base lift (giving `#1c1917`); `PanelStyle.osdSurfaceOpacity = 0.75`
matches `dmenu/PickerStyle.qml` independently of `appearance.popup.surface.opacity`.
Level feedback uses artwork and a continuous track, without a percentage;
custom messages use the same compact surface without a fabricated level.
OSD remains pill-shaped, independently of `appearance.roundedCorners`,
with a radius of half its painted height.
`osdBorderWidth = 1` draws the edge using live popup edge RGB at independent
`launcherEdgeOpacity = 0.10`, matching the launcher's default `#b4bdc3` at 10%.
Custom palette RGB remains local to each consumer; popup edge opacity does not
change the OSD edge.
Neither setting changes surface opacity, artwork, or level-track geometry.

`osdSizeScale = 1.0` in `../components/PanelStyle.js` sets the manual uniform size
multiplier. Each native host also applies `clamp(sqrt(2 / devicePixelRatio), 1, 1.25)`:
a gentle logical-size preference for lower display scales, not a correction for
Qt's pixel scaling. `osdReferenceScale = 2.0` sets the baseline;
`osdMaxSizeBoost = 1.25` caps the increase at 25%. Set the latter to `1.0` for
fixed logical sizing. No screen dimensions or monitor names enter this calculation.

| Window DPR | Logical paint size | Native host size |
| --- | --- | --- |
| 2 | 300×44 | 300×44 |
| 1.5 | 346.41×50.81 | 347×51 |
| 1.333… (4/3) | 367.42×53.89 | 368×54 |
| 1 | 375×55 | 375×55 |

Both animation variants use their own reactive `QsWindow.devicePixelRatio`.
Quickshell 0.3.1 forwards `QWindow.devicePixelRatio()`, falling back to the assigned
screen before native creation, and notifies on creation and DPR changes. Window
DPR retains fractional scaling; screen DPR can differ on Wayland. Unknown,
non-finite or non-positive inputs use the baseline boost of 1. Missing screens
remain unmapped. Service-free previews default to the baseline unless supplied a scale.

Baseline icons are 24.2px, padding/gaps 13.2px and the track 232.35×4.4px.
The combined multiplier scales these together with message text; text pixel sizes
round to integers without a post-render transform.
The historical `osdScale = 1.1` height/content shaping stays independent. Native
dimensions and the presentation clip round up together; fractional paint is centered
inside that viewport rather than using a narrower fractional clip.
The bar host, reservation and input stay 38px.

`OsdPlacement.js` owns the `centerY = 0.8` placement token. Top margin is
`round(screen.height * centerY - hostHeight / 2)`, clamped to an 8px edge inset
(reduced on tiny screens). Coordinates are screen-local logical pixels: a
1536×960 screen places its 44px host at y=746, center y=768.
The focused monitor is sampled per event, with first
screen fallback when focus is unknown. Explicit stale monitor names are rejected.
Monitor removal cancels pending feedback. Passive service changes never open or
move an OSD. Physical hotplug and compositor fullscreen placement still need
desktop verification.

New events restart the 1200ms inactivity timer. Motion matches the actual
`~/.local/bin/qs-dmenu` renderer: `dmenu/LauncherSurface.qml` keeps content opaque
and stationary; `~/.config/hypr/looknfeel.lua` selects compositor `fade`.
Both use inherited `fadeLayersIn` speed 1.79 (179ms) and `fadeLayersOut` speed
1.39 (139ms), with `almostLinear` cubic Bézier (0.5, 0.5, 0.75, 1).
There is no QML opening or exit animation, translation or control delay. Logical
close immediately unmaps; Hyprland retains the complete outgoing image for its
fade. Updates while open change the reading immediately. `attached` and
`standalone` are historical state names; both now use the same detached placement.
The OSD unmaps on expiry; bar geometry and stacking
never change for feedback. OSD placement and application transitions are not
compositor-atomic.

`tests/test_osd_surface.py` renders the production bar contents in an offscreen
Quickshell floating host with the OSD paint adapted into the same capture canvas,
asserting fixed bar geometry, fullscreen-dependent layering, passive Overlay contracts,
placement, immediate unmapping and the entire extension alpha field. It does not prove
Wayland blur, fades or pointer routing. `tests/tst_OsdPresentation.qml` covers
ownership, unmapping, stationary content and live palette changes. User verification
must check fractional scaling, click-through, unchanged application geometry and
fullscreen handoff. Activate this placement change yourself with
`systemctl --user restart harmony-panel.service`.
No new environment setting is required.

Decision: `~/Developer/memory/decisions/20261002-harmony-detached-osd-dmenu-fade.md`.
The compositor's global animation opt-out applies to dmenu and OSD. The shell's
local `animationsEnabled` selects an otherwise identical `harmony-osd-static`
host with `no_anim = true`. Changing it replaces only the passive OSD host;
namespace cannot change after connection. Already-retained compositor exit
images still follow its global setting. Palette values do not animate.
Fullscreen feedback temporarily prevents direct scanout; unmapping
restores eligibility, subject to the compositor's other constraints.

Common volume and display commands use a shell fast path and one `osd admitV1`
IPC call, without Python startup or a readiness round trip. The resident returns
`accepted` after admission, not after confirmed hardware success. Initial audio
targets come from the shared `AudioDeviceState`, clamp at 100%, and preserve mute.
The resident serializes one `wpctl set-volume` per admitted nonzero delta, with
independent input/output target accumulators. It never also invokes the native
setter. Only superseded observations are coalesced. Queue overload is rejected
before admission; device identity is checked again before each queued write.
While an admitted write's ticket is pending, each volume or mute level the node
reports is displayed as it arrives. The resident never calls the native setter,
so such a change is the server's own report.
After the latest write completes, `wpctl get-volume` reads the exact node and
displays its actual level, including hardware quantization, not the requested
target. There is no initial delay or fixed polling wait. Each process has a
500ms deadline and 100ms kill grace; feedback has a 700ms lease. An expired or
superseded feedback lease does not cancel admitted writes. Failed or cancelled
operations log ticket, node, direction, expected/observed levels and attempt count.
No mutation is retried.

Read-only inspection found the current sink advertising `volumeStep: 0.076923`.
Quickshell 0.3.1's `PwNodeBoundAudio::setVolumes` skips smaller device writes but
updates its local value optimistically. This is consistent with the observed
5% action timeouts, though no live mutation reproduction was performed. Using
wpctl as the sole write owner avoids that native suppression. Its volume setter
normalizes channels to the requested level, unlike Quickshell's proportional
balance setter. The old ticketed endpoint remains available for compatibility;
its confirmation now compares predicted channel zero (what wpctl reports), not
the native channel average. Neither route displays optimistic native state as
confirmed feedback.

Decisions: `~/Developer/memory/decisions/20261001-harmony-osd-resident-admission.md`
and `20261001-harmony-osd-single-owner-audio-write.md`.

`+0` is presentation-only. Mute helpers remain sole owners of their synchronous
toggle and hardware LED logic, then enter the one-call read-only path without
recursive readiness checks. Internal brightness uses one bounded hardware
command and one feedback IPC; fallback after that write is presentation-only.
`uni-brightness` retains focused-monitor and DDC selection/read/write/readback.
DDC hardware can still dominate latency. Zero remains zero, and DDC at a limit
refreshes feedback without rewriting the value.

The compatibility router reads media metadata before running `playerctl` once,
then polls every 30ms for up to 0.65s for a confirmed playback state or changed
track tuple (track ID, artist, title). Each read is bounded by 0.5s and the
remaining settle budget. It presents play, pause, stop, next or previous artwork
only after confirmation, with `Artist - Title`, either field alone, or the
player name when both are empty. Whitespace and controls collapse to spaces;
text is plain, limited to 160 UTF-16 units without splitting a character, and
passed as one IPC argument.
Unreadable or unsettled metadata shows nothing and logs at most one sanitized
readback diagnostic; a completed action still exits 0. Action failures retain
exit 1 and their existing diagnostic, without feedback or replay. Passive
player changes open nothing. The live wrapper forwards media keys with their
original arguments to this router. Unsupported actions and native-off calls
retain SwayOSD's handling and feedback.

IPC has a two-second timeout and one-second kill grace. Explicit pre-dispatch
`unavailable`/`rejected`, the exact Quickshell 0.3.1 absent-method response, or an
unambiguous absent-instance response can enter the old compatibility router.
Timeouts, lost replies and unknown responses never replay an action. Thus a
still-running old panel safely uses its ticketed endpoint until this revision is
loaded. Clients do not start or restart the panel. If automatic QML reload has
not loaded the revision, restart the panel yourself before expecting the faster
route. `HARMONY_OSD_FAST_PATH=0` restores the previous Python router; the native
enable file and `HARMONY_NATIVE_OSD` override retain their existing meaning.
Feedback failure does not fail or repeat a completed brightness or mute action.

Offline verification uses fake services, private IPC runtimes and command stubs:

```sh
env -u WAYLAND_DISPLAY python3 -B -m unittest discover -s tests -p 'test_osd*.py' -v
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests/tst_Osd.qml
env -u WAYLAND_DISPLAY python3 -B tests/benchmark_osd_transport.py
python3 -B tests/render_osd_preview.py ~/Pictures/harmony-osd-preview.png
python3 -B tests/render_popup_preview.py --panel osd ~/Pictures/harmony-osd-surfaces.png
```

The renderer refuses to overwrite existing images. Tests never adjust actual
audio, brightness, media playback or input devices. Live layer placement,
click-through, focus preservation, direct scanout restoration and physical
hardware behavior remain user-run checks.

The private transport benchmark uses real Quickshell clients, a synthetic
resident and fake audio/readback. In 30 interleaved samples, the original router
measured 219ms p50 / 243ms p95 versus 60ms / 67ms for one-call admission. These
are wrapper/transport timings, not key-to-visible or hardware completion times.
The resident's write/read subprocesses and compositor mapping/reveal add latency.

### Settings menu routes

`harmony-menu` → Style → Hyprland edits `~/.config/hypr/looknfeel.lua`.
Setup opens `monitors.lua`, `bindings/bindings.lua`, and `input.lua` under the
same directory; Keybindings and Input appear only when their Lua files exist.
Setup → Config → Hyprland opens the importing `hyprland.lua`.

Toggle → Top Bar sends the same `bar toggle` IPC call as Super+Shift+Space,
with a two-second timeout and one-second kill grace. The method returns no
value; client failure or timeout goes to stderr with a nonzero exit status.
The menu never retries a toggle or starts a panel or Waybar instance.

Setup → Config → Harmony panel settings edits
`~/.config/harmony-panel/settings.json`, without restarting a service; the
existing file watcher applies valid saves. The old `Waybar` selection label
remains an alias for this editor route for menu extensions, but is no longer
displayed. There was no direct `harmony-menu waybar` CLI route.
Audio, Wifi, and Bluetooth retain their existing launcher helpers.

Fake-menu/helper verification (no desktop connection or actual editor):

```sh
python3 -B -m unittest discover -s tests -p test_menu_settings.py -v
bash -n ~/.local/bin/harmony-menu
```

### Session menu

**Super+Escape** and **XF86PowerOff** retain their existing `harmony-menu system`
bindings. That route now opens a centered native Quickshell session menu on the
focused monitor (first screen fallback). `harmony-menu session` is an alias.
There is no session button in the bar. The surface is independent of bar
visibility and geometry; opening it does not show a hidden bar. Controls provides
a trailing Session icon after the capture divider. Controls closes on that frame
and Session opens on the same screen. The icon has its own Tab stop, "Session"
tooltip/name, and an opens-dialog description. The root menu's System entry uses
this same route; other root-menu behavior is unchanged.

The default route sends one `session toggle` directly from Bash, without Python
startup or a preliminary readiness call. The resident checks readiness before
changing visibility and acknowledges with `true`. The client has a two-second
deadline plus a one-second kill grace; cancellation terminates and reaps it.
Only Quickshell's unavailable-instance exit status 255 enters the existing Python
recovery path: check `session ready`, request a nonblocking start of
`harmony-panel.service` if needed, wait up to five seconds for readiness, then
send one `session toggle`. Recovery IPC calls have two-second deadlines and the
service start request has a three-second deadline. Unacknowledged replies,
timeouts, and other client failures report to stderr without replaying a toggle,
a Walker fallback, or another standalone shell instance. Set
`HARMONY_SESSION_FAST_PATH=0` to use Python recovery directly. Direct `system` and
`session` routes reject extra arguments before IPC. For an already-running panel,
the direct commands are:

```sh
quickshell ipc --path ~/.config/quickshell/panel.qml call -- session ready
quickshell ipc --path ~/.config/quickshell/panel.qml call -- session toggle
```

Opening performs no capability probe or subprocess launch. Session actions are
presented immediately; executable and suspend checks happen only after
selection. The old menu-only `suspend-off` flag is not a
platform capability. Up/Down and Tab/Shift+Tab cycle the present actions, including
Blocked commands; Home/End
select the first/last action. Space
or Enter activates controls. Log out, Restart, and Shut down require a second explicit
confirmation, with Cancel initially focused. Pointer-opened confirmations retain
focus without keyboard chrome; a keyboard opening or navigation shows the shared
focus ring. Left/Right do nothing in the rest column. Escape cancels confirmation and restores the initiating action first,
then closes the menu; outside click or repeating the shortcut dismisses it.
Reopening clears confirmation. Opening a bar popup dismisses this surface and
vice versa. Monitor removal dismisses a surface on that monitor.

The native host maps with keyboard input disabled, then enables OnDemand input
and its single-window focus grab after the first submitted frame, matching the
popover mapping policy. Closing releases both immediately. Offline tests cover
this lifecycle; compositor focus acquisition still needs desktop verification.

The visual and focus order is Lock, Sleep, Log out, Restart, Shut down. Each is
an ordinary Direct command, 40px tall at its normal label length, spanning the
320px content column with 8px between peers. A full-width 1px popup-edge divider
separates Sleep from Log out with 16px on either side. The content is 257px tall,
the card 297px. Every command has an opaque neutral fill, 6px corners (square
when rounding is off), and a shared CustomIcon outline at 16px and stroke 1.25.
The glyph lane starts at inset 12; regular 15px leading-aligned labels start at
x 36. Wrapped labels grow the rows without clipping. Hover and press brighten;
keyboard focus draws the shared ring in the frame margin.

The headerless rest card's centred top edge anchors every view. A confirmation
replaces the column with its 18px bold wrapping question, then 8px below it two
equal neutral-filled 40px commands, Cancel and the action's own label. Cancel
is focused first; there is no consequence line. The input mask retains the
rest rectangle, current rectangle and text menu, so the vacated area is inert.
The verb clears the three confirmable triggers at normal size. If a wrapped
question or constrained, scrolled host prevents clearance, both commands refuse
gestures begun within one platform double-click interval, including a release
after it expires. The guard reads `Qt.styleHints.mouseDoubleClickInterval`.
[native-v0.3.1: /usr/lib/qt6/qml/QtQuick/plugins.qmltypes:21955; upstream source: none; V18, read and exercised offscreen]

Lock and Sleep retain full paint while pending and refuse another press. After
200ms they read "Locking…" or "Going to sleep…"; their peers refuse presses
immediately but take Blocked paint and the progressive verb as their reason only
after that delay. Blocked peers remain focusable. A failure line grows the card
downward without moving the commands. Structured helper reasons distinguish a
missing command, timeout, unsupported Sleep, an unreadable capability and an
inhibitor. Unsupported Sleep stays in the failed opening, then is omitted from
subsequent openings (a 249px rest card). Temporary inhibitor blocks are not
learned. Errors clear on dismissal and opening. A confirmed command's failure,
or a Lock/Sleep failure while closed, posts a persistent normal-urgency Harmony
notification through `timeout 2s notify-send`; it never reopens Session.

Session labels, argv, and confirmation prompts come from `ActionCatalogue.js`.
One root controller serializes launches across all openings. The supervisor
rechecks executable availability and suspend capability before launching fixed
argv without a shell. Existing helpers remain the launch boundaries. Launchers
have a ten-second deadline plus one-second kill grace; successful detached
lock windows retain their existing lifetime. An independent timeout
also bounds an owned launcher if its supervisor is killed during reload. Rejected
requests retain the menu and local error; no failed action is replayed. Accepted
confirmations close immediately on admission. Direct actions retain the menu
until successful helper completion; failures stay visible and are logged.
Successful helper exit does not prove that its detached power operation or lock
succeeded, and already-dispatched actions cannot be rolled back by the menu.

The 360px card, with 20px margins and a centred rest placement, inherits the live surface RGB, edge and shadow from bar
popovers (`appearance.popup`). Its surface and button fills stay opaque independently
of popover and shared button opacity. Its one-pixel outer edge defaults to
10% alpha; text remains opaque.
The `harmony-session` Hyprland layer rule supplies blur, dim-around, and fade,
ignoring the transparent full-screen host. Bar popover surfaces are unchanged.

Verification uses offscreen Qt, private IPC runtimes, and fake helpers only.
Live centering, multi-monitor focus, outside-click dismissal, cold service start,
and actual session effects remain manual checks. Do not run real session actions
as automated tests.

Focused keyboard/modality and inert native-focus lifecycle checks:

```sh
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests/tst_Session.qml
(cd tests && env -u WAYLAND_DISPLAY python3 -B -m unittest test_popup_animation.PopupAnimationTests.test_session_focus_waits_for_mapping_and_releases_on_close -v)
```

### Recording indicator

A red recording dot sits in the right padding of each bar. Confirmed DND
and Keep awake add purple and green circles. Active circles retain the original
14×14px canvas and center within the 38px bar, with a 12×12px paint grid inset 1px:
one centered circle, two vertically aligned,
or three in an upward triangle (recording apex, DND lower-left, Keep awake lower-right).
Each circle is 5px, with 2px edge gaps between aligned neighbors. The layout helper
also supports four circles in a 2×2 square; no fourth status is configured.
The default canvas has 7px screen-edge padding, preserving its original center
14px from the edge (11.5px from the single-dot fill, 8px from the three-dot fill),
using existing padding without moving modules or workspaces. Collision handling
can shift paint right: hiding Battery or placing Controls or microphone last gives
a 12px center inset in the fixture; the battery-error fixture keeps 14px. The 2px
minimum canvas margin permits a 9px center inset under tighter collision. Fills remain fully
opaque, with the same separate drop shadow as bar icons and clock; antialiased
edges still blend with the background.
Only recording is interactive; its hit area
extends from 2px after the visible trailing battery percentage to the screen edge,
across the full 38px bar height, including the passive dots and their gaps.
The clock and controls never move when
indicators change. One root-owned observer checks `pgrep -f '^gpu-screen-recorder'` every
second, with a two-second query deadline and a four-second outer watchdog.
The filename marker is not evidence of liveness. Confirmed stopped state hides
the dot even if an earlier stop action failed; that failure remains logged.
A failed read after an active reading retains a 5px ring with a transparent
centre and a 1.5px attention border, named "Recording status unknown" with an
accessible description of "Opens Capture", and logs diagnostics. Unknown state
never stops a recording; click, Space, Return or the accessible press opens
Capture on that bar's screen in Screenshot mode. Record stays blocked there.
A busy capture, pending launch or pending stop blocks the opening, as for Controls.
The clock hides if adjacent groups would overlap it; the recording indicator
keeps its corner position rather than disappearing when the bar gets crowded.

While recording is confirmed active, click, Space, or Enter runs only
`capture-screenrecording --stop-recording`; confirmed idle does nothing. The
existing helper also finalizes video and normalizes audio; that action gets a
five-minute deadline rather than the normal ten-second launcher timeout.

Battery yields only its trailing pointer padding while the recording target is
visible. Its label reservation, icon position, and the row layout stay fixed.
An action-error marker uses its own visible ink boundary plus the same 2px gap.
If Battery is hidden or reordered, the target starts after the rightmost module's
hitbox instead. Configured insets retain the same screen-edge endpoint. DND and
Keep awake have no independent actions.
Colors are opaque muted red `#F07083`, purple `#B28FE8`, and green `#95BE6A`.

Bar buttons expose focus and explicit Return/Enter/Space activation, but the native
bar still inherits `WlrLayershell.keyboardFocus: None`. Offscreen keyboard tests
do not establish a desktop entry route. Popovers separately acquire OnDemand focus
after mapping; no bar focus grab or keyboard-exclusive mode is added. Native bar
focus entry and screen-reader discovery remain unverified. `ModuleButton` consumers
set `accessibleName` to use its shared name/action contract; legacy wrappers that
override `Accessible.name`, or expose a checkable action, retain their existing
accessible action handlers.

Render the service-free right-corner preview with
`python3 -B tests/render_corner_preview.py ~/Pictures/harmony-corner-indicators.png`.

Popovers keep their native hosts stable, with compositor-constrained available
height and smooth interior disclosure animation. Production reserves 8px
transparent shadow clearance around the 360px visible frame (376px native width).
Placement still aligns the frame to its trigger; the input mask excludes shadow
clearance. Frames and item menus use the [Quiet utility](../DESIGN.md) surface
and fine edge, with opaque text and inverse active states. The popover layer
retains `no_anim = true`; its blur threshold is 0.5 so the faint shadow does not
produce a blurred halo.

### Controls and presentation

- Workspaces sit at the left, showing only existing, non-special workspaces on
  that screen, with a 12px section inset. Each button keeps its own 8px
  horizontal label padding. Workspace ownership follows
  that screen's actual Hyprland monitor. IDs 1–10, 11–20, and 21–30 use Waybar's
  一二三四五六七八九〇 labels; other IDs use 余. No empty slots are synthesized.
  Each monitor's current workspace is inverted and bold, including on unfocused
  monitors. Empty workspaces dim; urgent workspaces keep their amber outline and
  append ", needs attention" to their accessible name, after ", current" when selected.
  Click, Space, or Enter activates that workspace. Labels reserve their larger
  normal/bold width, so selection does not move neighboring buttons.
   Selection fades over 80ms by default. Animation and inset settings support
   [live configuration](#live-configuration).

  Slide moves one highlight under stationary labels, inverting only text covered
  by the fill. Each screen follows its confirmed active workspace independently.
  `WorkspaceStrip.animationMode` overrides the shared mode; `animationsEnabled: false`
  overrides all motion. Unknown modes act as `"none"`. Mode changes settle immediately;
   startup has no entrance animation. A zero duration disables motion immediately.
- The centered clock shows 12-hour time with AM/PM only. One root minute clock
  feeds every monitor; its accessible description is the full local date, read by
  assistive technology, with nothing drawn on hover. The clock hides
  if either side group would overlap it rather than shifting off-center.
  Click for the shared calendar popover: locale weekday order, adjacent-month
  dates, month navigation, and Today. Selected dates use a light fill; today
  retains an outline and small marker. Arrow keys move by day/week, Home/End
  by week boundary, Page Up/Down by month (Ctrl for year). Tab visits navigation,
  the selected day, and Today; Escape follows normal popup dismissal. Six week
  rows keep month navigation stable. Reopening selects today. No event service
  or timezone-changing action is attached.
- The 和 **Controls** button leads the right-aligned system group:
  **Controls → Tailscale → Bluetooth → network → microphone → volume → battery**,
  or **Controls → network → microphone → volume → battery** with
  `panel.studyLayout: false`, with 22px between fixed
  optical bounds. The clock stays screen-centered and hides on collision with either
  side group; Controls remains available. Control Center owns DND, idle inhibition,
  and the application tray, plus connectivity with `panel.studyLayout: false`.
  TrayItemIcon keeps its 12px implicit menu size and the existing grid keeps 20px
  art. The tray popover uses the shared 16px `trayArtSize` token. Image requests
  use logical dimensions; Qt applies provider DPR scaling. PreserveAspectFit,
  smooth sampling and mipmaps retain aspect and improve final downscaling.
  The TrayItemIcon source-contract fixture needs `QML_XHR_ALLOW_FILE_READ=1`;
  the per-file runner enables it only for that fixture, never for the panel.
  Inventory updates preserve surviving tray delegates by object identity, even
  when apps share an id. Slots keep first-seen order, append arrivals and close
  departure gaps. The legacy grid remains unfrozen and closes child menus on
  changes. Future tooltip helpers prefer tooltipTitle, then title, id and
  "Unnamed application", and retain app descriptions as literal text.
- With `panel.studyLayout: false`, Controls opens **Quick settings** with
  **Bluetooth** and **Tailscale** split tiles first,
  then **Do not disturb** and **Keep awake**. Connectivity uses proportional
  artwork and 20px icon slots with 40px details targets. Mode tiles use two
  content-sized lines: icon/label, then On, Off or Unknown. Mode presses show the
  latest intent while busy; another press inverts that shown value, not stale
  readback. Unknown alone refuses mode presses. Your changes blend and failures
  blend back; external observations jump. The header and bar share selectable
  font-independent 和 outlines; the DND corner dot stays confirmed, not optimistic.
  Errors appear below only when needed, naming the failed mode request.
   Keep awake shows requested intent while its logind idle-lock acquisition is
   confirmed separately; acquisition failures show an error without rollback.
   It inhibits idle actions that honor logind idle locks, not manual suspend. The mode popups
   are retired. Controls' mode descriptions and tooltips read:
   - Keep awake: "Pauses automatic lock and sleep for apps that honor idle inhibitors. Manual sleep still works."
   - Do not disturb: "Hides notifications except notify-send's, and mutes notification sounds."
   A stopped hypridle shows "hypridle is stopped; lock and sleep won't run" under
   the grid, prefixed with Keep awake, independently of its intent. A failed PipeWire DND metadata
   write while DND reads On shows "Notification sounds not muted" there until a
   successful DND write or an Off/Unknown reading clears it, prefixed with Do not
   disturb, not a second one-shot action error. Both conditions remain visible
   through the rollback layout's existing error labels. Controls supports
  whole-button pointer, keyboard, and accessible activation.
  Connectivity chevrons have independent hover/focus targets and remain enabled
   while the main action is unavailable or pending. They open one adjacent child
   card while Controls stays visible and stationary. Child Escape returns focus
   to its chevron; root dismissal closes both. Parent clicks dismiss the child
   and activate their target normally. Both native hosts keep fixed dimensions;
   only the content frame and input mask grow. Placement flips sides to fit,
   then clamps; tiny screens allow overlap instead of offscreen children.
   Bluetooth main toggles one unambiguous, ready adapter. Tailscale main connects
   or disconnects a confirmed, configured profile. Unavailable main buttons stay
   disabled with an accessible reason; they never fall back to opening details.
   Pending connectivity actions disable repeats and show a fixed-size progress mark; confirmed
   selection stays authoritative. Errors appear below the tiles; routine connection
     transitions stay on the tiles and in details. Tailscale health warnings appear
    below the connection status in details, separately from action errors.
   The default layout has no tiles or child card: Tailscale and Bluetooth open from
  their own bar entries, and the 和 hint omits their summaries.
- Left-click a module to toggle its compact, anchored popover.
- Only legacy Controls (`panel.studyLayout: false`) retains its application-icon
  grid alongside the bar module until 0.6c. Modern Controls has no tray entry,
  divider or grid, regardless of registered apps. The legacy grid hides when empty.
  Seven columns fit the normal 328px content width,
  with 40px-high targets, 20px icons and 8px gaps. First-seen order and distinct
  registrations remain intact, including passive items and 1Password. Missing
  images reserve their art box without substitute artwork;
  accessible names fall back through title, tooltip title, ID, and a neutral name.
  Icons have no hover tooltip. Left-click, Space, Enter, or accessible activation
  activates the app, or opens its menu for menu-only items. Right-click, Menu, and
  Shift+F10 open the app menu in an item-only dropdown inside the existing host.
  Control Center stays visible; app menus neither replace it nor create a native
   child. App menus have no header, including in this retained grid. Long menus
   scroll. Escape closes the app menu first and returns focus to
  its icon, preserving keyboard/pointer modality. Inventory changes, scrolling,
  connectivity navigation and root dismissal close the menu and release its DBus
  handles and input region immediately. The legacy TrayButton remains for fixtures.

The default-on Tray module leads the right group, before Launcher (when enabled)
and 和, under either layout. It is present only while an app is registered;
arrivals and departures leave every other module in place. Its accessible name
is "Tray", with "1 app" or "N apps" as its accessible-only hint. Click or
right-click toggles its popover; hover never opens it, and an open popover adds
no module paint. Pressing 和 switches to Controls with a new entrance. The last
app's departure cancels mapping immediately, including during a retained exit.
App activation closes the popover; menu-only apps keep it open for their menu.
An app's declared NeedsAttention adds a 5px attention-red dot at the glyph ink's
top-right corner and " · 1 needs attention" or " · N need attention" to the hint.
The dot stays while the popover is open and clears when no registered app declares
attention. Slack's Active status with unread notifications does not set it.
`BarAttentionDot` wraps the glyph with a 0.6px inverted alpha-mask halo; the
existing foreground shadow includes the dot without changing layout or input.
The frame's right edge aligns with the module slot's right edge. Its
16px art sits on 24px lit tiles at a 32px right-to-left pitch, with 4px frame
padding: 40×40 for one app, 232×40 for seven, 264×104 for twenty. Its frame uses
the OSD material at 75%, squircle corners of radius 16 at every size and no frame
shadow. Tile contact shadows stay at rest/hover and disappear on press/menu open.
Missing art remains empty over the tile. App artwork is never tinted or moved.

`harmony-menu tray` sends one `tray toggle` request with a two-second deadline
and a one-second kill grace. Only an exact `true` reply exits 0; refusal, a
missing panel, a malformed reply or timeout exits 2, without retry, service
startup or Walker. It accepts no arguments and adds no binding.

```sh
quickshell ipc --path ~/.config/quickshell/panel.qml call -- tray toggle
```

The route first closes an already-open tray popover on any screen. Otherwise it
opens on the focused screen (first-screen fallback), anchored to its loaded
module. Focus and the ring start on cell 1, with its tooltip quiet until focus
moves. Another popover switches directly, replaying the entrance. No apps, a
hidden bar, a missing host/module or a committed/busy capture refuses the open
without closing Session, Capture or Reminder. An admitted open closes those
three surfaces first. Both bar layouts use the same route.

The strip keeps one keyboard stop, Left moving away from the module, Up/Down by
row, Home/End and no wrap. Inventory slots freeze while the pointer uses the grid
or an app menu is open; departures become empty gaps and arrivals wait. The last
departure always empties it. Beyond nine rows, one capped scroll region carries
edge fades and the shared scroll indicator. App menus are headerless, 328px wide,
right-aligned at their cell's row band. Activation hands off; menu-only apps open
their menu instead. Quickshell reports remote activation/menu errors only in its
logs; the cell failure form covers QML exceptions, not remote confirmation.

One tooltip carries the app's literal title/description and any failure line,
clamped to the host column. Hover waits 750ms initially; moving between cells
after it shows is an immediate warm handoff until the pointer leaves the grid.
Keyboard focus shows it without a fade, except focus placed by opening or forced
return, which stays quiet until focus moves. Press/blur/menu opening hide it.
- Popovers inherit the nearest button or section's `popupAlignment` (`"left"`,
  `"center"`, or `"right"`), passed to `PanelPopover.horizontalAlignment`.
  The calendar centers below the centered clock; right-group popovers match the
    clicked button's right edge, including Controls. Future left
  sections can set `popupAlignment: "left"` to match trigger left edges.
  Unannotated consumers default to right alignment. All use a 12px
  gap below the panel and clamp to 8px screen margins. The native width remains
  360px; screens narrower than 376px retain the existing 8px right-margin fallback.
  A popover grows downward when expanded and only slides sideways
  when needed to fit on screen. Positioning uses the module's location, not the
  full bar edge, so the same behavior works as the bar gains more modules.
  Top popups use normal exclusion and a 48px top margin: the unreserved 36px bar
  plus the 12px gap. Waybar's reservation is handled by the compositor. Reserving
  top-bar consumers subtract their explicit reserved height to avoid double-counting.
  The default bottom placement remains
   available for bottom-bar consumers. The transparent native host stretches
   between vertical margins within the compositor's usable area under Normal
   exclusion, accounting for other bars without hardcoded reservation heights.
   Its size stays stable across content changes and menu switches. Only the
   content-sized frame grows, downward for top placement and upward for bottom
   placement; its input mask lets clicks through unused transparent space.
- Right-click an audio icon to mute/unmute the current default input or output.
- The audio button's single-line status ("40% | Device name" for output, the
  device name for input) is its accessible description, read by assistive
  technology; nothing is drawn on hover, and an open menu does not change it.
  Scrolling does not change volume.
- The panel uses **Custom** vector artwork exclusively, including after reloads
  and cold starts. Middle-click cycling and appearance-selection IPC are removed.
  The existing Waybar configuration is independent and unchanged.
  Custom uses vector artwork for every known-state icon,
  including the microphone, mute slash, chevrons, checkmarks, and Ethernet port.
  Audio keeps a fixed speaker body, speaker-only at zero, and a slash when muted. It shows
  one straight bar through 35%, two through 70%, and three above 70%; mute hides
  all bars. Set `thirdWaveEnabled: false` in `SpeakerIcon.qml` to restore two bars.
  Custom uses a 22px filled speaker silhouette with 1.25px source bars and slash.
  Its microphone capsule is filled too; muted silhouettes have transparent
  clearance around the slash. Custom network uses filled Wi-Fi bands with a
  pointed lowest wave and no separate dot, plus an Ethernet silhouette with
  transparent contact slots.
  Custom uses a solid eye with transparent iris, a crescent moon for DND,
   and an outlined Tailscale shield without a connected checkmark. The moon keeps
  the same silhouette in both known states; idle inhibition and DND retain
    their active inverse rows. Tailscale off retains a full-color slash with transparent
  clearance. Unknown readings keep their question marks.
   Disabled idle inhibition uses a closed eyelid. Set `inactiveStyle: "slashed"`
   in `IdleIcon.qml` to restore the crossed-out eye in both bar and popup;
   unrecognized values fall back to the closed eyelid.
   Known On/Off and mute states blend foreground colors and inverse backgrounds
   over a short transition; selection checkmarks fade. State changes take effect
   immediately. Error indicators, unknown states, and artwork silhouettes do not
   wait for animation. Header artwork retains its existing size.
  Battery retains its original 12px-high bar body and proportions. Charging retains
  the charge-level fill and overlays a bolt at the
   terminal, with transparent clearance and a compact angular silhouette based on
   the [approved Android 16 preview](https://www.androidpolice.com/android-new-battery-icon-up-close-look/). The
  numeric percentage remains beside the icon. Unknown battery state keeps the
  outline with a vector question mark.
    Bar hit areas are 28px high. The right-hand system row trials **38px between
    fixed icon centers**, including battery artwork rather than its whole label group.
    Full canvas reservations stay fixed: waves, mute, connectivity and battery
    percentage never move neighbors. Shared `PanelStyle.barIconCenterPitch` controls this
    spacing. Audio reserves 16×16px for microphone artwork and 22×22px for output
    artwork, both in 38px buttons.
   Its centered inverse square uses available button space (normally 28×28px),
   stays within the hit area, and does not contribute to layout bounds.
    Battery includes a fixed 6px canvas-to-label gap and reserves `100%`. Smaller states can
     have larger visible-ink gaps. The corner cluster keeps at least 4px clearance from
    trailing artwork, even with hidden dots or a trailing muted audio button.
    [Measured before/after gaps and rollback](STYLE.md#center-pitch-trial-measurements-and-rollback)
    document the state-dependent raster differences.
- `AudioIcon.qml` uses Custom artwork by default. Low-level reference glyph
  renderers and their assets remain available to existing consumers and tests;
  production has no selectable profile or persisted appearance preference.
   `AudioButtonView.qml` is the service-free bar presentation used by `AudioButton`;
   it and `ModuleButton` normalize component-owned `layoutBounds` through shared
   `components/BarIconSlot.qml`. See [bar envelope rules](STYLE.md#stable-bar-envelopes).
  `GlyphIcon.qml` uses native rendering and optical alignment;
   `SpeakerIcon.qml` draws the Custom speaker.
   Inverse states retain solid foreground colors, not
   transparent cutouts.
   Bar foreground icons and text inherit Waybar's black 40% shadow, offset 1px
   downward with an approximately 2px blur. Inverse states disable it. Button
   backgrounds, popup/header content, and third-party tray images have no added
    shadow. Controls carries a 5px attention dot at the top-right of its 23 by 14
    ink box while the notification backend is ready and its missed count is positive.
    The shared BarAttentionDot supplies the 0.6px alpha-mask halo; the existing
    foreground shadow includes the dot. Only accessible text carries the count,
    as " · N missed notifications". Layout, hit area and 38px pitch are unchanged.
    DND and Keep awake each show a separate
    purple or green circle in the screen's right padding when confirmed on; unknown
    states do not activate them. They cluster with the recording indicator.
- The bar owns one shared `PanelPopover` surface. Clicking another module switches its
  content and anchor directly; clicking the same module closes it. A shared
   Hyprland focus grab admits bars, root, and connectivity child and dismisses the
    group on outside clicks.
    Root and child map without keyboard interactivity, then enable OnDemand after
    the first submitted frame. This avoids Hyprland 0.56.2's unconditional pointer
    focus on interactive layer mapping. Two synchronous focus-grab commits select
    the requested popup alone, then restore the whole group and bars, preserving
    keyboard focus while re-hit-testing the stationary pointer. Child Escape also
    restores the parent's native keyboard focus. This depends on Quickshell 0.3.1's
    synchronous grab commits and Hyprland's focus-grab behavior; offscreen tests
    cover lifecycle, not compositor routing or protocol timing.
- Popups are 360px wide with 16px headings, 15px controls, and 13px secondary text.
  Menu content is 328px wide.
  Menus use related detailed, compact-status, and purpose-specific families from the
  [shared controls guide](../components/STYLE.md), not one Network or Audio scaffold.
  The legacy row composition retains system-font labels, Dank Mono technical values,
  one 16px frame inset, natural-height
   header with a fixed 40px icon slot, proportional 40px artwork, primary title/value
   and secondary status separated by 4px, 12px groups, and quiet full-width 36px minimum actions.
   Actions have 12px internal horizontal padding; icon-free headers and properties
   share those text edges (16px frame + 12px inner inset). Icon-bearing headers
   start their slot at the 16px frame inset, followed by a 4px text gap; right
   padding stays 12px.
   Legacy compact disclosures use content-width, transparent controls with 13px text,
   24px minimum height and 4px vertical padding. Section gaps remain 12px.
    Their interiors reveal over 180ms (InOutCubic). Collapsed
   controls stay instantiated but leave the keyboard/pointer interaction chain.
   Collapse returns interior focus to its trigger and leaves outside focus alone.
  Its property list shares right-aligned value columns, wraps long values, and stacks
  below 240px content width. Battery leads with percentage/state and actual
  power-profile checkmarks; collapsed Details shows read-only power, ETA, and
   capacity. Bluetooth attaches status to each device row; Tailscale tailnet/address
   details remain selectable property rows.
   Details, header values, warnings, and errors support mouse selection and
   keyboard copy. Their styled Copy/Select all context menu is an item inside the
   existing host, including its input mask, rather than a separate native window.
   Escape closes it first. Unrecognized battery details remain intact paragraphs. Audio
   device selection and Applications start closed; Mixer is directly accessible.
  Menus reset focus to the root. Quiet hover/press brightens text; keyboard focus
  adds a faint fill, without persistent mouse-focus chrome. Application sliders retain their
  existing row heights and reserve a scrollbar gutter only for longer lists.
   [Shared controls](../components/STYLE.md) defines the reusable API, typography,
    padding and button rules. Mute controls have an 8–13px button-to-track gap and
    transparent resting backgrounds; hover, keyboard focus, accessible mute state,
    and the muted icon remain visible.
   Oversized content
   scrolls within the available popup surface rather than extending off-screen.
  Outer padding remains 16px at both scroll endpoints; scrollbar gutters keep
  edge-aligned labels unobstructed.
- The popover shows a labelled device selector, mute button, 0-100% volume slider, and
  percentage. The percentage sits in a column as wide as "100%", starting where
  the slider ends, so the slider's end does not move as the value gains or loses
  a digit. "Output device" or "Input device" sits 4px above its field; the volume
  row starts a new group 16px below it. Device choices are collapsed each time
  it opens; click the field to open a floating dropdown in the same stable native host. The dropdown
  does not resize the base frame, flips above its trigger when needed, and scrolls
  within available space. Its input region joins the frame's region. Choosing a
  device closes it and returns focus to the field; checkmarks continue to follow
  confirmed service readback. A pending switch retains the old value and shows
  static dots in the caret slot after 200ms. Shared selector keys do not wrap;
  Space chooses on release, and Home/End reach the ends.
- Escape closes an open dropdown first, then the main popover. Clicking outside
  an owned dropdown closes that layer only; at the root, outside the main popup
  dismisses the main popup. Slider keyboard controls and
  Tab navigation use standard Qt controls.
- Mute is the native no-confirmation case, like Battery's power mode and Keep
  awake. Each press writes the inverse of the API value once; popup and bar
  show the same setter echo, with no pending value, readback deadline, queue or
  replay. A setter that leaves the value unchanged reports "Mute was not
  confirmed." or "Unmute was not confirmed." and logs the device and intent.
  A later server disagreement is an external flip, not a request failure.
  The glyph swaps immediately and button paint stays unchanged. Your press
  blends the track's fill and thumb on the 120ms state token; other flips jump.
  Mute keys retain their existing OSD readback: its handoff marks a flip yours
  only when it arrives before the native observation. A late mark moves nothing
  twice. This does not change the OSD's admission, timing or presentation.
- **Applications** and **Dictation** use the shared disclosure form. Applications
  reveals unboxed per-application streams; **Mixer** is in the header's
  "More actions" menu and closes the popup before launch.
  Playback streams appear under volume, recording streams under microphone.
  Multiple streams remain independently controllable; long lists scroll.
  The section starts collapsed. Application-to-device routing remains deferred.
- Slider style is controlled by the single `sliderStyle` property near the top
  of `AudioMenu.qml`: `"rounded"` is the default, sharing the switch's 18×14px light
  thumb and neutral colors on a 4px track. The independent continuous-control
  corner role keeps its current square shape. `"square"` retains a 12px square thumb
  and 4px track; `"filled"` retains a 12px track without a separate thumb. All preserve the
  same hit area, keyboard controls, range, and audio behavior.
- With PipeWire not ready or no device listed, the header says "Unavailable"
  once; the field, volume and Applications hide, while Mixer stays and Dictation
  follows its own controller. With devices listed but no usable default, the
  field stays, reading "None" for no default or "Unknown" for one not ready;
  the volume row hides without a repeated header status.
- The mute button is named "Mute" and exposes its pressed state, not a second
  "Unmute" label or checked state. Its ink aligns with the content edge.
- Device failures sit under the field, mute failures under the volume row,
  stream failures under Applications' rows, and Mixer failures under the header
  on the next opening. Each channel clears only on its own next request.
  The bar's accessible description still reads the first device, mute or Mixer
  error. Device checkmarks follow the actual default, not a requested preference.
  A switch still unconfirmed after two seconds reports an error.

Microphone shows a 2px Quiet input-level line inside the unchanged volume row,
2px below the thumb. It captures only while that screen owns the open microphone
popup, with an available unmuted source, and stops as closing begins. Before a
peak vector arrives, or while muted/unavailable, the line stays hidden; values
jump without animation. The meter's own stream is excluded from Applications.
Input level is an accessible Indicator, never announced.

`InputLevelMonitor.qml` wraps `PwNodePeakMonitor` with `node`, `enabled`, `peak`
and `peaks`. A non-empty `peaksChanged` publication makes its level known; this
means a vector was published, not a capture acknowledgement (paused streams can
publish synthesized zeros). Disabling or changing node clears known state and
level. Mapping is `clamp(1 + log10(peak), 0, 1)`, equivalent to a -60..0 dBFS
range for the volume-compensated cube-root peak, not linear amplitude.
[native-v0.3.1: /usr/lib/qt6/qml/Quickshell/Services/Pipewire/quickshell-service-pipewire.qmltypes:517-575;
src/services/pipewire/peak.cpp:184-196,313-320,365-407; owner check V-m5]
Real stream names, capture cleanup, CPU cost and Bluetooth profile behavior
remain owner checks. A profile switch would require a Bluetooth-source exclusion
in a follow-up, not an unverified claim of compatibility.

The installed `omarchy-launch-audio` alias forwards arguments through `launch-audio`.
A fresh microphone Mixer opens wiremix on Recording; output opens its default
view. If wiremix is already open, the existing focus helper keeps its current tab.

## Live configuration

Edit `${XDG_CONFIG_HOME:-$HOME/.config}/harmony-panel/settings.json`
(normally `~/.config/harmony-panel/settings.json`):

```json
{
  "panel": {
    "edgeInset": 12,
    "studyLayout": true,
    "launcherButton": false
  },
  "workspaces": {
    "animation": "fade",
    "durationMs": 80
  },
  "dictation": {
    "enabled": false
  },
  "network": {
    "captivePortalCheck": false
  },
  "appearance": {
    "roundedCorners": true,
    "heavy": false,
    "trayGlyph": "layers",
    "trayBacking": "tile",
    "notificationDismissAnimation": "slide",
    "notificationGrouping": true,
    "calendarMonthFadeTogether": true,
    "popup": {
      "text": {"foreground": "#D1D4D1", "secondary": "#B0B4AE"},
      "accent": {"enabled": true, "color": "#B77E64", "foreground": "#1C1917"}
    }
  }
}
```

`animation` accepts `fade`, `slide`, or `none`; `durationMs` is an integer
from 0 to 1000 (0 disables motion). `panel.edgeInset` is an integer from 0 to 256
logical pixels, shared by the left workspace and right controls/tray groups.
The background and native host remain edge-to-edge; the clock remains screen-centered,
and popups follow their buttons without an additional inset. Omitted fields use
the defaults shown above, so `{}` resets all options to defaults.

`panel.launcherButton` is a live boolean, default `false`. When enabled, a
magnifier named "Launcher" sits before 和 and after Tray (when present) at the
38px pitch and runs `harmony-launcher`, the same command as Super+Space.
Existing modules keep their positions. Non-boolean values reject the document.
Write the key only after this version loads; older versions reject it as unknown.

`appearance.trayGlyph` accepts `"layers"` (default) or `"circle"`, case-sensitive.
Other values reject the whole document with
`$.appearance.trayGlyph: expected layers or circle`, retaining the last valid
snapshot. A valid save swaps the glyph immediately, without reopening the popup.
Heavy and fixture-only font profiles provide both forms. Write the key only
after this version loads, and remove it before rollback to an older parser.

`appearance.trayBacking` accepts `"tile"` (default) or `"well"`, case-sensitive.
Other values reject the whole document with
`$.appearance.trayBacking: expected tile or well`, retaining the last valid
snapshot. The backing changes paint only: tile and well share cell bounds, art,
attention dots, focus and actions. The well uses an opaque material with one
station per cell; switching to it unloads tile paint and its contact shadow.
The bar module binds the strip's `backing` live, falling back to tile without a
settings service. Write the key only after this version loads. Before rolling back
to a version that lacks the key, remove it from settings.json too.

`appearance.notificationDismissAnimation` accepts `"slide"` (default) or `"fade"`.
It controls manual notification dismissal; timeouts always slide right over
200ms. The fade option keeps the 100ms fade, including the existing directional
finish after a swipe. A valid save changes subsequent exits without a restart;
an exit already running keeps its selected mode. Unknown values reject the
whole document. Add this key only after loading this version, and remove it
before rolling back to an older parser. Leaving it out selects slide.

`appearance.notificationGrouping` accepts a boolean, default `true`. Set it to
`false` to restore the flat history list without changing live popups or expiry
retention. A valid save switches the open list in place; remove this key before
rolling back to a settings parser that predates it.

`appearance.calendarMonthFadeTogether` accepts a boolean, default `true`. It
compares a combined month-grid/agenda fade with an opaque agenda (`false`). It
applies live and settles any current transition. Add it only after loading this
version, and remove it before rolling back to a parser that predates the key.

`network.captivePortalCheck` accepts a boolean, default `false`. Off sends no
probe traffic. Only add the key after loading this version; remove it before
rolling back to a parser that predates it. Invalid values or other keys under
`network` reject the entire document, retaining the last valid snapshot.
Keep it off until owner verification V42 of interface binding, per-link DNS and
the endpoint response. See [the probe contract](#captive-portal-probe).

`interaction.focusFollowsPointer` accepts a boolean, default `false` (legacy
focus grabs and outside-click dismissal). With `true`, real pointer movement
transfers keyboard focus between panel controls without activating them. Keyboard
openings hold initial focus until pointer movement yields ownership to the
compositor; leaving keeps the open UI visible. Actual outside presses dismiss
through the shared compositor observer described below. Presses/drags and owned dropdowns
suspend retargeting. The separate search-modal launcher is unchanged. This is
opt-in pending owner verification of native handoff/reentry; offscreen fixtures
do not prove compositor behavior. Remove the key before rolling back to an older
settings parser.

### Outside presses with pointer-following focus

Hyprland 0.56.2's Lua config must load the staged helper once, after its ordinary
bindings (replace the path if this configuration is installed elsewhere):

```lua
dofile(os.getenv("HOME") .. "/.config/quickshell/harmony-panel/hyprland/outside_press.lua")
```

After installing the helper and QML, the owner reloads Hyprland with
`hyprctl reload` and checks `hyprctl configerrors`. Nothing loads the helper or
reloads the compositor automatically. Without it, an open pointer-following
surface logs a missing registration acknowledgment; it does not silently switch
back to a permanent native grab.

The helper observes ordinary left/right/middle presses non-consumingly, without
subprocesses, wheel/release bindings, input replay or overriding inhibitors and
modifier-assisted window movement. Each popup group registers its actual input
rectangles and nested menu, not its native host's often full-screen bounds.
Compositor acknowledgments fence openings and module switches; layout revisions
reject presses for retired menus and windows. A press outside an owned menu
closes that menu only, with its existing focus return. Bars retain their explicit
same-button close/module-switch behavior. Ordinary panel popups cover history
without dismissing it, including while cross-process shell context is in flight.
Unknown native identity keeps a surface open rather than guessing.

Keyboard openings wait for the current observer acknowledgment before acquiring
the initial native grab. A menu/layout revision releases that grab while its
observer registration is unarmed. Once armed, an outside bootstrap press dismisses,
but can be dismissal-only like legacy behavior; no click is replayed. After pointer
handoff the observer does not grab or intercept input. Native delivery, focus
reentry, screen transforms and stacking still require owner verification; offline
tests prove classification and ordering, not physical click-through.

`panel.studyLayout` is a live boolean, default `true`: the study's Controls and the
seven-module bar ([desktop-study layout](#desktop-study-layout)). `false` brings
back the legacy Controls and the five-module bar until a later commit retires the
key. On each valid save that changes it, every screen dismisses its open popover,
then swaps the Controls menu and the Tailscale and Bluetooth modules, and the
shell logs one `harmony-panel: layout studyLayout=<value>` info line. A
non-boolean value rejects the document (`$.panel.studyLayout: expected boolean`)
and keeps the previous valid snapshot; before any valid document the study shows.

`appearance.heavy` is a live boolean, default `false`, current trial `true`.
True selects Dela Gothic One and the approved solid-cutout native icon family
across bar, headers, Controls and audio OSD. False restores Mochiy Pop One and
the existing icon profile. Both use the same full vector outline, without runtime
font loading. Bar ink is 14px high (`PanelStyle.barHarmonyInkHeight`) inside the
retained fixed 23×18px canvas, matching adjacent icon silhouettes;
the production button stays 38×28px and neighbor centers do not move. The header
uniformly fits either outline inside its existing 40×40px box (Dela is wider, so
its header ink is shorter). Attribution and original OFL licenses live in
`assets/symbols/`. Invalid values reject the document and retain the previous
valid snapshot; omitting the field restores the lightweight family.
Legacy `harmonySymbol` input remains accepted: `"dela"` maps to heavy true,
`"mochiy"` to false, only when `heavy` is absent. Snapshots expose only `heavy`.
Heavy covers speaker/microphone, Ethernet/Wi-Fi, Bluetooth, Tailscale, battery
and power profiles, DND, idle, unknown and audio-error artwork. Battery level
remains continuous; charging/hold and connectivity follow existing observations.
Ripple and heavy Wi-Fi draw unlit bands as transparent 0.75 inset outlines in
the same ink as lit bands, including all three when disconnected. Ripple unknown
artwork shares CustomIcon's question mark; the battery scales it 0.72 inside its
body. Font profiles and audio's error exclamation mark stay unchanged. V43's
CurveRenderer checks at 1.33 and 2 remain owner-only; no fallback is selected.
Balanced stays text-only. Heavy uses the approved closed lid for inactive idle;
the optional slashed-eye customization returns with heavy false. Application
tray images, corner dots, percentage/clock text and ancillary navigation/session
icons retain their existing artwork. Corners, blur and OSD opacity stay independent.
`assets/icons/IconStyle.qml` is service-free; only the shell binds the settings
snapshot. `HeavyArtwork.js` contains the approved hand-authored contours.
Heavy charging/hold keeps the original terminal cutout and badges; its lower
rail extends 2px to match the upper rail. The 266-case `tst_HeavyFamily.qml`
gate covers state mapping, profile override, continuous level, live rollback,
OSD invariants and cutout pixels at 1×/2×/4× on a colored background.

Synthetic installed-component comparison (both bar and header, normal/inverse):

```sh
python3 -B tests/render_popup_preview.py --panel symbols ~/Pictures/harmony-symbol-study/installed-symbols.png
python3 -B tests/render_popup_preview.py --panel heavy ~/Pictures/harmony-heavy-states.png
```

`appearance.roundedCorners` accepts a boolean, default `true`. The current local
settings file enables it. Edit only `appearance.roundedCorners` to switch between
square containers and 8px outer surfaces with 4px tiles, filled commands, and
selectors. Save to apply live, without restarting. This includes Session,
popup frames, dropdowns, and Controls tiles (including the legacy tray grid). Compact detail commands use
14px pill corners when enabled. Rounded slider appearance retains 18×14px pill
thumbs independently of container rounding; switches and other slider appearances
keep their independent square geometry. OSD and launcher remain independent. Dimensions,
spacing, values, and hit targets do not change. Icon/artwork contours and semantic
status/event dots keep their shapes. Other applications and dmenu are independent.
Quiet hover/press brightens text and icons without a background; keyboard focus
adds a faint 3% foreground fill with crisp edges. Experimental blur
can be enabled through `PanelStyle.js` independently of radius; OSD opacity stays
independent at 75%.

`appearance.popup` supports these optional groups. Colors must be opaque
`#RRGGBB` strings; opacity must be a number from 0 to 1. Each omitted field
uses its default, rather than retaining its previous override:

| Group | Color fields and defaults | Opacity |
| --- | --- | --- |
| `surface` | `color`: existing `#1c1917` base lightened 1.18× | 0.60 |
| `list` | `color`: `#2A2725` | 0.60 |
| `button` | `normal`: `#34312E`, neutral `hover`: `#3E3B37`, neutral `focus`: `#413D39`, `pressed`: `#48443F`, `disabled`: `#2A2725`, `priority`: `#5F5953`, `priorityHover`: `#69635C`, `priorityPressed`: `#746D66` | 1 |
| `text` | `foreground`: `#D1D4D1`, `secondary`: `#B0B4AE`, `disabled`: `#888F94`, `error`: `#DE6E7C` | none |
| `accent` | `color`: `#B77E64`, `foreground`: `#1C1917`; `enabled`: boolean, default `true` | — |
| `edge` | `color`: `#b4bdc3` | 0.10 |
| `shadow` | `color`: `#000000` | 0.10 |
| `attention` | `color`: `#F07083` | none |

Priority is a command emphasis role, distinct from On with accent enabled or
disabled. Its values are provisional until the palette pass. Attention marks
subjects that need you; the separate error ink remains `text.error`, `#DE6E7C`.
The neutral focus ring is independent of this theme contract: 2px at offset 2,
rgba(238, 241, 238, 0.78). Consumers adopt these roles in their own commits.

The popup palette updates existing surfaces, detail lists, filled interaction colors,
and session frames/actions in place. Filled buttons default to opaque fills with a fine
1px edge (8% white premixed over the fill); keyboard focus retains at least 80% fill.
Quiet compact/grouped rows use bright foreground pointer feedback and a faint
3% foreground keyboard fill without an edge. Inverse selections, other focus cues, fonts,
geometry, and motion retain their existing rules. Session buttons omit the edge;
SessionActionRow's `fillOpacity: 1` takes precedence over the palette's button opacity.

Shared popup text, quiet feedback, and explicit mode helpers use these live semantic
roles. With accent disabled, active modes retain distinct neutral inverse emphasis.
With accent enabled, opted-in active modes use the accent color and its foreground.
Bar artwork/colors, other semantic dots, and independent OSD/launcher materials
are not theme-role targets. The attention red is the one semantic-dot hue a
theme can change, through `appearance.popup.attention.color`. Existing surface
opacity and Session's opaque surface remain unchanged.
Defaults use the installed Zenbones palette, without parsing its theme file at runtime.

A theme engine may generate this JSON contract and atomically replace the settings
file (temporary sibling file, then rename), preserving unrelated options it owns.
The existing watcher applies the validated snapshot; no second daemon, engine hook,
or automatic integration with an unspecified theme engine is provided.

One root-owned FileView watches this external data file and debounces saves for
50ms. Valid changes update the Harmony symbol, corners, the popup palette, both panel edges and existing workspace strips on every monitor, including
in-progress motion, without recreating the shell, services, controllers, or
popover hosts. Keep this file outside the Quickshell configuration directory:
QML edits use Quickshell's ordinary code reload; JavaScript dependency changes
are not a reliable live-styling trigger. Use this JSON file for palette and corner tuning.

The whole document must validate before any option changes. Unknown keys, invalid
JSON, wrong types, and out-of-range values reject the entire update. Missing or
invalid startup data uses defaults; later errors or deletion retain the last valid
snapshot. Logs report the path, field, and error without dumping input. Fixing the
file clears the error; atomic-save editors and deletion/recreation are supported.
The panel never writes settings. There is no settings UI or preferences IPC yet.

Service-free theme gates (no desktop actions or native windows):

```sh
env -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input components/tests/tst_ThemeRoles.qml
env -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests/tst_ThemeSettings.qml
python3 -B -m unittest discover -s tests -p test_theme_settings.py -v
```

## Reviewed popup components

Network, Audio, and Battery share `PopupTitle` and `PopupCommand` from
`../components`; Controls uses the reviewed title with its own two-column tiles.
Network's observed-state switch uses shared `PopupSwitch`; its selectable details
use `PropertyRow`. Network files are thin domain wrappers, not styling
copies. Tune `popupCommand*`, `popupSection*`, `space*`, `popupTitle*`,
`popupThumb*`, `popupTrack*`, and `popupCornerScale` in `components/PanelStyle.js`. Colors still update through
the live `PopupStyle` palette. Other panels migrate individually; bar and OSD
metrics remain independent.

The approved `~/Pictures/harmony-layout-study/` sheets define related detailed,
compact-status, and purpose-specific families. Accepted corrections are tighter
footer padding with a 40px minimum click target, no redundant Connected line below
Wi-Fi SSID, and Unknown instead of Last observed Network details after failed reads.
The study remains a historical proposal; current policy lives here and in `STYLE.md`.
`PopupNavigation` extends `PopupCommand` with the normal Button API (`text`,
`clicked()`, `enabled`, `font`), `label`, `cornerScale`, `animationsEnabled`, and
`separator: bool` defaulting to `true`. It supplies a quiet terminal handoff with a
tight inset divider, leading label and trailing chevron. Exact geometry belongs in
`PanelStyle.js`, not inferred measurements from the sheets. Local commands remain
attached to their subject. DND and Keep awake have no separate popups; their
descriptions and degraded-state feedback live in Controls. Battery and Controls layouts, Session confirmation,
Calendar, Reminder and application-owned Tray semantics remain intact, without
invented navigation. Backend ownership, request/lease/identity checks, cancellation,
confirmation and diagnostic logs are unchanged.

Decisions: `~/Developer/memory/decisions/20261006-use-related-harmony-popover-layout-families.md`
and `20261006-show-unknown-for-failed-harmony-network-observations.md`.
Synthetic gates and native-scale previews precede user-run desktop verification of
focus, scrolling, input masks, scaling and compositor appearance. Hardware effects
and external handoffs also require user verification; visual approval proves neither.

Ordinary commands are 40px minimum with 12px horizontal/6px vertical insets. Network has
24px between connection and task groups; switches retain 44px hit targets. Audio
keeps the device selector and volume on one flat surface without a redundant
subheading or card. Applications is a local quiet disclosure above unboxed stream
controls; Mixer is quiet terminal navigation, accessible without opening Applications.
The existing device dropdown, observed selection,
mute/volume requests, and stream-slider identity remain intact. Percentages use
the system font. No actual audio operation is part of verification.

```sh
bash tests/check_audio_panel.sh
python3 -B tests/render_popup_preview.py --panel audio ~/Pictures/harmony-audio-preview.png
python3 -B tests/render_popup_preview.py --panel controls ~/Pictures/harmony-control-shapes.png
```

Previews use synthetic data and the current palette, and refuse existing output
paths. Review output, microphone/mute, applications, and local failure feedback.
Native focus, compositor appearance, device selection, and audio hardware remain
user-run checks. Load changes yourself with `systemctl --user restart harmony-panel.service`.

Battery uses a status-led shared header: percentage/state is the subject and an
available estimate sits inline when it fits, otherwise at the title-text edge
on a second line. Unknown state reads Battery / Unknown with the icon's question
mark, never an empty zero-level case. Power mode is a Quiet label above the shared
filled selector, showing the API value with no pending state or invented readback.
Header-to-body spacing is the 16px group role. There is no Details disclosure.
The preview uses OpenGL RHI so the charging artwork's shader mask renders.

```sh
bash tests/check_battery_panel.sh
python3 -B tests/render_popup_preview.py --panel battery ~/Pictures/harmony-battery-preview.png
```

Controls keeps the two-column mode layout, then Capture/Record, one divider and
the entry row: Quiet Set reminder leading and the Session icon trailing. Each
has its own Tab stop after Record, Set reminder before Session; both announce a
dialog. Set reminder uses the catalogue label with no tooltip or chevron, its
text on the content edge and hover feedback outdented 12. Either entry closes
Controls on that frame and opens its surface on Controls' screen. Session keeps
its position. While the notification backend is ready, a quiet Notifications bell
sits before Session, with its own Tab stop and "N missed" accessible description
(including "0 missed" for an empty count). Its 5px attention dot and 0.6px halo
reuse BarAttentionDot. The shared CustomIcon bell uses revisions.html's two 24-box
paths with an absolute 1.5px stroke. Activation calls the same history-surface
toggle as `notifications history`, closes Controls and opens the list on Controls'
screen, preserving keyboard/pointer modality. IPC without a screen keeps its
focused-screen fallback. Neither entry derives counts from transient cards.
Tray inventory never changes its rest height or Tab path;
the tray opens from its own bar module. Legacy connectivity details inherit the
main segment's active/inactive fill and foreground, including pending/unavailable
base styling, while pointer feedback and actions remain independent. Controls
uses 8px corners and 4px tile corners; only legacy Controls has the 18px title
and 40px 和 artwork.
Its mode tiles stay live during pending writes, display On/Off/Unknown under their
icon/label row, and keep only the latest queued intent. A second press can retarget
an ongoing blend; background observation changes never animate as your press.

Controls shows "Recording", not elapsed time, with Stop only while recording is
confirmed active. Unknown recording state blocks Record with its reason in the
accessible name and one "Recording status unknown" line; Capture remains available
unless recording/capture work or a launch is already pending. Controls and the
shell capture entry point share the same admission rules, including IPC/strip
callers. Mode feedback spans the grid, prefixed by its mode name, with failures
in error ink. Capture and Record use the strip's shared screenshot-corner and
record-ring paths, with a fixed 1.5px stroke at their 16px command size.

```sh
bash tests/check_controls_panel.sh
python3 -B tests/render_popup_preview.py --panel controls-menu ~/Pictures/harmony-controls-preview.png
```

The full Controls preview uses OpenGL RHI for masked VPN artwork. The existing
`--panel controls` option remains the slider/switch shape comparison.

Bluetooth uses plain connected/saved device rows with compact Direct Connect/Disconnect
and a floating row `⋮` for Trust/Remove trust and Forget device. Trust runs in
the menu; Forget opens an inline confirmation with focused Quiet Cancel and
compact filled Forget. Pills reserve the widest pending label, refuse peer
writes immediately and show pending verbs and Blocked ink after the pending delay.
Failures use the row's name-column line without moving identity or its pill.
Regrouping after Connect/Disconnect guards the second pointer click for the
platform double-click interval. Pair device is Quiet beside the Heading-style
Devices label; Saved devices is one Heading-style disclosure. A current, empty
adapter shows No paired devices, without a count or Saved section.
Pair device opens a navigator sub-view with Back and Bluetooth settings, without
a power switch. Nearby devices heads one capped 352px region. Refresh reserves
Searching… and refuses presses while discovery runs; leaving ends Harmony's
search. Named rows sort case-insensitively before unnamed rows, with addresses
breaking ties. The list is one Tab stop; arrows move between rows without wrap,
and Enter or Space runs its lone Pair command. Arrivals and reorders wait while
the pointer is in the rows plus 16px or a prompt is open. A confirmed pair and
connect returns to Devices; a partial success holds its row until Back.
Bluetooth settings is quiet
terminal navigation, superseding the right-aligned Pair/Advanced stack. Confirmed
Off retains only header/power/settings; Unknown is distinct. On restores rows
without scanning. The header and connected readings use the controller while
current, then the independent Bluetooth observer. Controller rows never remain
visible after that source is lost. A starting controller shows a "?" switch and
keeps Pair device navigation available when the observer has a current adapter.
An absent daemon reads Not running; a current empty adapter inventory says
No Bluetooth adapter once, with no switch. Software and hardware blocks show
Blocked with an unavailable Off switch and their distinct recovery command or
line. Native controls disabled by configuration keep observer readings and
Open Bluetooth settings, without an unavailable explanation.
Labels have no trailing ellipses. Pair device opens discovery
with local pairing prompts; Bluetooth settings stays visible and hands off to the
existing external controls after ownership cleanup.
Settings launch failures appear under the header on the next opening, chosen
from CommandRunner's typed start/exit failure and cleared by the next attempt.
Tailscale uses the shared header with status/dot and the client switch on the ink
edge. Account is a filled selector in the main body; Exit node is a labelled
filled field beside its routing toggle. Connection details holds individually
labelled selectable IPv4/IPv6 addresses, without an extra Copy button.
Preferences reveals secondary
preferences without nested expanding lists. Both use the shared title, corner, and
focus treatments; radio/VPN writes still follow confirmed backend state.

```sh
bash tests/check_bluetooth_panel.sh
python3 -B tests/render_popup_preview.py --panel bluetooth ~/Pictures/harmony-bluetooth-preview.png
bash tests/check_vpn_panel.sh
python3 -B tests/render_popup_preview.py --panel vpn ~/Pictures/harmony-vpn-preview.png
```

These previews also use OpenGL RHI for masked status artwork. All fixtures are
synthetic; pairing, routing, and native compositor checks remain user-run.

## Battery and network

Battery uses Quickshell's native UPower service. It shows percentage, charging or
discharging state, and reported power/ETA. Unknown readings remain unknown; a
confirmed absent battery hides the module. Discharging warnings begin at 25%,
critical at 15%. A neutral upright terminal plug badge means confirmed charge hold: available
battery data, native AC (`onBattery === false`), and a separate kernel snapshot
with an online, non-discharging external supply and every present system battery
explicitly `Not charging`. Native state must be `PendingCharge` or `FullyCharged`:
UPower 1.91.4 promotes Linux `Not charging` near full, including the observed
100% case. Native full alone never implies hold. The `holding` projection feeds
both bar and header, with `Plugged (Hold)` status text;
`plugged` still means generic external power. Native percentage, state, rate,
capacity, and ETA remain authoritative. Custom keeps the normal battery outline
and actual level fill during hold, with a purpose-drawn 5×9px plug and the same
transparent 0.6px halo used for charging. Charging and hold badges are mutually
exclusive. The reference Waybar profile keeps its established hold glyph and
normal level glyphs for other states. The unused standalone `PlugIcon.qml` is retained.

`BatteryKernelState.qml` discovers supplies without BAT0/AC assumptions and reads
their `uevent` files asynchronously with Quickshell FileView. These contain the
kernel `status` and `online` attributes. Device-scoped peripherals and absent
batteries are excluded. One root-owned reader polls every five seconds, serializes
discovery and reads, limits inventory to 64 supplies, and invalidates hold after
a three-second cycle deadline. Discovery uses existing `find` and `timeout`
(two seconds plus one-second kill grace), without a persistent helper or daemon.
Changes can take one poll plus the read deadline to invalidate a previous hold.
FileView cannot interrupt a blocked kernel read; after a deadline no further reads
start until that read completes, and late data is discarded. Disabling clears hold;
destruction cancels/disowns outstanding reads and terminates discovery. Errors clear hold and log deduplicated
diagnostics, without a UI error or a fallback from full to plug. Native charging,
discharging, and unknown readings veto an independently stale kernel hold.

Waybar's Linux code (`src/modules/battery.cpp`, `getInfos`) also promotes
`Discharging` on an online, non-discharging adapter to `Plugged`; its aggregate
status prioritizes charging, then discharging, then not charging over full/unknown.
Harmony deliberately requires explicit `Not charging` from every system battery,
instead of inferring hold from discharging on AC or mixed battery states. No battery
maintenance or power-setting operation is involved. Decision:
`~/Developer/memory/decisions/20260930-harmony-kernel-charge-hold.md`.

Filesystem fixtures exercise the actual FileView/Process reader offscreen:

```sh
python3 -B -m unittest discover -s tests -p test_battery_kernel_native.py -v
```

The Custom profile retains its continuous level fill.
Only the interior fill carries warning/critical color, or Zenbones green while
charging; outline, terminal bolt and percentage retain the neutral foreground.
Render the service-free indicator preview with
`python3 -B tests/render_status_preview.py ~/Pictures/harmony-status-indicators.png`.
For production-row and bar/header variants at synthetic 0/50/100% hold, charging,
full without hold, and unknown, use
`python3 -B tests/render_battery_preview.py ~/Pictures/harmony-battery-badges.png`.
The renderer refuses to overwrite an existing image. Focused offline verification:

```sh
for test in Battery BatteryIcon BatteryButton BatteryMenu; do
  QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests/tst_${test}.qml
done
env -u WAYLAND_DISPLAY python3 -B -m unittest discover -s tests -p test_bar_spacing.py -v
```

Fixtures verify both profiles, kernel-confirmed mapping, level fill, neutral badge
color, exact rendered badge/halo bounds, transparent clearance, fixed slot widths,
38px pitch, 6px label spacing and 8px dot clearance. Live compositor rendering
remains a manual check.
Right-click shows a status notification. The popup offers available power profiles
in a floating “Power mode” dropdown, using `Quickshell.Services.UPower.PowerProfiles`
directly. The header shows a vector leaf for Power Saver or double chevrons for
Performance; Balanced has no marker. The shared dropdown leaves the base frame
stationary and joins its native input mask. Selection or Escape closes it and
returns focus to its row. Bar artwork and spacing are unchanged. Selection follows
the native `profile` property; external changes update reactively. Performance is
offered only when `hasPerformanceProfile` is true. There are no profile subprocesses,
polling timers, loading labels, or separate readback requests.

Quickshell 0.3.1 updates selection optimistically and exposes neither availability
nor write errors to QML. Balanced and Power Saver remain offered even if the daemon
is unavailable; the default Balanced value is not confirmation of service state.
Native failures are logged by Quickshell, and it may activate the power-profile
daemon through D-Bus. These native semantics were explicitly accepted rather than
adding another observer. See
`~/Developer/memory/decisions/20260930-harmony-native-power-profiles.md`. Follow the
[feedback and fallback policy](STYLE.md#feedback-and-fallbacks) across all surfaces.

Network uses `network_monitor.py` with standalone iwd and kernel interface/route
data, not NetworkManager. `harmony-menu network` sends one `network toggle` request:

```sh
quickshell ipc --path ~/.config/quickshell/panel.qml call -- network toggle
```

The keyboard route opens the overview on the focused screen, falling back to the
first, with focus and its ring on the first safe target: Choose network, the Wi-Fi
switch when off, or More actions when no overview command is available. Without a
Wi-Fi controller it still opens, focused on Open Network settings. Opening the
overview never scans. A second call closes Network on any screen before checking
opening guards. Opening refuses with the bar hidden, no host or Network control,
or Capture busy or committed to its handoff. Admission closes Session, Capture and
Reminder before opening the shared popover. Another popover switches in place on
that screen or closes on the previous screen. The wrapper accepts no argument,
has a two-second deadline and one-second kill grace, exits 0 only for `true`, and
exits 2 otherwise without retry, Walker or cold start. No binding is installed.

The monitor subscribes to changes and samples counters every
10 seconds. It does not scan, connect, or activate iwd. Physical default routes
are ranked by metric within each address family. The header prefers IPv4, then
IPv6, breaking equal-cost ties by interface name;
tunnels, bridges, and veth interfaces are excluded. “Connected” means local link
connectivity, not verified Internet access. The Network overview puts Wi-Fi first,
then a divider and read-only physical links, so docking moves no Wi-Fi control.
Heading-style labels introduce one Wi-Fi adapter's selectable regular-weight
SSID with a compact Direct Disconnect, IPv4, signal, frequency, and separate
Tx/Rx link rates. These are link rates, not throughput. Unknown values remain
unknown; No IPv4 does not
mean offline. Primary marks the physical
default route, with Primary IPv4/IPv6 when families diverge. Header artwork follows
the link monitor's primary interface, with no connection count. A current monitor
with no route draws the disconnected ripple; only an unavailable monitor makes
the header Unknown. Ethernet groups show IPv4 and negotiated speed; other physical
links use their interface as heading and show IPv4 only. Primary appears only
with at least two links. Failed relevant reads suppress affected metrics, never
another source's current observations. Unknown is distinct from Off
or Disconnected. Successful readback restores details without triggering discovery.
Confirmed off/disconnected
Wi-Fi state hides old details, and another adapter's connection is never substituted.

### Captive portal probe

The optional `PortalProbe.qml` backend is root-owned beside NetworkState and
published as `services.portalProbe`. It exposes `state` (`off`, `idle`, `probing`,
`online`, `portal`, `unknown`), `networkInterface` and an `association` counter.
The Network overview shows "Sign-in required" in its Wi-Fi heading and a Quiet
"Open sign-in page" command after Choose network. A current Tailscale exit node
replaces the command with "Turn off Tailscale's exit node to sign in." Opening
the popup calls `opened()`. The shared `openSignIn()` handoff opens only the
probe's fixed URL, closes the popup when the launch starts, and otherwise keeps
an error beside the command until the next press or opening. The picker and bar
remain unchanged.

The first portal result for an association posts one normal-urgency notification,
"Wi-Fi needs sign-in", with the markup-escaped SSID and the same browser action.
It has no timeout, resident or transient hint. A current Tailscale exit node
replaces its action with the exit-node pointer; clearing the exit node replaces
the existing card in place. Dismissal or action never causes a re-post for that
association. A confirmed association end, an online result, disabling the key or
ending the panel's helper pipe closes the card. A failed monitor read keeps it.

`portal_notice.py` carries content only over stdin, not argv, and publishes IDs
and action/close events over stdout. Its relay supervises a notification-owning
worker so destroying the relay still lets the worker close through pipe EOF.
The worker holds one shared runtime lock until its bounded cleanup finishes,
so a replacement helper cannot post ahead of the old helper's cleanup attempt.
Cleanup failures are logged and release the lock, not persisted as a ban on
future associations. A failed close cannot establish remote card removal.
The worker acknowledges readiness while holding that lock; the panel sends no
content until then. Lock acquisition is bounded to 6 seconds, separately from
posting. Bus acquisition is bounded to 2 seconds, Notify to 3 seconds and
CloseNotification to 2 seconds. Once ready, the panel sends the request and
requires a posted acknowledgment within 5 seconds. Either acquisition or posting
timeout sends SIGTERM and escalates after 1 second. Failures are sanitized; neither SSIDs
nor addresses or URLs enter logs. Whole-cgroup forced termination is not a
surviving-worker guarantee.

A successful browser handoff schedules probes at 20, 60 and 180 seconds, ending
on the first online result or association end. Another handoff restarts those
three deadlines. These use the same eligibility and single-flight limits, never
an unbounded poll. Notification delivery and cleanup need owner check V44.

With `network.captivePortalCheck` enabled, each connected Wi-Fi association is
probed once when a current monitor reading has an SSID, a usable address and a
non-empty `primaryFamilies`. DHCP or default-route eligibility may arrive later.
An SSID change or a confirmed disconnect starts a new association; a monitor
failure does not. Selection searches all connected Wi-Fi interfaces for an
eligible default route. Route transfers retain each still-connected association's
result and single retry allowance; they do not create a new association. There
is one retry 15 seconds after an unknown result. The
`opened()` hook permits a portal re-check at most once per 10 seconds; there is
no periodic polling. Losing eligibility cancels in-flight work, and turning the
key off cancels it and discards late results immediately. At most one helper
runs at a time.

`captive_probe.py --interface <name>` sends one plain-HTTP GET to
`http://ping.archlinux.org/nm-check.txt`, without cookies or redirect following.
It resolves through resolve1 with the Wi-Fi ifindex and `NO_AUTO_START`, binds
the socket to that interface before connecting, and never falls back to the
default route or another resolver. Headers are capped at 8 KiB and body reads at
512 bytes. Resolution has a 2-second limit, connect and reads 3 seconds, with a
5-second monotonic budget across steps. The panel sends SIGTERM at 7 seconds
and SIGKILL one second later if needed.

HTTP 200 with a body starting `NetworkManager is online` means `online`; 511,
301/302/303/307/308 and another 200 body mean `portal`. Other statuses and failures
mean `unknown`, never a claim of no Internet. The helper emits one JSON result
line (`result`, `code`, `elapsedMs`) and sanitized structured failure records.
Logs contain no SSID, address, URL, headers or body. Persistent configuration
failures (`bind-refused`, `resolver-absent`, `helper-missing`) log at error level;
other unknown results log as warnings.

Each enabled probe is an outbound request visible to Arch's operators and the
network. Interface binding, per-link resolution and behavior under a Tailscale
exit node need owner verification V42 before enabling the key. A refused bind
has no fallback; keep the key off and redesign if V42 finds it unusable. No
periodic re-check means a portal expiring within an association may be missed.

Offline coverage uses fake sockets and a fake resolver, plus an injected QML
process and fake modules. It does not establish live endpoint or routing behavior.

### Native wireless controls

Network remains its own bar entry. Bluetooth opens in the existing Controls child.
Each backend has one root-owned `WirelessController.qml` and persistent
`wireless_control.py` process. Network uses service-free `NetworkMenu.qml`,
`NetworkActions.qml`, `NetworkConnection.qml`,
`NetworkPower.qml` and `NetworkAction.qml`;
Bluetooth retains `WirelessControls.qml` and `WirelessEntry.qml`; these no longer
provide a test-only Wi-Fi mode. Network interaction tests exercise `NetworkMenu.qml`.
The installed Python/Gio bindings are used, without NetworkManager or a new
dependency. Set `HARMONY_NATIVE_WIRELESS_CONTROLS=0` before launching to keep
monitor readings with Open Network settings and no Wi-Fi controls or failure line,
and restore the previous Bluetooth power helper. Disabled native
controllers do not launch processes.
The shared controller's `unavailable` flag becomes true when a helper exits
without a ready reading in that start, holds across the unchanged five-second
retries, and clears only on a ready reading. An exit after a ready reading is
Unknown instead; the first failed restart then becomes unavailable. Bluetooth shows
observer readings, Bluetooth controls unavailable and Open Bluetooth settings
steadily across retries; its switch and controller-only controls hide.
Network keeps the monitor's SSID and details with Wi-Fi controls unavailable
and Open Network settings. The controller's diagnostic text is not popup copy.

Bluetooth offers adapter power, saved-device connect/disconnect, **Pair device**
discovery, pairing, Trust/Remove trust, and confirmed Forget actions. PIN entry,
passkey display and matching-code confirmation use PopupCredentialPrompt inline.
Pair confirms pairing and then connects; the verb changes to Connecting… and a
confirmed connection returns to Devices. A partial success keeps Connect and its
outcome in the asking row until departure. Pairing does not
automatically trust a device or make the adapter discoverable. Discovery owns only
this bus connection's reference, ends after 45 seconds while idle, and is released
before pairing or when its popup closes. Other clients' discovery is not stopped.
Connected and saved devices use plain rows with attached status, compact Direct
Connect/Disconnect, and `⋮` for secondary actions. Unpaired discovery entries retain
inline Pair. **Pair device** attaches to the devices heading. **Bluetooth settings**
is shared quiet terminal navigation, stays accessible, and releases owned work
before opening the existing Bluetooth launcher.

Connected device batteries use BatteryIcon in a 19.5 by 13.5 box on the Quiet
Connected line, with neutral case and fill and no charging badges or level hues.
The percentage is accessible description text only; no battery source leaves
Connected without a glyph. Observer-only reading rows use the same form, while
the bar's Bluetooth hint retains its percentage text.

Network opens connection details and targeted Wi-Fi power at group scope.
**Choose network**, a local Quiet command with a 32px minimum target,
replaces the overview with a focused picker and starts discovery. **Back** cancels
owned work, clears secrets, and restores the overview; **Refresh** rescans only
in the picker. **Network settings** is a handoff in the header's More actions menu,
available in either view, including offline. It opens Impala for saved and hidden
networks and lifts a software block first; it does not offer Enterprise enrollment.
Start/exit failures appear under the header in error ink on the next opening,
and clear on the runner's next attempt.
There are no adapter selectors, tabs, diagnostic disclosures, or Saved/Manual subpages;
Ethernet remains read-only. Wi-Fi power shows your latest intent immediately,
with one replay after the write in flight settles; dependent details still
follow confirmed power. Turning on/off appears on the press; Joining comes from
Station state. Disconnect and Choose network are Blocked during requested power
Off. A soft block offers Unblock in Network settings; a hard block names the
hardware switch or key. Unknown power refuses presses without hiding current
monitor details. When both sources are current, the controller's SSID wins a
disagreement, with Details unknown instead of mismatched metrics. Confirmed Off
has no body; no adapter says No Wi-Fi adapter once.
Disconnect reserves its widest pending label and keeps an empty lane beside the
SSID while joining or the controller is not current. Its verb appears after the
pending delay. Confirmation removes the SSID and details, guards the second
pointer click, restores focus from Disconnect to Choose network and announces
the result. Failures stay below the SSID in error ink without moving the pill.
Power still queues behind Disconnect; Choose network remains navigation.
Known in-range networks connect from the same list as new networks. Password
controls stay under their initiating entry, bound by request/lease/target identity.
**Network settings** releases owned work and clears secrets before the existing Impala
handoff. Impala handles saved profiles out of range, manual/hidden enrollment, and
other advanced Wi-Fi management. A Harmony settings tool is deferred; backend
enrollment/forget safeguards remain intact. Hardware behavior remains user-run
verification. Scope decision:
`~/Developer/memory/decisions/20261003-use-details-first-network-overview-and-explicit-picker.md`
supersedes the earlier compact-summary composition while retaining the Impala handoff.

Network's picker uses the navigator header, with Back leading and the same
Network settings menu trailing. Nearby networks and Quiet Refresh stay above
one 352px scroll region, with edge fades and the shared scroll indicator. Its
option rows have one-line names, full-name tooltips, an inset keyboard ring,
a Quiet signal ripple and a reserved 32px lane for saved rows' menus. The ripple
keeps 0.75px outlines at its 0.943 scale; the glyph's default stroke is unchanged.
The overview uses 32px Quiet navigation and a compact Direct Disconnect,
with system-font text including addresses.
`cornerScale` supplies 8px outer/4px inner corners; 0 restores square corners.
Switch hit targets and credential fields remain 44px. The reviewed role defaults
are shared through `components/PanelStyle.js`. Bluetooth retains its own composition.

Opening the overview and telemetry updates never scan. Entering the picker starts
one scan, deferred until its controller is ready and the write slot is free;
leaving drops that deferred scan. Refresh reserves Scanning and refuses presses
while scanning, with the shared pending delay for your scan and immediate text
for a service-started scan. A scan failure uses the list heading's error slot.
Back releases its owned
join wait; an already-dispatched iwd scan can still finish. Selecting during a
scan dispatches a connection at once. A newer choice supersedes the old join
without blocking peer options. Rows use network paths as identity; becoming
saved changes an attribute, not the delegate or its focus. A requested row holds
its place and latest reading while it carries a request, prompt or outcome line.
Rows sort current, saved, joinable, then needs setup; within each bucket they sort
by signal band, name and path. Bands retain a five-point downward hysteresis.
The current row reads the monitor's signal. WEP and unknown security types are
omitted; unsaved Enterprise rows stay focusable and inert, naming their need for
an iwd profile. Names that elide alike gain security and, where needed, signal-band
qualifiers. Arrivals, departures and reorders freeze over the rows plus 16px,
or while a prompt, row menu or confirmation is open. Focus follows the path.
Confirmed joins return to the overview with Back's travel and focus on Choose
network, and announce the connected name. Leaving early never returns on a late
result. Pointer entries and confirmed returns guard the second double-click.

Saved rows offer Forget network from their menu, right-click, Menu or Shift+F10.
The inline confirmation focuses Quiet Cancel, with a compact Direct Forget away
from the menu item's hit area. Copy names the security-specific consequences.
Forget refuses repeats and Cancel from the press, shows Forgetting after the
pending delay, and blocks rows, Refresh and row-menu items. Success leaves the
row in its unsaved form; failure takes its status line in error ink. Both return
focus to the row without leaving the picker. Native Forget consequences remain
owner verification V38.7, including provisioned Enterprise profile deletion.
WPA-Personal passwords appear only when iwd requests them. Credential drafts
survive same-prompt inventory refreshes and stay read-only through a submitted
join. Failure keeps and selects the draft. Join starts a new connect; only that
retry's matching passphrase request receives the kept field contents, through
the response channel, never the connect request. A new target, an unsubmitted
prompt replacement, controller/lease loss, cancel and close clear the field.
If the backend rejects a response but keeps the same prompt, the draft becomes
editable and selected with that rejection beside it. A new prompt ID within the
same connect clears the previous draft and accepts a fresh answer; it never
automatically resends the rejected password.
The shared passphrase prompt validates on Join or Enter, including empty and
UTF-8 byte-length checks, with a Quiet Cancel and compact Priority Join.
The retained password form owns the only Cancel while joining; Cancel refuses
once submitted, and Escape then acts as Back. Submit and retry
clear the password selection; rejection or failure selects it for correction.
Selection is triggered once by a failed request, never by inventory or outcome
refreshes, which preserve the user's cursor, selection and focus.
Late prompt cleanup also leaves a settled draft's focus alone.
Unsubmitted cancellation returns focus to its row and keeps an inert gap at the
drawn prompt height, validation included, while the pointer stays in the region.
Join failures belong to their picker row and never fall back into the overview,
including after Back, reopening or a late abandoned result. The overview keeps
owned power failures and controller-lifecycle or settings-handoff failures.
Only backend readback establishes connection state.
Configured Enterprise networks can connect with their
existing configuration; new Enterprise enrollment and additional Enterprise
credential prompts remain external. Wi-Fi initially targets the first inventory
entry, preserving that identity through telemetry refresh/reorder while present.
Removal cancels connect/prompt ownership and clears secrets, then falls
back to the first remaining adapter without scanning. Power, details, and picker
share this one target. Multi-adapter selection and a global radio UI are deferred.

Popover scrolling shares `components/TouchpadScrollController.qml` with the
launcher: the same pixel scaling and release momentum, without doubling platform
momentum. Mouse wheels scroll by discrete steps; closing or resetting stops momentum.
Every popup scroll region except a select also uses the shared 16px edge fade;
indicators stay outside the layer and use the shared 450ms activity hold. A select
draws no ramp: capped choice lists show half of the next row past three rows,
exactly their rows otherwise. Capture's modes and Reminder's durations are
content-sized, with no cap or peek; they show all rows unless FloatingDropdown
clamps them to their host, then scroll with the shared indicator. Keyboard rows
use `ListView.Contain`, without an inset.
Tailscale's account and exit-node lists keep their 180px cap without a peek until
C4.3b moves them to `PopupSelector`.

Writes serialize per backend and selection follows readback. The worker reads
and publishes while a long operation awaits its reply, publishes after each
readback refresh, and emits a one-second heartbeat while a write is active.
Wi-Fi scans use a separate asynchronous read, without owning the write slot;
their running state comes from the station reading, not the method reply.
Successful scan completion has a separate lease/request/adapter tuple in the
snapshot, published after the method outcome and a fresh powered, non-scanning
inventory read. This also completes scans whose true phase polling misses.
Dispatch acknowledgement alone never establishes an empty result; scan failure
stays in the heading without claiming that no networks were found.
Both wireless inventory and the monitor's station record carry the station's
`state` and its `network` path while connecting, connected or roaming. Connecting
does not claim a connected link or expose its SSID as confirmed telemetry.
Every Wi-Fi interface also carries `blocked: "soft" | "hard" | null`, read
from the wlan rfkill records matching its sysfs phy. A hard block takes precedence
over a soft block. An unreadable tree yields null and one sanitized diagnostic
per failure period. The monitor never writes rfkill; only the explicit Network
settings handoff can lift a software block.
Failed reads disable
writes requiring fresh state. Any retained backend snapshot is not permission to
display stale Network SSID or metrics; affected presentation shows Unknown.
An action failure or cancellation does not itself clear readiness. A background
read failure or retirement of the reading connection does; successful reads
restore readiness independently of action outcomes.
Each reply carries an allowlisted error code alongside the legacy failure text.
Wi-Fi and Bluetooth have separate daemon-code allowlists; local deadlines,
unconfirmed readback, agent loss, vanished targets and service restarts have
distinct codes. Wi-Fi's `passphraseSent` reports only a delivered response in
the current attempt. Cancellation reports `Cancelled` without a failure sentence.
Diagnostics contain codes, never daemon error payloads or request arguments.
D-Bus calls use unique daemon
owners, prohibit autoactivation, and have two-second deadlines (15 seconds for
scan/disconnect, 90 seconds for connect/pair), followed by bounded readback.
The QML watchdog bounds a stalled controller. Radio blocks are not silently lifted.
**Network settings** and **Bluetooth settings** retain the existing
`launch-wifi`/`launch-bluetooth` fallbacks, which do unblock their radios and open
Impala/bluetui only when the user explicitly selects external controls.

Agents exist only for an explicit connection/pairing operation. Bluetooth never
requests default-agent ownership. Every registration gets a fresh object path;
requests require the current daemon's unique bus owner and root UID, an active
dispatched operation, and its exact device/network. Responses require matching
operation, prompt and popup-lease IDs. Switching screens or closing the owning
popup rejects outstanding credentials. Password fields use password echo;
Wi-Fi and Bluetooth PIN fields keep the submitted draft read-only through their
request. An authentication failure selects a PIN; only an explicit Pair retry
may answer the matching new PIN request with that draft. Bluetooth passkeys clear
and leave on commit. PIN and passkey fields stay masked; agent-provided codes
use the confirm-code or display prompt. A withdrawal removes the Bluetooth prompt,
leaving an inert gap while the pointer stays in the list. Bluetooth drafts also clear on
success, Cancel, Escape, Back, close, source or lease loss, and unrelated identity
changes. Input travels only over private stdin and D-Bus,
not argv, files, environment, clipboard or logs. Display PINs/passkeys are prompt
data, not log data.

Cancellation never uses global `CancelPairing` or iwd's station-wide `Disconnect`.
Bluetooth exports its agent, registers it and sends Pair on a fresh per-pairing
bus connection. Cancellation closes only that connection, including after a PIN
response; the reading connection stays open and readiness is unchanged. The next
pairing gets a new connection, and callbacks must arrive on that connection as
well as from the pinned daemon owner. Wi-Fi rejects outstanding credential requests and
stops waiting: an already-dispatched connection or shared scan may still finish.
Its resulting state remains observable.
When a Wi-Fi join is waiting, a newer connect from the same lease rejects its
prompt and supersedes its wait without disconnecting the station. The old
request reports `Superseded` with no sentence, and the newer write starts after
the old wait's cleanup. Other requests and other leases cannot preempt it.
Leaving the picker cancels the wait; power Off then uses the ordinary write slot.
Network does not invent a per-interface
disconnect command; Wi-Fi power remains explicit. Ambiguous agent registration is cleaned up before another operation;
unconfirmed unregister closes the pairing connection for Bluetooth and retires
the controller connection for Wi-Fi, rather than leaving a stale agent.

Fast Network gate (changed-file QML lint and focused synthetic tests):

```sh
bash tests/check_network_panel.sh
python3 -B tests/render_network_panel.py ~/Pictures/harmony-network-rebuild/preview.png
```

The compatibility `--sections` option renders the connected overview, focused picker,
and inline-password comparison. Choose an unused output path.

Cross-panel header ink, title gaps and equal frame insets have a separate inert gate:

```sh
env -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests/tst_HeaderAlignment.qml
```

Run this before handing off Network changes. It measures actual label/background
bounds with long labels/enlarged text, shared leading edges, and the flat composition.
It exercises live palette updates, per-adapter power,
keyboard activation and focus restoration, bounded host scrolling,
scan/write independence, join supersession, held rows, adapter/target loss, settings-handoff cleanup, and prompt
identity/lease checks. Retained backend helpers still cover hidden-enrollment consent,
exact SSID validation, and saved-target replacement. The native-scale preview renders
only synthetic network data with the current popup palette, and refuses to
overwrite an existing image. Review every
state; native compositor interaction remains user-run verification.

Fake-backend/offscreen verification and synthetic preview:

```sh
python3 -B -m unittest discover -s tests -p 'test_wireless*.py' -v
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests/tst_Wireless.qml
python3 -B tests/render_wireless_preview.py ~/Pictures/harmony-wireless-controls.png
```

No real scan, power, pairing, connection, trust or forget action is exercised by
these tests. Hardware authentication, daemon policy permissions, multi-monitor
focus and dismissal remain user-run verification. The architectural decision is
`~/Developer/memory/decisions/20260929-harmony-native-wireless-agents.md`.

## Motion

Native popovers fade in and out over 100ms, with 4px of paint-only
vertical travel from/toward the bar and no scaling. Child popovers inherit the
parent's direction; input regions and dropdown anchors stay stationary. Logical dismissal
releases input, keyboard focus, and menu leases immediately, before the visual
fade ends. Shared buttons fade pointer feedback and known On/Off styling; focus,
disabled state, and logical status changes remain immediate. Dropdowns fade in and close immediately.
See [Motion](STYLE.md#motion) for the project policy. Native hosts and shared
controls provide `animationsEnabled: false` for synchronous behavior.

Disclosure height and opacity move together over 180ms InOutCubic, reversing from
their current values. Incoming task content fades over a separate 120ms OutCubic
token; replacements, focus, and actions remain immediate. Native entrances,
dropdowns, and tray navigation retain their 100ms timing.

The shell's opt-out reaches bar controls, workspaces, loaded menus, connectivity
children, and independent Session/Capture/Reminder surfaces. Independent action
surfaces use a stationary 100ms entrance fade and immediate unmap on close;
Capture retains its separate 120ms safety handoff. Shared numeric motion tokens
live in `components/PanelStyle.js`. Pointer feedback animates amounts rather than
palette colors, so palette changes stay immediate without rebuilding services.

Tray submenus replace entries immediately, then fade incoming rows over 100ms
with 4px horizontal travel, reversed for Back. Late remote rows start the fade
when they arrive. Rapid navigation replaces motion; closing, source loss and
animation opt-out reset it. Only clipped list content moves, with Qt mapping
pointer coordinates through its translation. No outgoing entries are retained.

## Bluetooth and Tailscale

Wi-Fi discovery keeps supported network choices available during a scan. A
choice dispatches at once, and a second choice supersedes a waiting join.
Closing, Back, cancellation and source or lease loss clear its owned context.
Refresh reads Scanning from the station and has no scan-cancellation command.

Keep awake holds one logind `idle` inhibitor in `block` mode through a root-owned
`idle_inhibit.py` process. It requires no window and is independent of bar
visibility and screen delegates. It does not take a `sleep` lock, so manual
suspend remains available. `PersistentProperties` retains requested
state across QML reloads; `idle_intent.py` restores it across process restarts.
The one-shot helper atomically saves private intent under
`$XDG_RUNTIME_DIR/harmony-panel/`, keyed by boot ID and
`HYPRLAND_INSTANCE_SIGNATURE`. A new login or compositor instance starts off.
Missing session identity and invalid startup storage surface as errors. Toggles
apply immediately; saving is asynchronous and does not disable the button.
Writes are serialized, with rapid clicks coalesced to the latest intent. Save
failures are logged without rollback or visible errors. A crash before a save
finishes can lose that change. The holder uses the existing PyGObject dependency;
no extra daemon or service is required.
The first persistence-aware reload saves existing in-memory intent if no file
exists. Exiting the shell releases its inhibitor until the next successful
startup restores intent; an expired idle timeout can fire during that gap.
The button represents requested inhibition. The holder acknowledges acquisition
only after receiving logind's lock file descriptor. Acquisition is bounded;
failure or loss of the system bus/logind shows an error and retries while Keep
awake remains enabled. Turning it off or exiting the panel releases the lock;
stdin EOF also releases it if the owning process disappears. The holder is not
detached. Restart/reload gaps can still allow an expired idle action.

The existing root-owned idle `toggle_monitor.py` is now observation-only: no panel
action calls StartUnit/StopUnit. Hypridle's service state does not seed or replace
saved intent. A stopped daemon shows a warning, including if Keep awake
is turned off; the panel never starts it automatically. If the old toggle stopped
hypridle, first leave Keep awake enabled in the new panel, then run this yourself
when ready to restore idle handling:

```sh
systemctl --user start hypridle.service
```

The inspected `~/.config/hypr/hypridle.conf` has 300s lock and 600s suspend
listeners, with neither `ignore_systemd_inhibit` nor listener `ignore_inhibit`
enabled. Hypridle 0.1.8 observes logind's `BlockInhibited` property and honors an
`idle` lock for both listeners by default.
This does not block manual suspend, lid/power-key handling, or listeners
configured to ignore inhibitors. Logind idle locks are system-wide, not scoped
to one compositor session. Actual idle suppression, including with the bar
hidden, still needs a user-run idle interval. External `idle-toggle` still stops
or starts hypridle; it does not control this lock.

DND belongs to the native notification owner: the primary shell, or the separate
notification service when opted in. Other panel instances do not create a second
DND writer. Python 3 and PyGObject/Gio support the bounded PipeWire metadata
helper. Explicit changes synchronize `0 dnd-mode`; WirePlumber's existing
`dnd-mode.lua` mutes new Notification, Alert and Event streams. Metadata failures
remain visible without hiding confirmed DND state. The shell does not select or
fall back to Mako as a notification backend.

### Independent notification service

With `notification-service` present under
`$XDG_CONFIG_HOME/harmony-panel` (default `~/.config`), the primary shell observes
the separate `harmony-notifications` Quickshell configuration. That service owns
reception, notification windows, history, DND and all notification IPC handlers.
The panel button requests history directly and observes scalar count/status
signals; no notification population or action authority crosses processes.
`harmony-menu` uses the corresponding HOME marker to target the service directly.

Service history lives only in memory. Shell restarts leave the service's windows,
timers and live actions intact; service restarts/logout lose history. The service
never instantiates or imports the recovery journal. The regular OSD remains in
the existing shell process. Shell popup/capture context is leased independently
of notification state, and capture waits for suppression acknowledgment.

See [the service guide](../harmony-notifications/README.md) for IPC, staged units,
owner-run cutover, rollback and native focus/capture checks. The new marker is
opt-in; without it, the existing in-process backend below is unchanged.

### Legacy in-process native notifications backend

Native notifications are the default, with no native/Mako configuration switch.
Without the separate-service marker, the primary shell loads
`NotificationState.qml` and owns the cards and list. Comparison panels never
claim notification ownership or create a DND writer.

The server advertises body markup, actions, images and the three extra hints,
but not persistence, hyperlinks, body images, action icons or inline replies.
Body preparation preserves only b, i, u, br and entities. Critical or timeout 0
means until dismissed, positive timeouts are raw milliseconds, otherwise 5000ms.
Transient entries are listed while live, removed when they end, and never count
as missed. Resident entries stay live after invoking an action. Coalescing and
tag replacement retain one slot; an individual sender closing never orphans
another coalesced live object. Read-only snapshots have no action authority,
are capped at 50 and survive QML reloads. Non-transient presentation also survives
panel process restarts through the session journal described below, without
native action authority. Notification contents are not logged.

Known-ID replacements use notification property signals and individual action
`textChanged` signals. Captions update in 0.3.2. Accepted native limit (owner,
October 16): an identical replacement with no observable change keeps its existing
hold, rather than restarting it. Unknown replacement IDs receive fresh IDs.
[native-v0.3.2: /usr/lib/qt6/qml/Quickshell/Services/Notifications/quickshell-service-notifications.qmltypes:194-214,242-250,287-415;
src/services/notifications/notification.cpp:45-63,99-239, server.cpp:64-97,177-205;
verified on a private bus, not live compositor or activation-token behavior]

`NotificationDndState.qml` keeps `1` or `0` in
`$XDG_RUNTIME_DIR/harmony-panel/dnd`. With a kept file it never queries metadata
at startup. With no file it seeds from a read-only, bounded `dnd-metadata get`;
failure leaves DND Off and creates no file. An explicit change commits the file
before `dnd-metadata set true|false`, with one metadata operation in flight and
only the latest queued choice. A late seed cannot overwrite explicit intent.
Failed writes retain the chosen state and report the existing sound-degradation
line; the next successful write clears the failure. There is no passive repair
after a PipeWire/WirePlumber restart or an earlier run's failed write.

Typed IPC targets `notifications` and `dnd` acknowledge admitted actions and
defer mutation to the next event-loop turn. `ready` confirms this process owns
the private/session-bus notification name, not merely that the name has an owner.
`history` toggles the summoned list on the focused screen; no invisible list
opens. Opening history dismisses active popups, including restored and recovered
ones, without clearing their non-transient history snapshots. Notifications
arriving while history is open are also dismissed into history, so closing the
list never replays them. Transient notifications retain their no-history policy.
The selected screen's registry supplies drawn identities; the other
screen hosts never control the backend clock or list state. `notifications dismiss`,
`dismissAll` and `invoke` never act on snapshots. Run
`bash tests/run_tests.sh group lint notifications controls` while working,
`group notifications all` for the full private-bus suite, and `fast` then `slow`
for shell/PanelInstance changes. Real `notify-send --wait` runs only inside the
private-bus fixture; that fixture also removes inherited AppImage library paths.

Phase 0 menu wrappers are available as `harmony-menu notifications
dismiss|dismiss-all|invoke|restore|history` and `harmony-menu dnd toggle`.
They validate exactly two arguments before sourcing menu extensions. The first
argument is case-insensitive; verbs are lowercase. The wrapper always uses native
IPC, targeting `~/.config/quickshell/notifications.qml` when the HOME
`notification-service` marker exists, otherwise `panel.qml`. It maps
`dismiss-all` to `dismissAll`. Only exit 0 with reply `true` succeeds;
other replies, failures and timeouts report exit 2 without retry, mako fallback
or panel cold start. Calls use a 2s foreground timeout with a 1s kill deadline.
The wrappers do not cold-start an owner, rewire bindings or write sound metadata.
`dnd-toggle` and `toggle-notification-silencing` forward to `harmony-menu dnd toggle`.
The old notification and DND keybindings are removed, without replacements.
Theme changes skip Mako's reload while the notification-service marker exists;
the unused Waybar `mako-indicator` helper is retired.
`test_notification_menu.py` exercises the actual wrapper only with a temporary
HOME, private config/runtime directories and fake command boundaries.

`NotificationSurface.qml` declares an Overlay host for each primary-panel screen,
with namespace `harmony-notifications`, Ignore exclusion, no exclusive-zone
setter and keyboard focus None. The input mask includes drawn cards and their
gaps, but not exit snapshots. Blur, input delivery and focus behavior remain
owner checks, not service-free test claims.
[native-v0.3.2: /usr/lib/qt6/qml/Quickshell/Wayland/_WlrLayerShell/quickshell-wayland-layershell.qmltypes:21,36,58-71;
/usr/lib/qt6/qml/Quickshell/quickshell-core.qmltypes:640-729;
src/window/proxywindow.cpp:659-667; read, not run, V-N/V26]

The host declares screen-sized initial geometry so card admission does not
depend on mapping the very host admission is meant to open. Size boost reads
the window's device pixel ratio, as the OSD does, rather than the screen's.
The source-derived, service-free host contract exercises those bindings with
different window/screen ratios; it never instantiates the native layer host.
[native-v0.3.2: /usr/lib/qt6/qml/Quickshell/_Window/quickshell-window.qmltypes:312-346;
src/window/proxywindow.hpp:217-220, proxywindow.cpp:389-391;
read, not run natively, V-N/V26]

Live news and notification history have an extra 12 logical pixels of right/top
inset beyond the usual panel/news offsets: by default 24px from the right edge
and 24px below the bar reservation. Other popup and window positions are unchanged.

The OSD frame paints outside the card's content clip to preserve its fractional
antialiased edge; frozen content remains clipped. Notification and history layer
rules use `blur = true` and `ignore_alpha = 0`, matching the OSD's material, but
retain `no_anim = true` because QML owns their motion. Exactly transparent pixels
remain excluded from visible blur.

Notification paint also matches the normal OSD's fractional device-pixel alignment;
identical translucent strokes otherwise rasterize at different brightnesses.
The correction is at most half a device pixel, moves content and hit regions
together, and remains fixed during slides/swipes and history scrolling. History
realigns when scrolling stops; its edge-fade texture retains transparent frame
clearance and integral device-pixel bounds. The protected OSD is unchanged.

Each arriving notification selects the focused screen for the whole active
stack, including coalesced arrivals. Focus changes and clock publications alone
do not move it. Fullscreen does not suppress notifications of any urgency;
DND still holds cards under its existing policy. Panel popups cover notifications without hiding
cards, pausing their timers or delaying arrivals. While a same-screen popup is
visible, the notification host uses Top beneath the popup's Overlay layer;
otherwise it uses Overlay, displaying notifications over fullscreen applications.
Capture's existing launchPending and busy chain suppresses every card and exit
snapshot from selection/unmap through helper exit, including on another screen.
Neither Capture files nor the protected OSD/bar layout change.

Cards use the OSD material and scale, a reserved art and dismiss lane, up to two
body lines when collapsed, an uncropped preview capped at 88·s, jumping progress and at most two
Quiet action slots (one plus overflow when needed). Newest is at the top; bursts
join one 200ms OutCubic slide from the right edge, at full opacity, while older
cards jump. Input regions follow the sliding paint. Relocated incumbents and
restored/reloaded cards never replay an entrance. Overflow pauses the oldest non-critical
card without expiring it, and never replaces a critical incumbent. Replacements
keep their delegate and do not replay entrance motion. Leaving removes input
immediately. Timeouts slide a service-free snapshot right at full opacity over
200ms; manual dismissals do the same by default, with the fade option described
above. Policy holds keep their existing fade; capture/list suppression remains
immediate. Animation opt-out removes exit paint immediately.

A body that exceeds the two-line preview gets a 24px caret target beside its
second line, below the dismiss control. Clicking expands/collapses the full body;
the caret stays put, the header stays one line, and × remains dismissal only.
The card grows/shrinks over the shared 180ms disclosure motion while only the
extra text fades. Reversals start at the current size; animation opt-out snaps.
No extra action row is reserved. Hover never expands text or opens a full-message
tooltip. The same control works in history and retains its state while the card
survives. Expansion updates the card's layout and input bounds without admitting
queued arrivals during a pointer freeze.
Admission remains held through the disclosure motion, even if the pointer leaves.
An expanded live body taller than its remaining screen space scrolls within the
card instead of overflowing or disappearing on pointer leave. The expanded,
scrollable body uses the shared edge fade; collapsed and animating previews keep
their existing ellipsis and paint. History keeps its
existing list viewport; it does not add nested message scrolling.

Owner exception, October 16, 2026: notification pointer freeze covers drawn
cards only, not gaps or an outside margin. Card presses and open menus still
hold arrivals, gaps and live clocks; the cards-and-gaps input mask is unchanged.
This applies to the list too, not to Network/Bluetooth picker freezes.
Rightward drag/swipe uses capped projected velocity; cancellation returns on
`m.settle` and a fresh gesture catches that return. Vertical touchpad deltas pass
through the card handler. Native touchpad delivery and drag/click coexistence on
layer-shell remain owner verification.

Non-transient notification presentation survives a panel process restart in the
same login through `${XDG_RUNTIME_DIR}/harmony-notifications.json`. Recovered
popups are read-only, with fresh negative keys, no retained D-Bus actions, and
remaining timed budgets (checkpoints can retain about one extra second after a
crash). Sticky popups remain pending; history retains at most 50 entries. The
cache is atomic and bounded to 4,096 records and at most 4 MiB; capacity/write
failures log without notification contents and preserve the last good checkpoint.
Corrupt/newer journals are preserved rather than overwritten. Logout clears the
runtime cache; this is not a cross-login notification archive.

`NotificationListSurface.qml` owns a second per-screen Overlay host. IPC uses
the focused screen (first-screen fallback); `notificationList.open(screen,
keyboard)` is the same-screen handoff endpoint used by Controls' bell through
`toggle(screen, keyboard)`. Controls' bell dismisses Control Center before toggling
history; parameterless history IPC keeps focused-screen selection.
Panel popups overlap history without closing it or resetting its scroll position;
their Overlay hosts sit above history's Top layer while open. History yields its
native focus grab to the popup, avoiding competing grabs. It still excludes
Session, Reminder and Capture. Opening pauses every live
hold and yields the live columns, without creating another backend population.
Closing immediately drops its input and paint, with no exit image.

History groups notifications by desktop-entry identity, falling back to application
name. Clear confirmations and accessible control names prefer the installed application's display
name; unresolved reverse-DNS names such as `com.slack.Slack` shorten to `Slack`,
without changing grouping or clear scope. Sources sort by their newest entry;
each source starts collapsed, showing its
newest card and stacked outlines. The source disclosure drops older cards
down from beneath the newest card and brings them back up on collapse over 180ms
InOutCubic, without fading. Reversals are continuous; animation opt-out snaps.
Each source's Clear confirms and dismisses only that source, including its live
notifications. Expired notifications remain in history. Set
`appearance.notificationGrouping` to `false` to restore the flat list; live popups
are unchanged. Left/Right collapse/expand the focused source; Tab reaches its
disclosure and Clear commands.
Clicking a collapsed card or the exposed stack expands it without invoking its
default action; explicit actions remain independent. The top card's individual
dismiss control is hidden and disabled until expansion. Rear tiers paint only
their exposed tips, using the card's translucency with progressively darker RGB
and the front card's unchanged border. Covered
backing never accumulates beneath the front card. Rounded occlusion retains the
rear tiers beside the front card's lower corners, rather than detaching them as
horizontal slices.

Current visual trial: there is no source-heading row. A collapsed stack has an
inset × in the newest card's timestamp lane, with no extra backing or corner
padding. It confirms clearing only that source; the timestamp returns on expansion.
Expanded stacks end with Collapse ⌃ and a circular × to its right, separated by 4px.
Their row sits 8·s below the last card; groups are separated by 24·s, and Clear
all is centred below the groups with 16·s of space above it. A source with one
notification has no group controls or reserved corner/footer padding; its card
retains individual dismissal.
There is no column backdrop, extra top offset or added text shadow. Live cards
and the flat-list opt-out are unchanged. Native appearance still requires owner
verification.

The list uses NotificationCard, absolute received times in the message's system
font at unboosted 13px, opening-scoped missed
marks and fresh-key action resolution. Snapshots have no actions or progress;
missing file previews are omitted.
When empty, a content-sized bell/text pill is centred in the history column;
its width and input region no longer reserve a full notification row.
For ordinary cards, startup focus keeps their timestamps visible. Dismiss controls
replace times
only on hover or explicit keyboard navigation, and inactive windows clear that
feedback rather than retaining screenshot-tool hover artifacts.
Mouse presses clear keyboard-mode and native button focus feedback. Background
clicks preserve the keyboard navigation position without activating it; subsequent
keyboard navigation restores keyboard feedback.
Entries are one roving keyboard stop, with
non-wrapping arrows, Home/End, page navigation, repeat-safe dismissal and
Menu/Shift+F10. Tab cycles through that entry, its shown commands and Clear all.
Clear all is a centred, content-sized floating button with 13px text,
16px horizontal padding and a content-driven 32px minimum height, without the
notification display-size boost. Hover fills its own pill inside the fine border,
not a full-width card. It confirms at view scope, includes live entries and keeps
the old input region. Cancel restores the footer without replaying any action.
The confirmation follows its actual text with compact 32px Quiet/Direct pill
commands and bounded feedback, rather than reserving blank body space. If the
confirming verb overlaps the old trigger, the row shifts left when it fits;
otherwise it moves below that trigger.

The ListView scrolls in 240px wheel steps over 220ms OutCubic, or continuous
touchpad pixels at 3.5× gain with shared momentum. Unphased 120-angle/15-pixel wheel packets
use the wheel path even when Qt labels them TouchPad/Finger, so rapid clicks
accumulate bounded wheel distance without a synthetic release fling.
Vertical scrolling works over card headers, message bodies and
caret controls, not just gaps; horizontal touchpad gestures remain card swipes.
Its 16·s PopupEdgeFade changes paint only; its indicator, footer, confirmation
and empty strip remain outside the fade. Arrivals preserve
the visible scroll anchor and never take focus. Pointer freeze covers drawn
cards only, with press/menu holds, not gaps or an outside margin.

Gesture-menu dismissal returns to its originating entry after popup-close focus
restoration and pending thaw finish. The return is canceled by later input,
entry removal, confirmation or closing/reopening the list, and never overrides
unrelated focus. Model reconciliation preserves a surviving card or command's
actual focus rather than handing it to a ListView sizing delegate. These paths
are checked in the service-free fixture, including the no-arrival control.

The host requests keyboard None until its first submitted frame, then OnDemand,
and gives its focus grab the list window plus the coordinator's bars. That first
frame, not an open request, clears unseen state. The offline fixture extracts
only the service-free inline Content and ListedCard declarations; it never
constructs a layer host or notification server. Native mapping, bar admission,
outside dismissal, previous-window focus restoration and blur under the ramp
remain owner checks, not conclusions from these tests.
[native-v0.3.2: /usr/lib/qt6/qml/Quickshell/Wayland/_WlrLayerShell/quickshell-wayland-layershell.qmltypes:58-71;
/usr/lib/qt6/qml/Quickshell/Hyprland/_FocusGrab/quickshell-hyprland-focus-grab.qmltypes:19-35;
src/wayland/wlr_layershell/wlr_layershell.hpp:104-108,140-141;
src/wayland/hyprland/focus_grab/qml.cpp:38-88,104-133; read, not run natively, V-N/V26/V-fade]

C5.4 implementation decisions: keep the service-free list types inline rather
than add a shared module, and measure confirmation clearance instead of changing
button order. Return entry focus after close/thaw instead of intercepting the
overflow's first focus change, because both popup restoration and model updates
can follow it. The A3 wiring is limited to shell.qml and NotificationCard.qml;
card hooks default to the existing live-card behavior. The test runner enables
local source reads only for this fixture, as it already does for TrayItemIcon.

Bluetooth's bar status still observes Quickshell's native BlueZ state. The main
Controls tile targets only the sole ready adapter, through the shared native
wireless controller when enabled. Blocked, missing, transitioning, or multiple
adapters leave the main tile unavailable; details remain accessible. The external
fallback retains `bluetooth_power.py` and its bounded request/readback path.

Tailscale uses one root-owned serialized `vpn_monitor.py` controller (the filename
is retained for compatibility). It polls `status --json`, `get --json`, and
`switch --list --json` every ten seconds, with four-second deadlines on each CLI
call. It exposes only normalized state, own addresses, saved accounts, eligible
exit nodes, and selected preferences. Raw authentication URLs, peer inventories,
and command stderr never enter UI or logs. Failed polling retains the last valid
snapshot but disables writes; missing tools, permission failures, and daemon
unavailability have explicit errors. Connected is backend state, not proof of
Internet reachability.

Explicit controls run bare `tailscale up` only for a configured stopped profile,
`tailscale down`, or one `tailscale set` preference at a time. Exit node selection
uses online eligible nodes; offline nodes remain visible but disabled. The caret
chooses a node; the adjacent switch enables/disables routing. Disabling retains the
account-scoped chosen node in root-controller memory, surviving menu close/helper
restart but not shell restart. Choosing while routing is off changes that local
preference without enabling routing; enabling revalidates its identity. No prior
choice requires explicit selection. Confirmed client Off hides the routing group;
connected-but-routing-Off keeps it available.
Local network access reflects the saved preference and appears only with an active
exit node, under **Preferences**, alongside Tailscale DNS and accepting subnet routes.
Account is a filled selector in the main body whenever the snapshot is current,
including Signed out, Needs approval and In use by another user. It is absent
only in Not running and Unknown. Exit nodes and accounts use floating selectors, not expanding
lists. Switching accounts changes the device's network connection.
Selectors stay inside the native child host and join its input region; Escape closes
a selector before the child. Keyboard targets survive observation refresh/reordering
by identity; a removed target cannot activate until the user navigates again.
Selectable addresses support copying. Setup, login, and device approval
remain outside Harmony; no browser or privilege escalation is launched.

All writes refresh preferences and account identity before dispatch and confirm
readback afterward. One write runs at a time; further setting presses queue the
latest intent per control, revalidated before dispatch. Switches show that intent
immediately, while selectors retain their confirmed readings until readback.
Pressing a queued setting back to its confirmed value cancels its queued write.
The status says "Connecting…" or "Disconnecting…" from the client press, and
routing content appears only when Connected is confirmed. During a disconnect,
that content stays Blocked with "Disconnecting…" as its reason. Selection
of active routing never updates optimistically, including after a command fails.
A remembered inactive choice is a local preference, not confirmed routing. Detected external
account races reject stale intent/readback; CLI calls cannot make an external
account switch atomic with a write. Authentication, SSH, advertising routes or exit
nodes, and account creation/removal are not exposed. Standalone WireGuard support
was removed from Harmony; the external `vpn-picker` project is untouched.

Confirmed active exit-node readback and remembered inactive choice stay separate.
An older enable confirmation cannot overwrite a newer inactive choice made while
disable is queued. Restore validates that remembered node's identity/address again.
An identical failed intent is removed before any queued successor leaves, so its
failure cannot turn into an automatic retry after another setting settles.

Status maps service-unavailable to "Not running" even with a held snapshot; other
monitor errors or missing snapshots read "Unknown". Signed out, Needs approval,
Not running and In use by another user make the client switch unavailable without
the Unknown question mark, and hide routing content.

Verification uses fake CLI executables on isolated PATHs and unmapped native hosts:

```sh
python3 -B -m unittest discover -s tests -p 'test_vpn_monitor.py' -v
python3 -B -m unittest discover -s tests -p 'test_connectivity_native.py' -v
env -u WAYLAND_DISPLAY python3 -B -m unittest discover -s tests -p 'test_popup_animation.py' -v
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests/tst_Vpn.qml
```

The input-region binding test runs offscreen; the unmapped native-host case requires
Wayland. Popup lifecycle fixtures exercise dropdown cleanup and Escape ordering
without mapping desktop surfaces or connecting to real services.

Actual connect/disconnect, exit routing, account changes, compositor focus handoff,
outside-click routing, and physical screen removal remain user-run checks.

Launcher/focus commands have a 10-second timeout with a one-second kill grace
period. Their detached interactive applications are not subject to this deadline.

## Capture action menu

`harmony-menu capture` opens an OSD-material strip in stage slot 1 on the
focused display, falling back to the first screen. The main strip is centred at
0.8 times the host height minus 55.96 times its size boost, with an 8px clamp.
Status and audio options stack upward without moving the main command row.
Placement, blur and focus timing remain owner checks (V21), not offscreen proof;
in particular, the final interaction of Ignore exclusion and `exclusiveZone: 0`
has not been verified on the compositor (native audit N40).
[native-v0.3.2: /usr/lib/qt6/qml/Quickshell/Wayland/_WlrLayerShell/quickshell-wayland-layershell.qmltypes:58-71;
src/wayland/wlr_layershell/wlr_layershell.hpp:147-153;
read, not run; owner V21]
Opening is idempotent and never starts or stops a recording.
The existing capture shortcut still uses this route; no new binding is installed.
Set `HARMONY_CAPTURE_PILL=0` for the previous Walker submenu (including its legacy
recording-toggle behavior).

Screenshot, Record, Extract text and Pick color are four peer commands. Real
pointer movement changes the current command, and a click commits it. Left and
Right wrap; Home and End reach the ends. The reading names what Enter runs.
Enter, Return or Space commits only on a fresh press, never autorepeat or a key
held from the opener. Escape dismisses. The peers form one roving Tab stop;
Tab and Shift+Tab reach the audio switches, whose Enter and Space only toggle.

The last committed action is restored on every open, including across panel restarts,
from `${XDG_STATE_HOME:-$HOME/.local/state}/harmony-panel/capture.ini`.
Missing or invalid actions fall back to Screenshot. Choosing a command or opening
with an explicit mode writes no cache; only committing writes capture.ini.
`capture openWith` accepts exactly `screenshot` or `record`; other strings return
false and open nothing. The existing no-argument `capture open` is unchanged.
Neither API starts or stops anything, and repeated opens leave the command alone.
Audio switches appear above the strip while Record is current, idle and known.
Both are Off on every fresh open, never persisted, and survive failure reopens.
Recording uses the `--start-only` helper option,
which refuses an active recording or another pending start without stopping it.
Default CLI toggle/stop routes, 120 FPS default, and webcam options remain available.

The live Record slot is an attention-red disc named Stop recording. Stop is never
the opening default, whether Record was requested or cached. A stop unmaps on
the press; reopening during its request keeps the live form, refuses Record,
and shows three static foreground dots after the pending delay. Its reading is
Saving recording. Unknown recording status blocks only Record and states the
reason above the strip; the opening command falls back to Screenshot.

The painted rows and their gaps share one input column.
The surface unmaps before launching any
helper, followed by a 120ms event-loop handoff and a visible-state check.
The launcher then polls read-only compositor layer state within a two-second
polling window (one-second query timeout), refusing capture if `harmony-capture` remains mapped
or layer state cannot be read.
Its `harmony-capture` layer rule disables compositor animations and blurs only
the translucent menu.
Native compositor presentation still needs live verification. Interactive
helpers have a ten-minute deadline plus a one-second termination grace period.
Successful recorders run in a separate session and outlive this supervisor.
Helper failures reopen with the same command and draft, using Screenshot failed,
Recording didn't start, No text found (helper exit 3), Text extraction failed, or
Color pick failed. Handoff refusal and controller rejection reopen with
Capture didn't start. Raw stderr is logged only, never displayed. Fragments clear
on the next commit or dismissal; fresh opens show no stale failure. Notification
paint stays suppressed continuously from unmap through helper exit.
The helper exit-3 propagation, result cards and ALT+PRINT changes belong to the
owner-gated C5.1b follow-up; direct bindings and outside helpers are unchanged here.
Helpers retain
their existing capture/edit/clipboard behavior and cancellation conventions.
Start-only recording waits at most 30 seconds for output; a still-running
recorder is reported and left intact, never killed by that startup deadline.

Screenshot calls `capture-screenshot` without arguments, retaining its original
smart slurp window/display/region selection. Recording calls
`capture-screenrecording --start-only` with only the explicitly enabled audio
flags. Text and color use `capture-text-extraction` and `hyprpicker -a`.
The menu provides no geometry or extra capture confirmation. Independent helper
geometry CLI support remains available to other callers.

Warm entry uses direct bounded IPC; only a confirmed missing instance enters
service-start/readiness recovery. Failed or timed-out IPC is not blindly replayed.
The cold path sends one explicit `capture open` after readiness, never a toggle.

```sh
# User-run only: opens the strip; a peer click or Enter hands off to the picker.
harmony-menu capture
# Fake helpers and offscreen controller/IPC, no capture or desktop input:
env -u WAYLAND_DISPLAY PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -p test_capture.py -v
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests/tst_capture.qml
```

Native `PanelWindow` requires Wayland, so actual monitor placement, Escape focus,
blur/no-animation rule adoption, and overlay-free capture handoff remain
manual desktop checks. No compositor reload or real capture is part of the tests.

## Native reminders

`harmony-menu reminder` and the existing `reminder-set` route open the same
root-owned reminder surface on the focused screen. Controls' leading Quiet
Set reminder entry opens that same surface on Controls' screen, closing Controls
on that frame. It is Reminder's only visible Harmony entry; existing keyboard
routes stay. Reminder is TBD for removal (owner call 7). Opening runs no helper.
Duration presets offer 5 (default), 10, 15, 30 minutes, and 1 hour. Custom reveals
the labelled numeric minutes field and focuses it. The shared draft-mode
selector is labelled “Remind me in”. Arrow keys navigate without wrapping;
Enter chooses, and Space chooses on a fresh release, without creating a
reminder. Escape closes the dropdown first.
Whole positive minutes and an optional plain-text message create the existing
`omarchy-reminder-*` transient systemd timer; the helper still delivers its
confirmation and critical reminder notifications. Leading zeroes are decimal.
The maximum duration comes from systemd's uint64 microsecond range, with room
reserved for the current timestamp, rather than an application-specific limit.

The shared Reminder header holds “More actions”, whose “Clear all reminders”
replaces the form with “Clear all pending reminders?”. Quiet Cancel takes
focus first, beside filled Clear all. Arrows switch the pair, Tab walks both,
and Escape restores focus to More actions. The replaced form's input region
stays reserved, and Clear all clears the just-closed menu item's bounds.
Set reminder is Priority at the leading edge; Quiet “Show reminders” trails
and explicitly invokes the existing notification list. Only Set reminder is
pending during creation: it refuses another press and shows “Setting…” after
the shared delay, without changing width. The draft remains editable. Busy
operations cannot be submitted twice. A confirmed create closes the surface;
failure or ambiguity keeps it open with the draft intact and “Reminder not
confirmed. Use Show reminders to check before retrying.” Show and Clear all
results stay in the surface. Escape at the root or clicking outside closes it without
cancelling an already dispatched operation. No bar
icon or launcher search provider is added. The shared catalogue supplies labels,
confirmation text, and action IDs.

Warm entry sends one bounded `reminder open` IPC request. Only missing-instance
status 255 enters the existing service-start/readiness recovery. Ambiguous errors
are never replayed. `HARMONY_REMINDER_NATIVE=0 harmony-menu reminder` selects the
legacy Walker menu. Helper service calls have five-second deadlines; the native
adapter bounds the whole operation to fifteen seconds. A creation timeout can
mean systemd accepted the timer: check Show reminders before retrying.

```sh
# User-run only, opens the surface:
harmony-menu reminder
# Fake helpers, offscreen controls and IPC routing only:
python3 -B -m unittest discover -s tests -p 'test_reminder*.py' -v
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests/tst_Reminder.qml
```

Actual monitor placement, outside-click handling, compositor blur/fade, and real
timer delivery remain manual checks. Tests create no real timer or notification.

## General verification

Bars map immediately according to bar IPC visibility. The bar chooses Top outside
fullscreen and Bottom for fullscreen or unknown state, via `OsdPlacement.fullscreen`.
Primary bars reserve 38px even under fullscreen; explicit hiding unmaps the host
and releases its reservation. No fullscreen helper or startup probe gates mapping.
Workspace switches ignore an active toplevel retained from another ordinary
workspace, so an empty or windowed destination restores Top before focus catches
up. An active special workspace still participates in fullscreen placement.
All OSD feedback uses one independent Overlay without promoting the bar; Hyprland
retains its exit image after immediate unmapping. OSD placement stays centered at
80% of screen height in normal, fullscreen, unknown and hidden-bar states.
Popovers retain their independent Overlay surfaces.

### Test runner

`bash tests/run_tests.sh [fast|slow|gates|all|lint]`, `group <name>... [fast|slow|all]` and
`profile [<group>|<file>]...`, from `harmony-panel`, run the panel, `components` and `dmenu` suites. Each QML or Python file runs in
its own process, one at a time, under the isolation wrapper (no `WAYLAND_DISPLAY`,
`HYPRLAND_INSTANCE_SIGNATURE` or `HARMONY_*`) with `/usr/bin` ahead of the mise shims on `PATH`,
and the runner prints the seconds each file took and each group took. The per-file commands
below stay valid. The dmenu QML files run on the software backend and again on RHI, because some
of their tests skip on the software backend.

| Command | Runs | Wall time |
|---|---|---|
| `fast` (default) | lint, then every test that `tests/tiers.txt` does not list | 75 s |
| `slow` | the tests listed in `tests/tiers.txt` | 450 s |
| `group <name>... [fast\|slow\|all]` | the tests of those groups of `tests/groups.txt`: fast ones unless the last word says otherwise; the name `lint` adds the linters | 1 to 6 s per group, `components` 10 s |
| `groups` | each group with its file count | 0 s |
| `profile [<group>\|<file>]...` | those groups and files (every file when none is named), whole, timing each test, then the lines to add to `tests/tiers.txt` | the files' own time, 540 s for all |
| `lint` | `qmllint` on the panel and dmenu QML, plus the Bluetooth `qmlformat` diff | 8 s |
| `gates` | the six `tests/check_*_panel.sh` scripts, which re-run files that `fast` and `slow` cover | 98 s |
| `all` | lint, every test file whole, then the gates | about 650 s |

Times are wall clock on the development machine at a load average of 3 to 4, measured October 15,
2026. A test is slow when it waits for real frames, pixels or the clock: rendering, animation, a
real timeout, a private Quickshell. `tests/tiers.txt` lists the slow tests by file when the whole
file is slow and by test name (`Suite::test` for QML, `module.Class.test` for Python) otherwise;
everything else is fast, so a new test is fast until it is listed: `profile <file>` prints the lines
to add for tests of 200 ms or more, and the listed tests that now take under 100 ms (timings move
with the machine's load, so leave a test near a threshold where it is). `tests/groups.txt` puts every
test file in one area group, by glob, so a new `tst_AudioFoo.qml` joins `audio` without an edit;
the runner warns about a file in no group and fails on a pattern that matches nothing. While
working, run `bash tests/run_tests.sh group lint audio`; before committing, `group audio all`.

`tests/known-red.txt` lists the failing tests that predate the runner, one name per line:
`Suite::test` for QML, `module.Class.test` for Python, `lint:<file>: <warning>` for lint. The
runner exits non-zero only for a failing test that file does not list and prints it as
`NEW RED:`. A listed test that passes is printed as `NOW GREEN (remove from known-red.txt):`.
`RUN_TESTS_TIMEOUT` sets the seconds allowed per file (default 300) and `RUN_TESTS_LOG_DIR`
keeps every log in that directory; by default only failing files keep theirs, under `/tmp`.

Panel lint uses `python3 -B tests/qmllint.py -W 0 <files>` for focused checks
and all six gates. It supplies the shared singleton qmldir and creates a
temporary import tree from installed Quickshell metadata. Qt 6.12 resolves
opaque forward declarations ahead of the core definitions for `Margins`,
`PendingRegion`, `QuickshellScreenInfo`, and `UntypedObjectModel`; the helper
removes only those duplicate stubs after verifying the concrete members exist.
Installed files and runtime imports are unchanged, and the temporary tree is
cleaned up on exit. No warning category is disabled. The helper's tests verify
that unrelated opaque types survive and unknown members still fail strict lint.

Focused offline regression checks (no live compositor or mapped surfaces):

```sh
env -u WAYLAND_DISPLAY python3 -B -m unittest discover -s tests -p test_osd_surface.py -v
# Complete viewport captures: all four edges, RGB/alpha, Qt DPR 1/1.25/4:3/1.5/2
# (including the monitor's reported 1.3333334 scale):
env -u WAYLAND_DISPLAY python3 -B -m unittest discover -s tests -p test_osd_edges.py -v
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests/tst_OsdPresentation.qml
```

Reloading over an existing fullscreen app and actual multi-monitor layer ordering
remain user-run compositor checks.

Tray grid and production menu-source adapter fixtures (stub QsMenuOpener, no live
tray activation, DBus service or desktop input):

```sh
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests/tst_TrayGrid.qml
env -u WAYLAND_DISPLAY python3 -B -m unittest discover -s tests -p test_tray_source.py -v
env -u WAYLAND_DISPLAY python3 -B -m unittest discover -s tests -p test_bar_spacing.py -v
```

Decision: `~/Developer/memory/decisions/20261015-harmony-tray-in-bar-popover.md`.
The keyboard route and actual installed wrapper have isolated class B fixtures:
run `test_tray_routing_native.py` and `test_tray_entry.py` under the isolation
wrapper with `dbus-run-session`. The wrapper fixture uses fake-only PATH lookup.
`tst_TrayStrip.qml` covers quiet first-cell focus and pointer reopening;
`test_popup_animation.py` covers one-shot keyboard reset and close cancellation.
Native compositor focus, monitor routing and V30 remain owner-run checks.
Qt 6.11's `qmlformat` rejects fixture declarations named `id` (native tray and
audio-node properties), including the legacy tray fixture and `tst_AudioMenu.qml`.
Production QML formats normally; these fixtures are verified by `qmllint` and the
offscreen runners.

Qt 6 formatting and lint pass, with narrow documented suppressions for Quickshell
metadata qmllint cannot use (the installed qmltypes export `PanelWindow` with
`isCreatable: false` and define `Anchors` and `Margins`, but only reference
`QProcess::ExitStatus` without defining it).
[native-v0.3.1: /usr/lib/qt6/qml/Quickshell/_Window/quickshell-window.qmltypes:12,134-140;
/usr/lib/qt6/qml/Quickshell/quickshell-core.qmltypes:615;
/usr/lib/qt6/qml/Quickshell/Io/quickshell-io.qmltypes:144,160; source not needed for metadata; owner check not needed]
Offscreen tests use fake state to verify controls, alignment, and shared-menu
switching. `components/PanelPopupFrame.qml` lets them exercise the actual clipped viewport,
scrollbar gutters and top/bottom padding without loading Quickshell or services.
The optional layer-geometry test uses a private Quickshell instance connected to
Wayland with both panels hidden; the headless command below skips it. Its scratch
entrypoint imports `"." as Panel`, with production QML/JS files and the shared
directory symlinked into its virtual root. It checks cold load and a file-triggered
reload without loading the real shell or service state.

Keep `components -> ../components` inside this configuration root and retain the
canonical sibling directory. Production imports use `components` and
`components/PanelStyle.js`; escaping `../components` imports fail in Quickshell.
Native Qt Quick Test can still resolve physical relative paths; panel tests use
`../components` through the consumer-local link.
Actual pointer routing/dismissal, live battery/network readings, and device
actions require desktop verification.

```sh
python3 -B tests/qmllint.py -W 0 *.qml components/*.qml tests/*.qml components/tests/*.qml
env -u WAYLAND_DISPLAY python3 -B -m unittest discover -s tests -p test_header_optical.py -v
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input ../components/tests
env -u WAYLAND_DISPLAY PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -p 'test_*.py'
# Session entrypoint, bounded IPC and fake controller/actions, no mapped surface:
env -u WAYLAND_DISPLAY PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -p 'test_session*.py' -v
# Direct toggle backend: fake services on private buses, no desktop actions:
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -p test_toggle_monitor.py -v
# Hidden QML controller with a fake persistent helper, no real service access:
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -p test_dnd_native.py -v
# Idle legacy adoption, local toggles and persistent reload, no mapped surface or real services:
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -p test_idle_native.py -v
# Idle lock acquisition, release and retry with fake logind/private buses and headless QML:
env -u WAYLAND_DISPLAY PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -p 'test_idle_inhibit*.py' -v
# With an existing Wayland connection, hidden cold-load/reload check:
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -p test_popup_anchor.py -v
# Read-only workspace subscription, hidden cold load and reload:
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -p test_workspace_native.py -v
# Hidden live settings: valid/invalid saves, atomic rename, deletion and stable hosts:
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -p test_settings_native.py -v
# Live container corner roundtrip; continuous controls, geometry and blur remain fixed:
env -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests/tst_CornerSettings.qml
# Real bar IPC against two hidden hosts, with fake popup ownership:
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -p test_bar_visibility_native.py -v
```

1. Compare both icons against Waybar. Hover details are not drawn here; each
   button's accessible description carries the status.
2. Change output volume and input/output mute externally; verify immediate updates.
3. Right-click each icon; verify the corresponding device mute changes in Waybar.
4. Change default input/output devices; verify details and mute actions follow them.
5. Disconnect a default device; verify fallback to the new default or `?`, not stale controls.
6. When convenient, restart the audio service and verify recovery. This can interrupt audio.
7. Open both popovers separately; verify the device list starts collapsed and
   slider/mute changes target the correct input or output.
8. Check Escape, outside clicks, and clicking the same panel icon again.
9. Select a device from the expanded list; verify the actual default and checkmark
   change. The preference is a PipeWire hint, so policy can reject it.
10. Use Mixer and inspect terminal logs for failures.
11. Check comparison geometry: the panel uses Top outside fullscreen and Bottom
    for fullscreen or unknown state, at y=36 with height 38, while only
    Waybar's 36px row remains reserved on every monitor.
12. Compare battery and network details with existing tools; switch among all
    four popovers and verify their anchors, Escape, and outside-click dismissal.
13. Verify cold load and reload retain Custom icons; middle-click does not switch them.
14. When convenient, test Wi-Fi controls, power-profile selection, and battery
     notifications explicitly. These actions can change device state.
15. Open audio Applications with an application playing or recording. Verify its slider
    remains interactive through live volume feedback and its row disappears when
    the stream ends. Open Mixer from the same section.

PipeWire state is subscribed through trackers for default devices and application
streams, not polled. Stream delegates retain their controls through volume feedback.
Device readiness gates reads and mute writes. PipeWire connection failures are
reported by Quickshell; visible unavailable state also covers startup and disconnects.

## Dictation

The integration defaults off. Set `dictation.enabled` to `true` in
`~/.config/harmony-panel/settings.json` to enable the root worker live. Omitting it
or setting it to `false` starts no dictation worker, command, audio operation, or service.
Even when enabled, observation alone
never records or restarts anything. A missing `voxtype` quietly hides settings and
makes dictation IPC return false. After installing Voxtype, toggle this setting off
and on to create a new worker; it does not discover or install executables dynamically.

One root-owned `DictationState.qml` and `dictation_worker.py` serve every screen,
independently of popup lifetime. `DictationRouting.qml` exposes `start`, `stop`,
`toggle`, `available`, and read-only `settingsAvailable`. Action calls return admission, not proof of capture; status
observation supplies that proof. `dictation.sh` is a bounded shell/Quickshell IPC
client, with no per-key Python startup, service-start recovery, or action replay.
`HARMONY_PANEL_CONFIG` can select an explicit configuration path for the client.

Dictation is the microphone popup's last group, after Applications, under a quiet
disclosure. Model and Language form one group; Input and Output form another.
Quiet labels sit above filled request selectors. A field with only its configured
choice is a reading in the same geometry. Whisper offers language presets.
Parakeet language is always a reading: English for Unified English and v2,
Automatic for the two known v3 models, Unknown for an unlisted model.
With Parakeet streaming enabled, only the known compatible
`parakeet-unified-en-0.6b` model is offered; other installed models are excluded.
Selections queue automatically with a 500ms debounce while waiting to write.
Once a write or restart confirmation is in flight, further settings requests are
refused without changing that batch or its failure line. Closing the popup does
not cancel queued choices. Choosing the configured value back cancels its queued
key immediately unless a restart is owed or fenced. Configured, pending, and applied values stay distinct;
initial file readback is never described as the running daemon's configuration.
Custom model paths and non-preset language lists remain readable but are not offered
as new selections. No model download, engine change, secret field, Save button, or
manual restart control is included.

The worker serializes CLI calls, polls status once per second when idle and twice
per second while active (four times per second while awaiting a record transition),
and refreshes capability/inventory data every 30 seconds. Record requests wake the
worker immediately, expire after five seconds, and never replay after a crash.
Start/stop ordering waits for observed transitions; an ambiguous start inhibits
configuration restart. Settings wait for fresh idle dictation and idle meeting state.
Paused meetings also block writes and restart. Unsupported meeting output fails
closed. The worker validates the CLI's text result against its runtime meeting-state
file, because v1.1.0's meeting CLI alone treats unreadable/empty files as idle.

Worker snapshots report settings failures separately as `settingsError`; the
controller's settings feedback reads that channel, not recording outcomes.
Legacy `error` codes remain for older controllers. `waitingFor` identifies dictation, meeting, or service
gates, and `inFlight` retains batch keys through fenced restart recovery. Meetings
keep the phase queued without intermediate applying snapshots. Activity detected
between writes requeues the batch with any owed restart preserved; failed apply
and failed disk readback clear queued intent so capability discovery can recover.

The controller holds each field's prior readback through pending and in-flight
snapshots. Peer fields report "Restarting dictation…" during writes and confirmation;
a fenced restart blocks every field with its failure reason. Refused in-flight
choices add no settings failure. Losing a pending or unsettled request leaves
"Settings not confirmed." after recovery, until the next choice; requests never
replay. Optional new worker fields default empty when an older worker is used.
Per-key request IDs preserve newer local choices through earlier acknowledgements;
acknowledged refusals clear their holds, and worker loss clears all admissions.

The group is included only when settings are available at opening. Once included,
it stays through worker loss until the popup closes; a later arrival waits for the
next opening. Lost worker state shows "Dictation unavailable." under the retained
trigger; unavailable settings on a live worker keep fields in place as Unknown.
A single line outside the disclosure body shows a settings failure, wait reason,
restart blocking reason, or unavailability, even while collapsed. Failures omit
retry instructions while settings cannot be selected. Recording outcomes never
enter this line. Pending dots appear after the shared delay, and blocked peers
refuse from the first frame, dim after that delay, and remain Tab stops. Values
jump on confirmation; closing the popup cancels nothing. Escape in the body with
no choice list open collapses it and restores trigger focus.

Writable keys follow the active engine: `whisper.model` and `whisper.language`, or
`parakeet.model`, plus `audio.device` and `output.mode`. There is no
`parakeet.language` setting. Requests carry their initiating engine; external config
changes discard queued intentions and refresh capabilities without replay.
Before each write the worker checks the full config fingerprint and
fresh activity, then uses `config set` and per-key JSON readback. It restarts only
the matching active user `voxtype.service`, then requires a new service PID, idle
status, and matching config readback before marking values applied. The PID must
match Voxtype's runtime lock. Different service config paths, unsupported service
arguments, or mismatched `VOXTYPE_*`/config/runtime environment reject mutation.
The standard `voxtype -q daemon` unit is supported. Custom service launchers may
need separate contract work.

Partial writes retain pending intent and show actual disk readback, without claiming
applied settings or automatically repeating failed writes. Reselecting retries a
failed config batch. A timed-out restart may still have a systemd job in progress:
the worker fences record/config dispatch and only observes recovery, without another
restart. Pending selections survive popup closure but not worker/panel restart.
Interrupted actions are not replayed. External config changes invalidate applied
readback on the next inventory refresh. External record/config callers remain outside
this worker's serialization; the CLI has no cross-writer transaction/lock, so the
fingerprint check cannot close an external write between check and mutation.

Commands have three-second deadlines (ten seconds for the restart client), bounded
stdout, discarded native stderr, and child-process-group cleanup. SIGTERM, stdin
closure, and parent loss stop the worker. QML uses a 90-second response watchdog,
SIGTERM/SIGKILL escalation, and five-second recovery without replay. Only allowlisted
diagnostic codes enter panel logs. Whole schema payloads, native stderr, config
contents, and meeting IDs are never logged.

Production bar has no Dictation indicator. Recording feedback remains separate
from settings feedback, and clock centering/collision handling does not depend on
Dictation state. Existing microphone artwork and corner/screen-recording behavior
remain independent.

Contract inspected via `gh api` at upstream **v1.1.0**:
[schema](https://github.com/peteonrails/voxtype/blob/v1.1.0/src/config/schema.rs),
[get](https://github.com/peteonrails/voxtype/blob/v1.1.0/src/app/config_get.rs),
[set](https://github.com/peteonrails/voxtype/blob/v1.1.0/src/app/config_set.rs),
[inventory](https://github.com/peteonrails/voxtype/blob/v1.1.0/src/app/info.rs),
[status](https://github.com/peteonrails/voxtype/blob/v1.1.0/src/status_json.rs),
[meeting](https://github.com/peteonrails/voxtype/blob/v1.1.0/src/app/meeting.rs), and
[writer](https://github.com/peteonrails/voxtype/blob/v1.1.0/src/tui/config_editor.rs).
Schema version 1 and a stable 1.x CLI version at least 1.1.0 are required for settings;
all four keys must advertise the inspected types/sources and restart requirement.
Older/unsupported configuration interfaces retain status and recording when those
commands work. This scope supports local Whisper, not remote engines.

### Prepared bindings and activation

Omarchy v4 uses F9 press/release for push-to-talk and Super+Ctrl+X for toggle.
The 2026-10-06 source-install check found neither key in 198 active Hyprland bindings.
Super+X remains Universal cut. Recheck conflicts before adding bindings.
These examples use the installed native Lua API (`hl.bind`, `hl.dsp.exec_cmd`,
and `HL.BindOptions.release` in `/usr/share/hypr/stubs/hl.meta.lua`). The selected
bindings are installed in `~/.config/hypr/bindings/bindings.lua`:

```lua
local dictation = "bash ~/.config/quickshell/harmony-panel/dictation.sh "
-- Push-to-talk: one press and one release, no repeating or locked binding.
local dictationHeld = false
hl.bind("SUPER + F9", function()
  if dictationHeld then return end
  dictationHeld = true
  hl.dispatch(hl.dsp.exec_cmd(dictation .. "start"))
end,
  { description = "Start dictation" })
-- Release remains matched and unshadowed if Super is released first.
hl.bind("F9", function()
  if not dictationHeld then return end
  dictationHeld = false
  hl.dispatch(hl.dsp.exec_cmd(dictation .. "stop"))
end,
  { release = true, ignore_mods = true, transparent = true, non_consuming = true,
    description = "Stop dictation" })
-- Toggle can coexist with push-to-talk.
hl.bind("CTRL + ALT + SHIFT + SUPER + F9", hl.dsp.exec_cmd(dictation .. "toggle"),
  { description = "Toggle dictation" })
```

Before activation, verify the installed Voxtype version, local model, output
dependencies, configuration, and user-service contract. Source installation does
not enable or start Voxtype. Once those checks pass, the user can start the verified
service with `systemctl --user start voxtype.service`, then merge this option into
`~/.config/harmony-panel/settings.json`, preserving the other settings:

```json
{"dictation": {"enabled": true}}
```

The validated settings snapshot updates the worker lifetime without a panel or
service restart. The boolean defaults to `false`; invalid saves retain the last
valid snapshot. Initial enable only observes status and inventories, never records
or restarts Voxtype. Config writes/restarts still require an explicit menu selection.
To roll back, set `dictation.enabled` to `false` (or remove the option in a valid
save). This closes the worker and drops pending intentions without replay. It does
not stop an already-running Voxtype daemon or capture. The local user settings
enable integration for manual testing; actual capture remains user-controlled.

Run from the `harmony-panel` directory. These tests use injected adapters,
fake executables, offscreen menus and private IPC fixtures, with no real recording,
service restart, compositor reload, or full production-shell launch:

```sh
PATH=/usr/bin:/bin /usr/bin/python3 -B -m unittest discover -s tests -p 'test_dictation_*.py' -v
env -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests/tst_Dictation.qml
/usr/lib/qt6/bin/qmllint -W 0 -I /usr/lib/qt6/qml DictationState.qml DictationRouting.qml DictationIndicator.qml DictationSettings.qml AudioMenu.qml AudioButton.qml PanelInstance.qml shell.qml tests/tst_Dictation.qml
/usr/bin/bash -n dictation.sh
/usr/bin/shellcheck dictation.sh
PATH=/usr/bin:/bin /usr/bin/bash tests/check_audio_panel.sh
```

Live capture/transcription/output, service startup and custom overrides, native focus,
scaling, dropdown masks, and physical multi-screen behavior remain unverified and
user-controlled. Decision:
`~/Developer/memory/decisions/20261006-serialize-dictation-through-persistent-worker.md`.

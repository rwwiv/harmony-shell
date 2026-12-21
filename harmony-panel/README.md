# Harmony panel

Standalone Quickshell 0.3.1 configuration. Manual launches use comparison mode;
the prepared systemd unit enables primary-panel mode when the user activates it.
Status monitoring is read-only; controls change settings only on explicit use.

The supported entrypoints are `../panel.qml` and `../notifications.qml`, sharing
the parent Quickshell configuration root while running as independent processes.
This directory holds implementation and helper files; `PanelShell.qml` owns the
shell composition. Helper paths are injected from the entrypoints so they do not
depend on the process working directory.

Installed QML, JavaScript and assets live in `$XDG_DATA_HOME/harmony`
(`~/.local/share/harmony` by default); executable helpers and sibling Python
modules live in `~/.local/lib/harmony/harmony-panel`. `panelDirectory` is the
resource directory; `helperDirectory` is the executable directory. A checkout
keeps helpers beside its QML, so `quickshell --path "$PWD/panel.qml"` runs from
source. Installed trees contain copies, not deployment symlinks.

Configuration lives in `$XDG_CONFIG_HOME/harmony`, persistent state in
`$XDG_STATE_HOME/harmony`, and login-only files in `$XDG_RUNTIME_DIR/harmony`.
Changing these defaults does not migrate user files. `HARMONY_SHARE_ROOT` and
`HARMONY_HELPER_ROOT` override the two installation roots; `HARMONY_PANEL_CONFIG`
overrides the panel IPC selector for source runs. QML's notification
selector stays relative to its entrypoint resource root.

Launch from a terminal:

```sh
quickshell --no-duplicate --path ~/.local/share/harmony/panel.qml
```

A full-width, 38-logical-pixel-high bar appears directly below
Waybar on every Quickshell screen, with no outer gap or horizontal frame padding.
This temporary comparison layout reserves no desktop space. Normal
exclusion respects Waybar's existing reservation without hardcoding its height;
the bar stays on Top above ordinary application windows. Hyprland manages its
fullscreen visibility and fades; QS does not switch its layer or opacity.
Each screen owns its bar, same-screen popover and keyboard focus handoff;
collectors and command runners are shared at the shell root. Only one bar
popover is open globally: switching
screens closes the old popup before opening the new one, and removing its screen
clears ownership. Screen additions/removals follow `Quickshell.screens`. Historical
hidden fixtures covered screen binding and reloads; physical hotplug and cross-monitor input
routing still require desktop verification. Stop it with Ctrl+C in that terminal.
The native host, half-opacity background, and input region span the screen with
opposing horizontal anchors. Status icons stay right-aligned, the clock stays
screen-centered, and workspace buttons stay left-aligned. Tray icons open from
their bar module. Native and background widths stay stable through
content changes and animation endpoints. Popup palettes support live semantic
configuration with Zenbones defaults and optional accent emphasis.

The shared status popover uses a fixed-height native window so disclosures can
grow without resizing it. Its input mask covers only the card and menus.

### Controls and bar layout

Controls starts with display brightness when available. While Controls is open,
the slider follows changes to the internal backlight, including keyboard changes.
Below it are Keep awake and Dark style. Select the CPU and memory summary in
the footer for weather and system readings. The power icon opens a session
dropdown with the account and host inside. It uses the same action groups and
confirmations as the Session overlay. Do not disturb lives in history.
By default the right group reads Tray (when registered) · Tailscale · Launcher (opt-in) ·
Tunnels (when available) · Bluetooth · Network · Microphone · Volume · Notifications · Battery ·
和. Bluetooth and Tailscale open from their own bar modules.

Ctrl+drag a right-hand module to move it. Release to save across all displays,
or press Escape to cancel. If Ctrl is ignored with popups closed, make sure the
updated [Hyprland integration](../docs/INTEGRATIONS.md#hyprland) is loaded.
Hidden modules keep their slots. Drag the Tray
button, not an individual app, to move the whole inline tray. Workspaces,
the clock and Now Playing stay fixed.

The order lives in `$XDG_STATE_HOME/harmony/panel-order.json` (default
`~/.local/state/harmony/panel-order.json`), separate from `settings.json`.
Set `panel.reorderModules` to `false` to disable dragging and use the default
layout without losing your order. To reset the saved order:

```sh
quickshell ipc --path ~/.local/share/harmony/panel.qml call -- bar resetOrder
```

`true` means the request was accepted. If saving fails, the panel restores
the previous order and logs the error.

The module that owns an open popup gets a short underline. Set
`panel.activeUnderline` to `false` to hide it. Rest the pointer on a module
for 1.5 seconds to see its hint. `panel.hintDelayMs` accepts 0–10000 ms;
0 disables hints. Moving or pressing the pointer restarts the wait. Hints
stay hidden while dragging, using a popup or viewing notification history.

Switching between nearby modules moves the open popup to its new owner and
adapts its height. A different popup width or a jump over 360px starts a fresh
entrance instead. Set `panel.popupContinuity` to `false` to always use a fresh
entrance.

The watched `appearance.popup` settings contract below is the theme-engine input;
no theme-switch hook or additional daemon is installed. Preserve other settings
when generating its palette. Accent emphasis defaults on and affects active modes,
not independent semantic status dots or launcher/OSD silhouettes.

### Systemd cutover

`harmony-shell.service` follows the graphical-session lifecycle. Its
coordinator starts the primary panel and wallpaper in parallel and restarts
failed residents independently. The primary panel reserves bar space; manual
comparison mode does not. The UWSM session environment export stays in place.

Run these commands yourself, in order. Stop the existing comparison instance
before enabling the service so `--no-duplicate` cannot leave it unsupervised.
If no comparison instance is running, skip the `quickshell kill` command.

```sh
systemd-analyze --user verify ~/.config/systemd/user/harmony-shell.service
systemctl --user daemon-reload
quickshell kill --path ~/.local/share/harmony/panel.qml
systemctl --user disable --now waybar.service
systemctl --user enable --now harmony-shell.service
systemctl --user status harmony-shell.service --no-pager
journalctl --user -u harmony-shell.service -b -n 50 --no-pager
```

Check one top row, 36px reserved space on every monitor, popup alignment, and
the recording indicator with a recording you start and stop yourself.
Rollback:

```sh
systemctl --user disable --now harmony-shell.service
systemctl --user enable --now waybar.service
```

Existing `restart-waybar` directly launches Waybar, bypassing its disabled unit;
avoid that helper after cutover. Waybar reload/output keybindings still target Waybar.
For a panel-only restart, send
`systemctl --user kill --kill-whom=main --signal=SIGUSR1 harmony-shell.service`.

### Calendar events

The clock opens a six-week month grid beside a read-only Google Calendar agenda.
The agenda starts on the selected day, then shows days with events within the
next three weeks, limited to the fetched range. Event colors come from Google
Calendar. Clicking a linked event opens its video meeting or Google Calendar
event page. Harmony never creates, edits or deletes events.

Add a Google account in GNOME Online Accounts and enable Calendar for that
account. In Google Calendar's web sidebar, tick the calendars you want to see.
Harmony reads selected, non-hidden calendars across enabled Google accounts and
omits cancelled events and invitations you've declined. If the agenda asks you
to sign in or reports no calendars, use **Open Online Accounts** to open the
settings app (`gnome-online-accounts-gtk`).

`harmony-menu calendar` sends `calendar toggle` to the running panel:

```sh
quickshell ipc --path ~/.local/share/harmony/panel.qml call -- calendar toggle
```

The shortcut opens on the focused screen (or the first screen) and focuses
today. Calling it again closes Calendar. **Go to today** appears beside month
navigation when another day is selected. Pointer month navigation fades the
grid and agenda together by default; `appearance.calendarMonthFadeTogether: false`
keeps the agenda opaque. Keyboard navigation skips the fade.

The panel-owned `google_calendar_monitor.py` worker uses PyGObject (`Gio` and
`GLib`) to obtain an existing OAuth token from GNOME Online Accounts, then reads
the Google Calendar API directly. Google expands recurring events; the worker
maps timed events to local time and preserves all-day dates. Harmony keeps
tokens and event snapshots in memory and sends only fixed diagnostic codes to
the journal.

The worker receives six-week range requests over stdin and returns V2 snapshots.
It prefetches up to two neighboring grids after serving the visible range and
refreshes the active range about every five minutes. The panel can show held
ranges immediately while the worker fetches updates. A failed refresh can keep
held events with a status; a worker exit clears them. The agenda doesn't mark
unread days as empty, and background row changes wait while the pointer is over
the agenda or within 16px of it. Navigation replies bypass that hold.

Set `HARMONY_CALENDAR_EVENTS=0` in the panel service environment for date-only
mode. This disables the worker and agenda.

### Show/hide

**Super+Shift+Space** (Toggle top bar) toggles Harmony on every monitor through
one root-owned IPC target. The panel must already be running:

```sh
quickshell ipc --path ~/.local/share/harmony/panel.qml call -- bar toggle
quickshell ipc --path ~/.local/share/harmony/panel.qml call -- bar hide
quickshell ipc --path ~/.local/share/harmony/panel.qml call -- bar show
quickshell ipc --path ~/.local/share/harmony/panel.qml call -- bar visible
```

The `--` keeps Quickshell 0.3.1 from interpreting the `show` method as its CLI
subcommand. `visible` reports the shared requested visibility. Hiding closes the current
popup, including tray context menus, and releases its focus grab before unmapping
the bars. Explicit hiding releases the primary mode's 38px reservation;
showing restores it. Fullscreen visibility changes keep it intact. Services stay
alive; showing does not reopen a popup or request focus. Repeated show/hide calls
are harmless. Visibility is transient and starts shown on process startup.
If IPC cannot find an instance, inspect `systemctl --user status harmony-shell.service`
and `quickshell ipc --path ~/.local/share/harmony/panel.qml show`; the keybind
does not launch another instance.

### Native OSD

Native feedback runs in primary-panel mode (`HARMONY_PANEL_PRIMARY=1`, set by
the panel service). Audio, brightness and media bindings can publish through
the Harmony Lua module without spawning an IPC client. Other callers can use
the resident OSD IPC. No compatibility scripts, external OSD
server, or opt-in marker are required. Manual comparison bars do not admit
screen-global feedback.

Readiness can be checked without presenting feedback:

```sh
quickshell ipc --path ~/.local/share/harmony/panel.qml call -- osd ready
```

The Harmony Lua integration does not set OSD blur or fade rules. These effects
depend on your compositor configuration.
Source changes do not implicitly restart services or reconfigure keybindings.

Bars stay on Top with a fixed 38px native surface and input region. Hyprland
controls fullscreen visibility; no QS layer transition or opacity change is
involved. Unlike Bottom, Top avoids invalidating Hyprland's background blur
cache on every bar commit during normal desktop use.
Primary bars reserve 38px; comparison bars reserve nothing and do not admit native
feedback. Clock, workspaces, indicators and popover placement use the same height.

Each screen has one normally unmapped 300×44 logical-pixel Overlay host for all feedback.
Feedback is horizontally centered, with its center at 90% of the screen's logical
height, independent of bar visibility and fullscreen state.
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
ThinkPad keyboard backlights use hardware change events directly, so firmware
Auto appears as `Auto` rather than a level. Other keyboards retain UPower
observation. A manual adjustment exits Auto: Up or Cycle selects Low, Down
selects Off.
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
remain unmapped. Historical service-free previews defaulted to the baseline unless supplied a scale.

Baseline icons are 24.2px, padding/gaps 13.2px and the track 232.35×4.4px.
The combined multiplier scales these together with message text; text pixel sizes
round to integers without a post-render transform.
The historical `osdScale = 1.1` height/content shaping stays independent. Native
dimensions and the presentation clip round up together; fractional paint is centered
inside that viewport rather than using a narrower fractional clip.
The bar host, reservation and input stay 38px.

`OsdPlacement.js` owns the `centerY = 0.9` placement token. Top margin is
`round(screen.height * centerY - hostHeight / 2)`, clamped to an 8px edge inset
(reduced on tiny screens). Coordinates are screen-local logical pixels: a
1536×960 screen places its 44px host at y=842, center y=864.
The focused monitor is sampled per event, with first
screen fallback when focus is unknown. Explicit stale monitor names are rejected.
Monitor removal cancels pending feedback. Passive service changes never open or
move an OSD. Physical hotplug and compositor fullscreen placement still need
desktop verification.

New events restart the 1200ms inactivity timer. Motion matches the actual
launcher: `dmenu/LauncherSurface.qml` keeps content opaque
and stationary; `integrations/hyprland/harmony.lua` selects compositor `fade`.
Both use inherited `fadeLayersIn` speed 1.79 (179ms) and `fadeLayersOut` speed
1.39 (139ms), with `almostLinear` cubic Bézier (0.5, 0.5, 0.75, 1).
There is no QML opening or exit animation, translation or control delay. Logical
close immediately unmaps; Hyprland retains the complete outgoing image for its
fade. Updates while open change the reading immediately. `attached` and
`standalone` are historical state names; both now use the same detached placement.
The OSD unmaps on expiry; bar geometry and stacking
never change for feedback. OSD placement and application transitions are not
compositor-atomic.

Historical `test_osd_surface.py` rendered the production bar contents in an offscreen
Quickshell floating host with the OSD paint adapted into the same capture canvas,
asserting fixed bar geometry and Top layering across fullscreen transitions, passive Overlay contracts,
placement, immediate unmapping and the entire extension alpha field. It did not prove
Wayland blur, fades or pointer routing. Historical `tst_OsdPresentation.qml` covered
ownership, unmapping, stationary content and live palette changes. Both were
removed with the suite; their results do not verify the current source. User verification
must check fractional scaling, click-through, unchanged application geometry and
fullscreen handoff. Activate this placement change yourself with
`systemctl --user kill --kill-whom=main --signal=SIGUSR1 harmony-shell.service`.
No new environment setting is required.

Disabling `animationsEnabled` selects the `harmony-osd-static` namespace
instead of `harmony-osd`. Harmony's Hyprland integration disables compositor
transitions for the static namespace.
Changing the setting replaces only the passive OSD host.
Fullscreen feedback temporarily prevents direct scanout; unmapping
restores eligibility, subject to the compositor's other constraints.

Native volume and display bindings publish one compositor event without process
startup. The resident uses the same admission and readback for events and direct
IPC; `accepted` in an IPC reply does not confirm hardware success. Initial audio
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

The resident uses `wpctl` for audio-key writes and final readback. Its volume
setter normalizes channels to the requested level. Feedback does not treat an
optimistic local value as confirmed.

`+0` is presentation-only. Mute helpers remain sole owners of their synchronous
toggle and hardware LED logic, then enter the one-call read-only path without
recursive readiness checks. Internal brightness uses one bounded hardware
command and one feedback IPC; fallback after that write is presentation-only.
`uni-brightness` uses `/usr/bin/python3` and retains focused-monitor and DDC
selection. It reads the current level, writes with `ddcutil-service` verification,
then displays the verified target without a redundant hardware read.
DDC hardware can still dominate latency. Zero remains zero, and DDC at a limit
refreshes feedback without rewriting the value.

The resident media observer makes one native MPRIS request and shows feedback
only after confirming playback state or track change.
The pill shows artwork, not track metadata. A failed or unconfirmed request
does not replay the action.

Do not adjust actual audio, brightness, media playback or input devices as
automated verification. Live layer placement,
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
`~/.config/harmony/settings.json`, without restarting a service; the
existing file watcher applies valid saves. The old `Waybar` selection label
remains an alias for this editor route for menu extensions, but is no longer
displayed. There was no direct `harmony-menu waybar` CLI route.
Audio, Wifi, and Bluetooth retain their existing launcher helpers.

Static wrapper syntax check (no desktop connection or actual editor):

```sh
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
`harmony-shell.service` if needed, wait up to five seconds for readiness, then
send one `session toggle`. Recovery IPC calls have two-second deadlines and the
service start request has a three-second deadline. Unacknowledged replies,
timeouts, and other client failures report to stderr without replaying a toggle,
a Walker fallback, or another standalone shell instance. Set
`HARMONY_SESSION_FAST_PATH=0` to use Python recovery directly. Direct `system` and
`session` routes reject extra arguments before IPC. For an already-running panel,
the direct commands are:

```sh
quickshell ipc --path ~/.local/share/harmony/panel.qml call -- session ready
quickshell ipc --path ~/.local/share/harmony/panel.qml call -- session toggle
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
and takes a native focus grab after the first submitted frame. Session retains
keyboard focus on pointer exit and across confirmation layout changes. An
outside press clears the grab and dismisses Session; Harmony does not replay
the press. Closing releases input immediately.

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

For a native focus check, open Session, move the pointer onto another window
without clicking, and press Escape. Repeat in a confirmation without accepting
it: the first Escape should return to the initiating action and the second
should close Session. Reopen and verify that an outside click dismisses it.
Live centering, multi-monitor focus, cold service start, and actual session
effects remain manual checks. Do not run real session actions as automated tests.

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
a 12px center inset in historical measurements; the battery-error fixture kept 14px. The 2px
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
centre and a 1.5px attention border, named "Recording status unknown", and logs
diagnostics. Unknown state is passive: it never stops a recording or opens a menu.
The clock hides if adjacent groups would overlap it; the recording indicator
keeps its corner position rather than disappearing when the bar gets crowded.

While recording is confirmed active, click, Space, or Enter runs only
a current-user `pkill --signal SIGINT` request matching the recorder executable;
confirmed idle does nothing. The request has a three-second deadline. Harmony
does not finalize video, normalize audio, or manage the encoder's output.

Battery yields only its trailing pointer padding while the recording target is
visible. Its label reservation, icon position, and the row layout stay fixed.
An action-error marker uses its own visible ink boundary plus the same 2px gap.
If Battery is hidden or reordered, the target starts after the rightmost module's
hitbox instead. Configured insets retain the same screen-edge endpoint. DND and
Keep awake have no independent actions.
Colors are opaque muted red `#F07083`, purple `#B28FE8`, and green `#95BE6A`.

Bar buttons expose focus and explicit Return/Enter/Space activation, but the native
bar still inherits `WlrLayershell.keyboardFocus: None`. Historical offscreen keyboard
checks did not establish a desktop entry route. Popovers separately acquire OnDemand focus
after mapping; no bar focus grab or keyboard-exclusive mode is added. Native bar
focus entry and screen-reader discovery remain unverified. `ModuleButton` consumers
set `accessibleName` to use its shared name/action contract; legacy wrappers that
override `Accessible.name`, or expose a checkable action, retain their existing
accessible action handlers.

Popovers keep their native hosts stable, with compositor-constrained available
height and smooth interior disclosure animation. Production reserves 8px
transparent shadow clearance around the 360px visible frame (376px native width).
Placement still aligns the frame to its trigger; the input mask excludes shadow
clearance. Frames and item menus use the [Quiet utility](../DESIGN.md) surface
and fine edge, with opaque text and inverse active states. If compositor blur
creates a halo around the shadow, use a 0.5 blur threshold for the popover layer.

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
  assistive technology and shown after the hint delay. The clock hides
  if either side group would overlap it rather than shifting off-center.
  Click for the shared calendar popover: locale weekday order, adjacent-month
  dates, month navigation, and Today. Selected dates use a light fill; today
  retains an outline and small marker. Arrow keys move by day/week, Home/End
  by week boundary, Page Up/Down by month (Ctrl for year). Tab visits navigation,
  the selected day, and Today; Escape follows normal popup dismissal. Six week
  rows keep month navigation stable. Reopening selects today. No event service
  or timezone-changing action is attached.
- Controls' labelled switches accept presses anywhere on their row. Keep
  awake shows requested intent immediately; logind idle-lock acquisition is
  confirmed separately and failure shows without rolling back intent. It only
  inhibits actions that honor logind idle locks, so manual suspend still works.
  Controls reports a stopped hypridle under Keep awake. History reports
  notification sound errors under Do not disturb.
- Left-click a module to toggle its compact, anchored popover.

The Tray module leads the right group by default and is present only while an app is
registered. Arrivals and departures leave every other module in place. Its accessible name
is "Tray", with "1 app" or "N apps" in its hint. Click or
right-click toggles its popover; hover never opens it. Pressing 和 switches
to Controls. The last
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
quickshell ipc --path ~/.local/share/harmony/panel.qml call -- tray toggle
```

The route first closes an already-open tray popover on any screen. Otherwise it
opens on the focused screen (first-screen fallback), anchored to its loaded
module. Focus and the ring start on cell 1, with its tooltip quiet until focus
moves. Another popover switches directly. No apps, a
hidden bar, a missing host/module or a committed/busy capture refuses the open
without closing Session or Capture. An admitted open closes those
surfaces first.

The strip keeps one keyboard stop, Left moving away from the module, Up/Down by
row, Home/End and no wrap. Inventory slots freeze while the pointer uses the grid
or an app menu is open; departures become empty gaps and arrivals wait. The last
departure always empties it. Beyond nine rows, one capped scroll region carries
edge fades and the shared scroll indicator. App menus are headerless and sized to
their top-level text, right-aligned at their cell's row band. Expanded submenu
labels wrap within that width, with a 220px minimum outer width. Their separate opaque surface
has an 8px outer inset, 6px row insets and 30px minimum rows. Only entries with
an icon or check control reserve space for it. Submenus toggle inline
under their parent, with one expanded branch per level; Left collapses the focused
branch or returns to its parent, and Right expands or enters it. Activation hands off; menu-only apps open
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
  technology. Its hover hint shows the control name and level or mute state.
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
  Custom uses a cup for Keep awake, a moon for Dark style and an outlined
  Tailscale shield without a connected checkmark. Tailscale off retains a full-color slash with transparent
  clearance. Unknown readings keep their question marks.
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
  renderers and their assets remain available to existing consumers;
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
    shadow. The bell carries a 5px attention dot while the notification backend
    is ready and its missed count is positive.
    The shared BarAttentionDot supplies the 0.6px alpha-mask halo; the existing
    foreground shadow includes the dot. The hint and accessible description
    carry the count. Layout, hit area and 38px pitch are unchanged.
    DND and Keep awake each show a separate
    purple or green circle in the screen's right padding when confirmed on; unknown
    states do not activate them. They cluster with the recording indicator.
- The bar owns one shared `PanelPopover` surface. Clicking another module switches its
  content and anchor directly; clicking the same module closes it. It maps
  without keyboard interactivity, then takes a native keyboard and pointer
  grab after the first submitted frame. The grab admits the popover and all
  Harmony bars, so a bar click still switches modules directly. Clearing the
  grab dismisses the popover without Harmony forwarding the click. Within the
  popover, a press outside an item popup dismisses just that item popup.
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
   device selection and Applications start closed.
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
  reveals unboxed per-application streams.
  Playback streams appear under volume, recording streams under microphone.
  Multiple streams remain independently controllable; long lists scroll.
  The section starts collapsed. Application-to-device routing remains deferred.
  Device profiles, ports, and advanced routing are configured outside Harmony.
- Slider style is controlled by the single `sliderStyle` property near the top
  of `AudioMenu.qml`: `"rounded"` is the default, sharing the switch's 18×14px light
  thumb and neutral colors on a 4px track. The independent continuous-control
  corner role keeps its current square shape. `"square"` retains a 12px square thumb
  and 4px track; `"filled"` retains a 12px track without a separate thumb. All preserve the
  same hit area, keyboard controls, range, and audio behavior.
- With no device listed, the body says "No output device" or "No input device"
  once; the field, volume and Applications hide, while Dictation follows its own
  controller. With devices listed but no usable default, the
  field stays, reading "None" for no default or "Unknown" for one not ready;
  the volume row hides without a repeated header status.
- The mute button is named "Mute" and exposes its pressed state, not a second
  "Unmute" label or checked state. Its ink aligns with the content edge.
- Device failures sit under the field, mute failures under the volume row,
  and stream failures under Applications' rows. Each channel clears only on
  its own next request. The bar's accessible description reads the first device or mute
  error. Device checkmarks follow the actual default, not a requested preference.
  A switch still unconfirmed after two seconds reports an error.

Microphone shows a 2px Quiet input-level line inside the unchanged volume row,
2px below the thumb. It captures only while that screen owns the open microphone
popup, with an available unmuted source, and stops as closing begins. Before a
peak vector arrives, or while muted/unavailable, the line stays hidden. The
meter tracks every reading, including background noise. Damping keeps the
line from twitching with each short fluctuation. This affects only
the display, not recorded audio. The meter's own stream is excluded from Applications.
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

## Live configuration

Edit `${XDG_CONFIG_HOME:-$HOME/.config}/harmony/settings.json`
(normally `~/.config/harmony/settings.json`):

```json
{
  "panel": {
    "edgeInset": 12,
    "reorderModules": true,
    "notificationButton": true,
    "activeUnderline": true,
    "hintDelayMs": 1500,
    "popupContinuity": true,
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
magnifier named "Launcher" appears in its saved slot at the
38px pitch and runs `harmony-launcher`, the same command as Super+Space.
Existing modules keep their positions. Non-boolean values reject the document.
Write the key only after this version loads; older versions reject it as unknown.

`appearance.trayGlyph` accepts `"layers"` (default) or `"circle"`, case-sensitive.
Other values reject the whole document with
`$.appearance.trayGlyph: expected layers or circle`, retaining the last valid
snapshot. A valid save swaps the glyph immediately, without reopening the popup.
The bar shows an ellipsis for `"layers"` and a ring for `"circle"`; Heavy
uses its own ring contour. Write the key only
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

Real pointer movement can transfer focus between controls inside a panel
without activating them. Presses/drags and owned dropdowns suspend that
retargeting. Set `HARMONY_PANEL_RETAIN_POPUP_FOCUS=0` in the panel service's
environment to restore pointer handoff for the shared popover and disable
the modal grab during keybind filter edits. Existing `interaction.focusFollowsPointer` and
`panel.studyLayout` boolean values are accepted and ignored; both keys can be
removed from saved settings. Non-boolean values still reject the document.

### Outside presses

Setup installs the self-contained `../integrations/hyprland/harmony.lua` as
`~/.config/hypr/harmony.lua`.
Hyprland's main Lua config must load it once:

```lua
require("harmony")
```

`harmony.lua` contains the functional compositor glue directly, with no imports
from Harmony's installation tree. An installer can create/update that one file
regardless of the application install prefix. Blur, animation and other styling
stay in the user's local config. The integration does not change WM focus settings.
Remove any older direct `outside_press.lua` include so the observer loads once.

After installing the integration and QML, the owner reloads Hyprland with
`hyprctl reload` and checks `hyprctl configerrors`. Nothing loads the helper or
reloads the compositor automatically. Without it, surfaces that use the
observer log a missing registration acknowledgment and cannot dismiss from
outside presses. Escape remains available while the surface has keyboard focus.

The helper observes ordinary left/right/middle presses non-consumingly, without
subprocesses, wheel/release bindings, input replay or overriding inhibitors and
modifier-assisted window movement. Each popup group registers its actual input
rectangles and nested menu, not its native host's often full-screen bounds.
Compositor acknowledgments fence openings and module switches; layout revisions
reject presses for retired menus and windows. A press outside an owned menu
closes that menu only, with its existing focus return. Bars retain their explicit
same-button close/module-switch behavior within their mapped bounds. The panel
registers which layers suppress dismissal; Hyprland checks them at press time.
Switching between history and another module reuses the same panel popup.
Unknown native identity keeps a surface open rather than guessing.

Keyboard openings of pointer-following surfaces wait for the current observer
acknowledgment before acquiring the initial native grab. A menu/layout revision
releases that grab while its observer registration is unarmed. Once armed, an
outside press during the initial grab can be dismissal-only; no click is
replayed. After pointer handoff the observer does not grab or intercept input.
For a desktop check, open a bar popover by click and by shortcut, move the
pointer onto another window, and press Escape. Reopen it and click a harmless
control in another app: verify the first press dismisses the popover without
activating that control. Verify an in-popover press outside a nested menu closes
just that menu, and a click on another bar module switches directly. Check
switching across monitors if available. No network or pairing action is needed.

`appearance.heavy` is a live boolean, default `false`.
True selects Dela Gothic One and the approved solid-cutout native icon family
across bar, headers, Controls and audio OSD. False restores Mochiy Pop One and
the Custom artwork. Both wordmarks use full vector outlines, without runtime
font loading. Bar ink is 14px high (`PanelStyle.barHarmonyInkHeight`) inside the
retained fixed 23×18px canvas, matching adjacent icon silhouettes;
the production button stays 38×28px and neighbor centers do not move. The header
uniformly fits either outline inside its existing 40×40px box (Dela is wider, so
its header ink is shorter). Attribution and original OFL licenses live in
`components/assets/symbols/`. Invalid values reject the document and retain the previous
valid snapshot; omitting the field restores the lightweight family.
If your settings still contain `appearance.harmonySymbol`, replace `"dela"` with
`"heavy": true` or `"mochiy"` with `"heavy": false`. The old key is rejected.
Heavy covers speaker/microphone, Ethernet/Wi-Fi, Bluetooth, Tailscale, battery
and power profiles, DND, idle, unknown and audio-error artwork. Battery level
remains continuous; charging/hold and connectivity follow existing observations.
Custom and Heavy Wi-Fi draw unreached bands with the same filled paths at 25%
opacity, including all three when disconnected. Custom unknown artwork shares
CustomIcon's question mark; the battery scales it 0.72 inside its body. V43's
CurveRenderer checks at 1.33 and 2 remain owner-only; no fallback is selected.
Balanced stays text-only. Both families use a closed eyelid for inactive idle. Application
tray images, corner dots, percentage/clock text and ancillary navigation/session
icons retain their existing artwork. Corners, blur and OSD opacity stay independent.
`assets/icons/IconStyle.qml` is service-free; only the shell binds the settings
snapshot. `HeavyArtwork.js` contains the approved hand-authored contours.
Heavy charging/hold keeps the original terminal cutout and badges; its lower
rail extends 2px to match the upper rail. The historical 266-case `tst_HeavyFamily.qml`
gate checked state mapping, profile override, continuous level, live rollback,
OSD invariants and cutout pixels at 1×/2×/4× on a colored background. That gate
was removed with the suite; it does not verify current source.

Synthetic installed-component comparison (both bar and header, normal/inverse):

`appearance.roundedCorners` accepts a boolean, default `true`. The current local
settings file enables it. Edit only `appearance.roundedCorners` to switch between
square containers and 8px outer surfaces with 4px tiles, filled commands, and
selectors. Save to apply live, without restarting. This includes Session,
popup frames and dropdowns. Compact detail commands use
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

`appearance.popup.accent.color` also accepts `red`, `green`, `orange`, `blue`,
`magenta`, or `cyan` (lowercase). These resolve to the bright colors from the
[official Zenbones dark palette](https://github.com/zenbones-theme/zenbones.nvim/blob/8304d8df9b823ff11e103afa62f38c39f534abe6/extras/alacritty/zenbones_dark.toml),
with `orange` naming its yellow slot. For example, `"accent": {"color": "green"}`
selects `#8BAE68`. Names resolve at settings validation, so snapshots still carry
hex colors. No local theme files or runtime network access are required; custom
hex accents and `accent.enabled` retain their existing behavior.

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

The whole document must validate before any option changes. Unknown fields are
ignored. Invalid JSON, wrong types for recognized fields, and out-of-range
values reject the entire update. Missing or
invalid startup data uses defaults; later errors or deletion retain the last valid
snapshot. Logs report the path, field, and error without dumping input. Fixing the
file clears the error; atomic-save editors and deletion/recreation are supported.
The panel never writes settings. There is no settings UI or preferences IPC yet.

## Reviewed popup components

Battery leads with the charge reading. Audio starts with the device selector.
Network and Bluetooth use `RadioPower` after the inventory; selectable link details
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
attached to their subject. DND and Keep awake report errors in history and
Controls respectively. Battery and Controls layouts, Session confirmation,
Calendar and application-owned Tray semantics remain intact, without
invented navigation. Backend ownership, request/lease/identity checks, cancellation,
confirmation and diagnostic logs are unchanged.

Decisions: `~/Developer/memory/decisions/20261006-use-related-harmony-popover-layout-families.md`
and `20261006-show-unknown-for-failed-harmony-network-observations.md`.
Follow the static checks in the [root README](../README.md), then have the user
verify focus, scrolling, input masks, scaling and compositor appearance. Hardware effects
and external handoffs also require user verification; visual approval proves neither.

Ordinary commands are 40px minimum with 12px horizontal/6px vertical insets.
Switches retain 44px hit targets. Audio
keeps the device selector and volume on one flat surface without a redundant
subheading or card. Applications is a local quiet disclosure above unboxed stream
controls.
The existing device dropdown, observed selection,
mute/volume requests, and stream-slider identity remain intact. Percentages use
the system font. No actual audio operation is part of verification.

Review output, microphone/mute, applications, and local failure feedback.
Native focus, compositor appearance, device selection, and audio hardware remain
user-run checks. Restart just the panel with
`systemctl --user kill --kill-whom=main --signal=SIGUSR1 harmony-shell.service`.

Battery uses a status-led shared header: percentage/state is the subject and an
available estimate sits inline when it fits, otherwise at the title-text edge
on a second line. Unknown state reads Battery / Unknown with the icon's question
mark, never an empty zero-level case. Power mode is a Quiet label above the shared
filled selector, showing the API value with no pending state or invented readback.
Header-to-body spacing is the 16px group role. There is no Details disclosure.
The historical preview used OpenGL RHI for the charging artwork's shader mask.

The bar bell opens history on its screen. Set `panel.notificationButton` to
`false` to move the bell back beside the power button in Controls and show the
missed dot on 和 instead. The bell shows a 5px attention dot with a 0.6px halo when there are
missed notifications; right-click or Menu toggles Do not disturb. The brightness
readout reserves the width of `100%`. The panel's resident `system_monitor.py`
keeps readings ready while the footer is collapsed and polls faster when expanded.

Bluetooth uses plain connected/saved device rows with compact Direct Connect/Disconnect
and a floating row `⋮` for Trust/Remove trust and Forget device. Trust runs in
the menu; Forget opens an inline confirmation with focused Quiet Cancel and
compact filled Forget. Pills reserve the widest pending label, refuse peer
writes immediately and show pending verbs and Blocked ink after the pending delay.
Failures use the row's name-column line without moving identity or its pill.
Regrouping after Connect/Disconnect guards the second pointer click for the
platform double-click interval. Connected devices stay above the scrolling
saved list. Pair device sits beside Saved devices or the empty state. A current, empty
adapter shows No paired devices, without a count or Saved section.
Pair device opens a navigator sub-view with Back, without
a power switch. Nearby devices heads one capped 352px region. Refresh reserves
Searching… and refuses presses while discovery runs; leaving ends Harmony's
search. Named rows sort case-insensitively before unnamed rows, with addresses
breaking ties. The list is one Tab stop; arrows move between rows without wrap,
and Enter or Space runs its lone Pair command. Arrivals and reorders wait while
the pointer is in the rows plus 16px or a prompt is open. A confirmed pair and
connect returns to Devices; a partial success holds its row until Back.
Confirmed Off retains only the state and Turn on; Unknown is distinct. On restores rows
without scanning. Connected readings use the controller while
current, then the independent Bluetooth observer. Controller rows never remain
visible after that source is lost. A starting controller hides power and
keeps Pair device navigation available when the observer has a current adapter.
An absent daemon prompts starting the service; a current empty adapter inventory says
No Bluetooth adapter once. Software and hardware blocks explain the block
instead of offering a power action. Labels have no trailing ellipses. Pair
device opens discovery with local pairing prompts.
Tailscale starts with the account selector followed by the connection status
and Connect or Disconnect. Exit node routes immediately; None stops routing.
Connection details holds individually
labelled selectable IPv4/IPv6 addresses, without an extra Copy button.
Preferences reveals secondary
preferences without nested expanding lists. Both use the shared corner and
focus treatments; radio/VPN writes still follow confirmed backend state.

Pairing, routing, and native compositor checks remain user-run.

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
exclusive.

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

The Custom profile retains its continuous level fill.
Only the interior fill carries warning/critical color, or Zenbones green while
charging; outline, terminal bolt and percentage retain the neutral foreground.
Historical fixtures checked both profiles, kernel-confirmed mapping, level fill, neutral badge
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

Quickshell's Networking module supplies Wi-Fi state from NetworkManager.
`network_monitor.py` separately reads kernel interfaces, addresses and routes.
`harmony-menu network` sends one `network toggle` request:

```sh
quickshell ipc --path ~/.local/share/harmony/panel.qml call -- network toggle
```

The keyboard route opens the overview on the focused screen, falling back to the
first, and focuses an available control. If Wi-Fi controls are unavailable it
still opens with the current observations and an unavailable status. Opening with
Wi-Fi ready starts discovery. A second call closes Network on any screen before checking
opening guards. Opening refuses with the bar hidden, no host or Network control,
or Capture busy or committed to its handoff. Admission closes Session and Capture
before opening the shared popover. Another popover switches in place on
that screen or closes on the previous screen. The wrapper accepts no argument,
has a two-second deadline and one-second kill grace, exits 0 only for `true`, and
exits 2 otherwise without retry, Walker or cold start. No binding is installed.

The monitor subscribes to kernel changes and samples counters every
10 seconds. Physical default routes
are ranked by metric within each address family. The header prefers IPv4, then
IPv6, breaking equal-cost ties by interface name;
tunnels, bridges, and veth interfaces are excluded. “Connected” means local link
connectivity, not verified Internet access. The Network overview groups active
links above the Wi-Fi inventory. Wi-Fi details include IPv4 and signal.
The existing monitor reads frequency and current link rate from NetworkManager
over D-Bus. The panel shows separate Band and Channel rows for recognized frequencies,
otherwise MHz. Only readings matching the current network appear. Missing metrics
leave the other details intact. No IPv4 does not mean offline.
Primary marks the physical
default route, with Primary IPv4/IPv6 when families diverge. The bar icon follows
the link monitor's primary interface. A current monitor with no route draws the
disconnected ripple. Ethernet rows show IPv4 and negotiated speed; other physical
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
"Open sign-in page" command. A current Tailscale exit node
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

Network and Bluetooth each have a bar entry. `NetworkManagerController.qml`
owns Wi-Fi control and observations through Quickshell's Networking module;
Bluetooth uses `WirelessController.qml` and a resident `wireless_control.py`
process for BlueZ. The Bluetooth controller's `unavailable` flag becomes true when a helper exits
without a ready reading in that start, holds across the unchanged five-second
retries, and clears only on a ready reading. An exit after a ready reading is
Unknown instead; the first failed restart then becomes unavailable. Bluetooth shows
observer readings and an unavailable status steadily across retries; its switch
and controller-only controls hide. Network keeps current wired readings when
Wi-Fi controls are unavailable. The controller's diagnostic text is not popup copy.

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
inline Pair. **Pair device** attaches to the devices heading. Harmony does not
accept pairing initiated by another device.

Connected device batteries use BatteryIcon in a 19.5 by 13.5 box on the Quiet
Connected line, with neutral case and fill and no charging badges or level hues.
The percentage is accessible description text only; no battery source leaves
Connected without a glyph. Observer-only reading rows use the same form, while
the bar's Bluetooth hint retains its percentage text.

Network groups active links first, each with its own details. The **Other Wi-Fi
networks** list scrolls independently. **Turn off Wi-Fi** follows it and does
not affect Ethernet. **Refresh** requests discovery again.
Closing cancels owned work and clears secrets. Hidden networks and new enterprise
profiles must be configured outside Harmony.
There are no adapter selectors, tabs, diagnostic disclosures, or Saved/Manual subpages;
Ethernet remains read-only. Wi-Fi power shows your latest intent immediately,
with one replay after the write in flight settles; dependent details still
follow confirmed power. Turning on/off appears on the press; Joining comes from
NetworkManager. Disconnect and network selection are blocked during requested power
Off. A hardware block names the switch or key. When the kernel and NetworkManager
disagree, the controller's SSID wins and details that need both sources stay
Unknown. Confirmed Off offers Turn on without the Wi-Fi inventory.
Disconnect reserves its widest pending label and keeps an empty lane beside the
SSID while joining or the controller is not current. Its verb appears after the
pending delay. Confirmation removes the SSID and details, guards the second
pointer click, restores focus to an available control and announces
the result. Failures stay below the SSID in error ink without moving the pill.
Power still queues behind Disconnect.
Known in-range networks connect from the same list as new networks. Password
controls stay under their initiating entry, bound by request/lease/target identity.
Hardware behavior remains user-run verification. Scope decision:
`~/Developer/memory/decisions/20261003-use-details-first-network-overview-and-explicit-picker.md`
supersedes the earlier compact-summary composition.

The Other networks heading and Quiet Refresh sit above a 352px scroll region
with edge fades and the shared scroll indicator. Its
option rows have one-line names, full-name tooltips, an inset keyboard ring,
a Quiet signal ripple and a reserved 32px lane for saved rows' menus. The ripple
keeps 0.75px outlines at its 0.943 scale; the glyph's default stroke is unchanged.
The current connection uses a compact Direct Disconnect,
with system-font text including addresses.
`cornerScale` supplies 8px outer/4px inner corners; 0 restores square corners.
Switch hit targets and credential fields remain 44px. The reviewed role defaults
are shared through `components/PanelStyle.js`. Bluetooth retains its own composition.

Opening Network enables the adapter's scanner once the controller is ready and
the write slot is free. Telemetry updates don't request scans. Closing drops a
deferred request or stops the scanner if Harmony started it.
Refresh reserves Scanning and refuses presses
while scanning, with the shared pending delay for your scan and immediate text
for a service-started scan. A scan failure uses the list heading's error slot.
Closing releases its owned join wait. Selecting during a scan dispatches a connection
at once. A newer choice supersedes the old join
without blocking peer options. Rows use network paths as identity; becoming
saved changes an attribute, not the delegate or its focus. A requested row holds
its place and latest reading while it carries a request, prompt or outcome line.
Rows sort current, saved, joinable, then needs setup; within each bucket they sort
by signal band, name and path. Bands retain a five-point downward hysteresis.
The current row reads the monitor's signal. WEP and unknown security types are
omitted; unsaved Enterprise rows stay focusable and inert, naming their need for
a NetworkManager profile. Names that elide alike gain security and, where needed, signal-band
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
Unsaved WPA-Personal networks prompt before dispatch; a saved profile can also
prompt if NetworkManager reports missing secrets. Credential drafts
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
back to the first remaining adapter without scanning. Details and the picker use
this target; the Wi-Fi power action applies to all adapters.

Popover scrolling shares `components/TouchpadScrollController.qml` with the
launcher: each surface sets its own gain and release settings, without doubling platform
momentum. Mouse wheels scroll by discrete steps; closing or resetting stops momentum.
Every popup scroll region except a select also uses the shared 16px edge fade;
indicators stay outside the layer and use the shared 450ms activity hold. A select
draws no ramp: capped choice lists show half of the next row past three rows,
exactly their rows otherwise. Capture's modes are
content-sized, with no cap or peek; they show all rows unless FloatingDropdown
clamps them to their host, then scroll with the shared indicator. Keyboard rows
use `ListView.Contain`, without an inset.
Tailscale's account and exit-node lists keep their 180px cap without a peek until
C4.3b moves them to `PopupSelector`.

Writes serialize per backend and selection follows readback. The Bluetooth worker reads
and publishes while a long operation awaits its reply, publishes after each
readback refresh, and emits a one-second heartbeat while a write is active.
Wi-Fi scanning does not hold the write slot. An observed, enabled scanner
acknowledges the request and stays active for the picker lease. Quickshell does
not report completion of individual scans. Scanner failures appear beside Refresh.
Kernel carrier alone
does not establish a Wi-Fi association. The controller requires a managed Wi-Fi
device and checks current device and network identity before acting. Wi-Fi
addressing and routes come from the kernel; association and signal come from
NetworkManager. Failed reads suppress affected state rather than showing stale
SSID or metrics.

Bluetooth replies carry an allowlisted error code; diagnostics never include
daemon error payloads or request arguments. BlueZ D-Bus calls use unique daemon
owners, prohibit autoactivation, and have two-second deadlines (15 seconds for
scan/disconnect, 90 seconds for connect/pair), followed by bounded readback.
The QML watchdog bounds a stalled controller.

The BlueZ agent exists only for explicit pairing. Bluetooth never
requests default-agent ownership. Every registration gets a fresh object path;
requests require the current daemon's unique bus owner and root UID, an active
dispatched operation, and its exact device. Responses require matching
operation, prompt and popup-lease IDs. Switching screens or closing the owning
popup rejects outstanding credentials. Bluetooth PIN fields keep the submitted
draft read-only through their
request. An authentication failure selects a PIN; only an explicit Pair retry
may answer the matching new PIN request with that draft. Bluetooth passkeys clear
and leave on commit. PIN and passkey fields stay masked; agent-provided codes
use the confirm-code or display prompt. A withdrawal removes the Bluetooth prompt,
leaving an inert gap while the pointer stays in the list. Bluetooth drafts also clear on
success, Cancel, Escape, Back, close, source or lease loss, and unrelated identity
changes. Input travels only over private stdin and D-Bus,
not argv, files, environment, clipboard or logs. Display PINs/passkeys are prompt
data, not log data.

Bluetooth cancellation never uses global `CancelPairing`.
Bluetooth exports its agent, registers it and sends Pair on a fresh per-pairing
bus connection. Cancellation closes only that connection, including after a PIN
response; the reading connection stays open and readiness is unchanged. The next
pairing gets a new connection, and callbacks must arrive on that connection as
well as from the pinned daemon owner. Ambiguous agent registration is cleaned up
before another operation by closing the pairing connection.

Closing the Wi-Fi picker clears the credential prompt and stops waiting for a
join; an already-dispatched connection can still complete and be observed.
A newer choice from the same lease supersedes the previous wait without sending
a disconnect. Wi-Fi passphrases go directly from the matched prompt to
Quickshell's Networking API.

Check cross-panel header ink, title gaps and equal frame insets during user-run
presentation review.

Historical Network fixtures checked label/background bounds with long labels and
enlarged text, shared leading edges, palette updates, per-adapter power, keyboard
activation, focus restoration, scrolling, scan/write independence, join supersession,
held rows, adapter/target loss, handoff cleanup, prompt identity/leases,
hidden-enrollment consent, SSID validation, and saved-target replacement. Those
fixtures and synthetic previews were removed with the suite; they do not verify
the current source. Native compositor interaction remains user-run verification.

Do not exercise real scan, power, pairing, connection, trust or forget actions
as automated checks. Hardware authentication, daemon policy permissions, multi-monitor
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
The panel, notifications, launcher, lock and Polkit follow the desktop portal's
`org.freedesktop.appearance` `reduced-motion` preference at startup and on
change. Set `HARMONY_REDUCED_MOTION=1` in a service's environment to request
reduced motion even without a portal. The pre-login greeter uses only its own
environment. Scrolling, hold times and operation deadlines stay independent.

Disclosure height and opacity move together over 180ms InOutCubic, reversing from
their current values. Incoming task content fades over a separate 120ms OutCubic
token; replacements, focus, and actions remain immediate. Native entrances,
dropdowns, and tray navigation retain their 100ms timing.

The shell's opt-out reaches bar controls, workspaces, loaded menus, connectivity
children, and independent Session/Capture surfaces. Independent action
surfaces use a stationary 100ms entrance fade and immediate unmap on close;
Capture retains its separate 120ms safety handoff. Shared numeric motion tokens
live in `components/PanelStyle.js`. Pointer feedback animates amounts rather than
palette colors, so palette changes stay immediate without rebuilding services.

Tray submenus expand and collapse inline over the 180ms disclosure interval,
with height, opacity and chevron rotation. Parent entries stay in place, and
incremental row updates keep a surviving visible row anchored during disclosure
(clamped when the remaining menu is shorter). Mouse toggles do not reposition
the keyboard selection, and wheel, drag and keyboard navigation release the anchor.
Tray menus use the shared TouchpadScrollController, including its wheel glide and
touchpad momentum; disclosure, keyboard navigation and dismissal stop active travel.
Collapse releases the remote opener immediately; departing rows animate cached
presentation values without actionable handles. Late remote rows appear beneath
the expanded parent. Disabling animations or closing the menu settles disclosure.

## Bluetooth and Tailscale

Wi-Fi discovery keeps supported network choices available during a scan. A
choice dispatches at once, and a second choice supersedes a waiting join.
Closing, Back, cancellation and source or lease loss clear its owned context.
Refresh reads Scanning from the adapter and has no scan-cancellation command.

Keep awake holds one logind `idle` inhibitor in `block` mode through a root-owned
`idle_inhibit.py` process. It requires no window and is independent of bar
visibility and screen delegates. It does not take a `sleep` lock, so manual
suspend remains available. `PersistentProperties` retains requested
state across QML reloads; `idle_intent.py` restores it across process restarts.
Both helpers start with the panel and accept bounded requests while it runs.
The intent listener atomically saves private intent under
`$XDG_RUNTIME_DIR/harmony-panel/`, keyed by boot ID and
`HYPRLAND_INSTANCE_SIGNATURE`. A new login or compositor instance starts off.
Missing session identity and invalid startup storage surface as errors. Once
the initial load settles, toggles apply immediately. Saving is asynchronous
and does not disable the button.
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

DND belongs to the standalone notification service. Python 3 and PyGObject/Gio
support the bounded PipeWire metadata
helper. Explicit changes synchronize `0 dnd-mode`; WirePlumber's existing
`dnd-mode.lua` mutes new Notification, Alert and Event streams. Metadata failures
remain visible without hiding confirmed DND state. The shell does not select or
fall back to Mako as a notification backend.

### Independent notification service

The primary shell observes the separate `harmony-notifications` Quickshell
configuration. That service owns
reception, floating cards, history data, DND and native actions. The bell
opens `NotificationMenu` in the panel's shared popup. Only an open menu
fetches display snapshots. The service checks that actions still refer to
the same notification version before invoking them.
`harmony-menu` always sends notification and DND requests to the service.

Service history lives only in memory. Shell restarts leave the service's windows,
timers and live actions intact; service restarts/logout lose history. The regular OSD remains in
the existing shell process. Shell popup/capture context is leased independently
of notification state, and capture waits for suppression acknowledgment.

See [the service guide](../harmony-notifications/README.md) for activation, IPC
and native focus/capture checks.

The server advertises body markup, actions, images and the three extra hints,
but not persistence, hyperlinks, body images, action icons or inline replies.
Body preparation preserves only b, i, u, br and entities. Critical or timeout 0
means until dismissed, positive timeouts are raw milliseconds, otherwise 5000ms.
Transient entries are listed while live, removed when they end, and never count
as missed. Resident entries stay live after invoking an action. Coalescing and
tag replacement retain one slot; an individual sender closing never orphans
another coalesced live object. Read-only snapshots have no action authority,
are capped at 50 and survive QML reloads. Notification contents are not logged.

Known-ID replacements use notification property signals and individual action
`textChanged` signals. Captions update in 0.3.2. Accepted native limit (owner,
October 16): an identical replacement with no observable change keeps its existing
hold, rather than restarting it. Unknown replacement IDs receive fresh IDs.
[native-v0.3.2: /usr/lib/qt6/qml/Quickshell/Services/Notifications/quickshell-service-notifications.qmltypes:194-214,242-250,287-415;
src/services/notifications/notification.cpp:45-63,99-239, server.cpp:64-97,177-205;
verified on a private bus, not live compositor or activation-token behavior]

`NotificationDndState.qml` keeps `1` or `0` in
`$XDG_RUNTIME_DIR/harmony/dnd`. With a kept file it never queries metadata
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
opens. Opening history dismisses active popups, including restored ones, without
clearing their non-transient history snapshots. Notifications
arriving while history is open are also dismissed into history, so closing the
list never replays them. Transient notifications retain their no-history policy.
The selected screen's registry supplies drawn identities; the other
screen hosts never control the backend clock or list state. `notifications dismiss`,
`dismissAll` and `invoke` never act on snapshots. Historical private-bus fixtures
exercised notification IPC without the live session. Those fixtures were removed
with the suite; do not send real notifications as automated verification.

Menu wrappers are available as `harmony-menu notifications
dismiss|dismiss-all|invoke|restore|history` and `harmony-menu dnd toggle`.
They validate exactly two arguments. The first
argument is case-insensitive; verbs are lowercase. The wrapper always uses native
IPC, targeting `~/.local/share/harmony/notifications.qml`. It maps
`dismiss-all` to `dismissAll`. Only exit 0 with reply `true` succeeds;
other replies, failures and timeouts report exit 2 without retry, mako fallback
or panel cold start. Calls use a 2s foreground timeout with a 1s kill deadline.
The wrappers do not cold-start an owner, rewire bindings or write sound metadata.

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

The bell opens history at its current bar position, including after reordering.
Live news sits 24px from the right edge by default and adds 12px of vertical inset.

The OSD frame paints outside the card's content clip to preserve its fractional
antialiased edge; frozen content remains clipped. QML animates notifications
and history. The Hyprland integration disables duplicate compositor transitions
on these layers.

Notification paint also matches the normal OSD's fractional device-pixel alignment;
identical translucent strokes otherwise rasterize at different brightnesses.
The correction is at most half a device pixel, moves content and hit regions
together, and remains fixed during slides/swipes and history scrolling. History
realigns when scrolling stops; its edge-fade texture retains transparent frame
clearance and integral device-pixel bounds. The protected OSD is unchanged.

Each arriving notification selects the focused screen for the whole active
stack, including coalesced arrivals. Focus changes and clock publications alone
do not move it. Fullscreen does not suppress notifications of any urgency;
DND holds cards except those from `notify-send`. When DND ends, one five-second
summary replaces the individual popups for arrivals during that quiet period.
It counts unseen, non-transient history entries, including those whose popup
timers expired. Click it to open history on that screen. Dismissing the summary
doesn't clear the missed count. Nothing appears if you already read the entries.
Set `notifications.catchUp` to `false` to let still-live cards resume instead.

Panel popups cover notifications without hiding
cards, pausing their timers or delaying arrivals. While a same-screen popup is
visible, the notification host uses Top beneath the popup's Overlay layer;
otherwise it uses Overlay, displaying notifications over fullscreen applications.
Capture's existing launchPending and busy chain suppresses every card and exit
snapshot from selection/unmap through helper exit, including on another screen.
Neither Capture files nor the protected OSD/bar layout change.

Live popups remain keyboard-passive. After a successful default action, the
native host also requests activation of the sender's running window, matching
its desktop ID or installed `StartupWMClass`. Background applications can otherwise
be marked urgent rather than focused. Missing desktop identity
or multiple matching windows leave focus to the sender; secondary actions,
dismissal and read-only snapshots never request window activation. The history
activation path is unchanged. Native focus behavior still needs desktop verification.

Cards use the OSD material and scale, a reserved art and dismiss lane, up to two
body lines when collapsed, a padded, uncropped preview capped at 88·s, and
at most two Quiet actions (one plus trailing overflow when needed). Sender
progress tints the card background with the configured accent (foreground
when disabled), without animation or a separate track. New cards append at the bottom;
each arrival slides in from the right over 250ms at full opacity.
During bursts, cards enter the live stack or its overflow queue at most once
every 200ms and never before the previous slide finishes, with critical cards
first. History receives notifications immediately.
Input regions follow the sliding paint. Relocated incumbents and
restored/reloaded cards never replay an entrance. The stack fits as many cards
as the available screen height allows. Fainter edges above or below the stack
indicate more cards in that direction. Scroll over the cards to browse the queue.
Timers pause while browsing. Moving the pointer away returns to the top
and resumes delivery. When the stack is full, ordinary arrivals wait without
expiring. Critical arrivals can displace a non-critical card. Replacements
keep their delegate and do not replay entrance motion. Leaving removes input
immediately. Timeouts slide a service-free snapshot right at full opacity over
200ms. The remaining cards wait until the exits clear before moving up together.
Manual dismissals use the same slide by default, with the fade option described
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
Wheel handlers and the resting input region stay stationary while the card
slides. A 200ms inactivity fallback releases a gesture if its end packet is lost;
stale velocity does not turn that fallback into a fling. History preserves its
vertical clip and fades inside the popup.

`notifications history` uses the focused screen (first-screen fallback).
The bell, the Controls fallback and IPC all open the same `PanelPopover`.
Switching modules reuses the mapped frame and its focus grab. The service
suppresses live cards while history is open and clears missed marks after
the panel reports the first loaded frame.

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
dismiss control is hidden until expansion, leaving the timestamp visible.
The source name and count above the stack toggle expansion. The adjacent ×
clears that source after confirmation. Single notifications have no group
header and retain individual dismissal.

The list uses NotificationCard, absolute received times in the message's system
font at unboosted 13px, opening-scoped missed
marks and fresh-key action resolution. Snapshots have no actions or progress;
missing file previews are omitted.
History opens as one square panel attached to the bar. Do not disturb stays
above the scrolling list, including when the list is empty. The empty message
is centred below it. Floating notifications have 8px
corners at standard scale. In attached history and on live cards, clicking a
message without a default action no longer dismisses it. Use the dismiss
button, swipe, or press Delete in history.
It fades in over 320ms InOutCubic after the last card disappears or a clear
finishes, rather than appearing while outgoing cards are still being removed.
For ordinary cards, startup focus keeps their timestamps visible. Dismiss controls
replace times
only on hover or explicit keyboard navigation, and inactive windows clear that
feedback rather than retaining screenshot-tool hover artifacts.
Mouse presses clear keyboard-mode and native button focus feedback. Background
clicks preserve the keyboard navigation position without activating it; subsequent
keyboard navigation restores keyboard feedback.
Entries are one roving keyboard stop, with
non-wrapping arrows, Home/End, page navigation, repeat-safe dismissal and
Menu/Shift+F10. Tab cycles through Do not disturb, that entry, its shown commands and Clear all.
The footer counts all entries, including those inside collapsed groups. Clear all
is at the right edge and changes to Confirm when pressed. Escape or a press
elsewhere cancels without activating the item underneath.

Confirmed Clear all and source clears slide visible entries rightward at full
opacity, starting beside the bottom clear action and staggering upward by 55ms.
Each entry takes 320ms InOutCubic. A collapsed source stack moves as one entry;
expanded sources move card-by-card. Offscreen entries add no animation delay.
The expanded source controls follow its final card. Reduced motion skips both
the stagger and the slide, and settles the empty-state fade immediately.
Clears snapshot their keys before animation, so later arrivals are preserved.
Input is disabled during the clear, and outgoing content stays offscreen until
removal is acknowledged. Failed requests are logged; a two-second acknowledgement
timeout restores interaction without replaying the clear.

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
were checked in the historical service-free fixture, including the no-arrival control.

The host requests keyboard None until its first submitted frame, then OnDemand,
and gives its focus grab the list window plus the coordinator's bars. That first
frame, not an open request, clears unseen state. The historical offline fixture extracted
only the service-free inline Content and ListedCard declarations; it never
constructed a layer host or notification server. Native mapping, bar admission,
outside dismissal, previous-window focus restoration and blur under the ramp
remain owner checks, not conclusions from those removed fixtures.
[native-v0.3.2: /usr/lib/qt6/qml/Quickshell/Wayland/_WlrLayerShell/quickshell-wayland-layershell.qmltypes:58-71;
/usr/lib/qt6/qml/Quickshell/Hyprland/_FocusGrab/quickshell-hyprland-focus-grab.qmltypes:19-35;
src/wayland/wlr_layershell/wlr_layershell.hpp:104-108,140-141;
src/wayland/hyprland/focus_grab/qml.cpp:38-88,104-133; read, not run natively, V-N/V26/V-fade]

C5.4 implementation decisions: keep the service-free list types inline rather
than add a shared module, and measure confirmation clearance instead of changing
button order. Return entry focus after close/thaw instead of intercepting the
overflow's first focus change, because both popup restoration and model updates
can follow it. The A3 wiring is limited to shell.qml and NotificationCard.qml;
card hooks default to the existing live-card behavior. The removed runner enabled
local source reads only for that fixture and TrayItemIcon; this is historical
verification detail, not an available check.

Bluetooth's bar status observes Quickshell's native BlueZ state. The Bluetooth
popup uses the resident BlueZ controller for writes.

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
uses online eligible nodes; offline nodes remain visible but disabled. Selecting
a node routes traffic through it immediately. Choose **None** to stop routing
without disconnecting Tailscale. **Mullvad VPN** opens the location selectors.
The routing group is available while Tailscale is connected.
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

An identical failed intent is removed before any queued successor leaves, so its
failure cannot turn into an automatic retry after another setting settles.

Status maps service-unavailable to "Not running" even with a held snapshot; other
monitor errors or missing snapshots read "Unknown". Signed out, Needs approval,
Not running and In use by another user hide the connection action and routing content.

Historical fixtures checked input-region bindings, dropdown cleanup and Escape
ordering without connecting to real services. They are no longer available;
native host behavior remains user-run verification.

Actual connect/disconnect, exit routing, account changes, compositor focus handoff,
outside-click routing, and physical screen removal remain user-run checks.

Launcher/focus commands have a 10-second timeout with a one-second kill grace
period. Their detached interactive applications are not subject to this deadline.

## Native screenshots

Print addresses the native `screenshot capture` IPC endpoint. Open panel
popovers, the session view, the keybind sheet, live notification cards and
open notification history stay visible in the frozen screenshot. The previous
screenshot preview is always hidden. Hide sensitive content before pressing
Print, or set `notifications.includeInScreenshots` to `false` in
`~/.config/harmony/settings.json` to suppress live cards and history before
capturing. The launcher waits for the notification service to acknowledge the
screenshot context before starting the worker.

`ScreenshotService`, `ScreenshotSurface`, the selection tools, and the result
preview remain separate from the retired generic Capture strip. There is no
Capture-menu IPC, Super+Ctrl+C binding, legacy script fallback, or recording/OCR
backend for that menu. The passive recording indicator observes external
recorders; it does not start recordings or open a capture menu.

Native selection, focus, compositor release, and output still require owner-run
desktop verification. Static checks never take screenshots or open selectors.
At native scale, press Print over a live card with its actions menu open, then
over open history. Check that the selected region includes the visible
notification content and not the previous screenshot preview. Repeat with
`includeInScreenshots` off to check that notification layers are excluded.

## General verification

Bars map immediately according to bar IPC visibility and stay on Top. The same
surface stays mapped during fullscreen transitions; Hyprland manages its
visibility without QS layer or opacity changes. Primary bars keep their 38px
reservation, and secondary bars reserve
nothing. Explicit hiding unmaps the bar and releases its reservation. No
reservation helper, remapping timer or fullscreen probe gates initial mapping.
Fullscreen detection remains for OSD presentation, not bar placement. Hyprland's
`layers:allow_new_top_layers_over_existing_fullscreen` controls newly mapped Top
surfaces: when enabled, showing/restarting a bar can place it above an existing
fullscreen window. Display-focus switching and fullscreen visibility still need
desktop verification; historical offscreen fixtures did not prove compositor behavior.
All OSD feedback uses one independent Overlay without promoting the bar; Hyprland
retains its exit image after immediate unmapping. OSD placement stays centered at
90% of screen height in normal, fullscreen, unknown and hidden-bar states.
Popovers retain their independent Overlay surfaces.

### Static and manual checks

There is no automated suite; its rewrite is deferred. The test runner, focused
gates, lint wrapper and synthetic preview tools were removed with the suite.
Follow the static checks in the [root README](../README.md). Historical fixture
results elsewhere in this document are not verification of the current source.

Keep `components -> ../components` inside this configuration root and retain the
canonical sibling directory. Production imports use `components` and
`components/PanelStyle.js`; escaping `../components` imports fail in Quickshell.

Reloading over an existing fullscreen app, multi-monitor layer ordering, native
focus, pointer routing/dismissal, live readings and hardware actions require
user-run desktop checks. Do not run these actions on the user's behalf.
Tray decision: `~/Developer/memory/decisions/20261015-harmony-tray-in-bar-popover.md`.

User-run acceptance checks (some change device state or interrupt audio):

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
10. Check comparison geometry: the panel stays on Top and Hyprland controls
    fullscreen visibility, at y=36 with height 38, while only
    Waybar's 36px row remains reserved on every monitor.
11. Compare battery and network details with existing tools; switch among all
    four popovers and verify their anchors, Escape, and outside-click dismissal.
12. Verify cold load and reload retain Custom icons; middle-click does not switch them.
13. When convenient, test Wi-Fi controls, power-profile selection, and battery
     notifications explicitly. These actions can change device state.
14. Open audio Applications with an application playing or recording. Verify its slider
    remains interactive through live volume feedback and its row disappears when
    the stream ends.

PipeWire state is subscribed through trackers for default devices and application
streams, not polled. Stream delegates retain their controls through volume feedback.
Device readiness gates reads and mute writes. PipeWire connection failures are
reported by Quickshell; visible unavailable state also covers startup and disconnects.

## Dictation

The integration defaults off. Set `dictation.enabled` to `true` in
`~/.config/harmony/settings.json` to enable the root worker live. Omitting it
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

F9 press/release can provide push-to-talk, with a separate shortcut for toggle.
The 2026-10-06 source-install check found neither key in 198 active Hyprland bindings.
Super+X remains Universal cut. Recheck conflicts before adding bindings.
These examples use the installed native Lua API (`hl.bind`, `hl.dsp.exec_cmd`,
and `HL.BindOptions.release` in `/usr/share/hypr/stubs/hl.meta.lua`). The selected
bindings are installed in `~/.config/hypr/bindings/bindings.lua`:

```lua
local dictation = "bash ~/.local/lib/harmony/harmony-panel/dictation.sh "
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
`~/.config/harmony/settings.json`, preserving the other settings:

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

Use the static checks in the [root README](../README.md). Do not record audio,
restart services, reload the compositor, or launch the full shell as automated
verification.

Live capture/transcription/output, service startup and custom overrides, native focus,
scaling, dropdown masks, and physical multi-screen behavior remain unverified and
user-controlled. Decision:
`~/Developer/memory/decisions/20261006-serialize-dictation-through-persistent-worker.md`.

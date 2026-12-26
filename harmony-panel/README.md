# Harmony panel

The panel is part of `harmony-shell.service`. See the [installation guide](../README.md)
for setup and activation. For a source comparison, run `quickshell --path
"$PWD/panel.qml"` from the checkout. Comparison mode does not reserve screen
space. Stop it before starting the primary panel.

## Using the panel

- **Controls** stays at the right edge and does not move during reordering.
  Ctrl+drag a status module to reorder it on all screens; Escape cancels. Drag
  the Tray button to move the whole tray. Order is saved under
  `$XDG_STATE_HOME/harmony/panel-order.json`.
- **Calendar** opens from the clock or `harmony-menu calendar`. Enable Calendar
  for a Google account in GNOME Online Accounts to see a read-only agenda.
  Select calendars in Google Calendar; Harmony does not edit events. Set
  `HARMONY_CALENDAR_EVENTS=0` in the panel environment for date-only mode.
- **Controls** shows brightness, Keep awake and Dark style. The footer opens
  system readings or the session menu. Keep awake blocks automatic idle
  handling through logind, not manual suspend. It does not start or stop hypridle.
- **Session** also opens with `harmony-menu session` (or `harmony-menu system`),
  independent of bar visibility. See the [lock guide](../docs/LOCK.md) for
  locker setup and preview.
- **Network** and **Bluetooth** start discovery while their popups are open
  and the radio is available. Bluetooth releases its own discovery during
  pairing and resumes after success; a failed pair keeps its error visible.
  Closing the popup releases only Harmony's discovery, not another client's.
- **Tailscale** shows routing in account context. Selecting an exit node starts
  routing through it; **None** stops exit-node routing. There is no separate
  switch.
- The **bell** opens history and Do not disturb. The [notification service](../harmony-notifications/README.md)
  owns the data and live cards. History opens with data already available, or
  waits offscreen for a reply or a bounded error.
- **Print** runs the separate native screenshot selector. Screenshots include
  visible notification content by default; set `notifications.includeInScreenshots`
  to `false` to exclude it. The previous screenshot preview is always hidden.
  The recording indicator observes external recordings; it does not start them.

Super+Shift+Space toggles the bar across displays. Hiding the bar releases its
space and closes its popover without stopping background services.

```sh
quickshell ipc --path ~/.local/share/harmony/panel.qml call -- bar toggle
quickshell ipc --path ~/.local/share/harmony/panel.qml call -- bar resetOrder
```

The bar also accepts `show`, `hide` and `visible`. If there is no resident, check
`systemctl --user status harmony-shell.service` and `journalctl --user -u harmony-shell.service`.
To restart just the panel, run
`systemctl --user kill --kill-whom=main --signal=SIGUSR1 harmony-shell.service`.

## Live settings

Merge settings into `${XDG_CONFIG_HOME:-$HOME/.config}/harmony/settings.json`.
Omitted keys use defaults. Invalid saves leave the last valid settings in effect;
check the journal for the field that failed.

```json
{
  "panel": {
    "launcherButton": true,
    "disabledModules": ["audio", "battery"]
  },
  "appearance": {
    "notificationGrouping": false
  }
}
```

- `panel.disabledModules`: `tailscale`, `tunnels`, `bluetooth`, `network`,
  `audio` (both audio buttons) and `battery`. Hiding a button does not disable
  its service. Removing a name restores its saved slot.
- `audio.logicalOutputs` and `audio.logicalInputs` (both default `false`):
  list available routes even when they require different card profiles.
  When switching profiles, the picker prefers one that preserves the other
  direction. Targeted WirePlumber smart filters aren't separate choices.
  Requires `pw-dump` and `wpctl`; if the route inventory cannot be read, the
  picker falls back to live devices.
- Easy Effects manages its own virtual devices; choose the physical device in
  Harmony and use **Effects** to load a saved preset. **No preset loaded**
  reports Easy Effects' preset state, not whether processing is bypassed.
- `panel.launcherButton`, `panel.tunnels` and `panel.trayInline` are opt-in.
  `panel.nowPlaying`, `panel.notificationButton`, `panel.reorderModules`,
  `panel.activeUnderline` and `panel.popupContinuity` default on.
  `panel.hintDelayMs` defaults to 1500 (0 disables hints).
  `panel.edgeInset` sets the horizontal bar content inset.
- `panel.clockPosition` defaults to `"center"`. Set it to `"right"` to put the
  clock immediately left of Controls on all outputs.
- `panel.reservedCenterWidths` reserves a centered gap on named outputs. For
  example, `"reservedCenterWidths": {"eDP-1": 220}` reserves 220 logical pixels
  on `eDP-1`. Use the output name from `hyprctl monitors` and size the gap to
  cover the notch, including any desired clearance. A nonzero reservation
  keeps the status dots and workspaces on the left and Now Playing, status
  icons, and the clock on the right, regardless of `clockPosition`. Widths are
  integers from 0 to 4096, capped at half the bar width. Modules that don't fit are hidden;
  reordering is unavailable on an output while its status row overflows.
- `panel.fullscreenEdgeReveal` defaults off. Enable it to reveal the bar by
  resting on the top pixel of an exclusive fullscreen output. The overlay can
  consume that pixel and prevent direct scanout. Explicitly hiding the bar
  disables the edge.
- `workspaces.animation`: `fade`, `slide` or `none`; `workspaces.durationMs`
  accepts 0–1000.
- `appearance` controls rounded corners, Heavy style and the semantic `popup`
  palette. Tray options are `trayGlyph` (`layers` or `circle`) and `trayBacking`
  (`tile` or `well`). Set `notificationGrouping` to `false` for flat history,
  `notificationDismissAnimation` to `fade` instead of `slide`, or
  `calendarMonthFadeTogether` to `false` to keep the agenda opaque.
- With `appearance.popup.accent.color` set to `"dynamic"`, `darkTone` and
  `lightTone` select Matugen primary tones independently. They default to `30`
  and `70`, respectively. Either accepts a primary tone number or the named
  preset `"material"` or `"zenbones"`. Move a legacy numeric `tones` setting
  to `darkTone`, or copy a legacy named preset to both keys. The old key is
  still read when the corresponding new setting is absent.
- `appearance.fontFamily` and `appearance.monospaceFontFamily` set the shared
  text families for the panel, popups, notifications, OSD, launcher, and
  in-session authentication. If omitted, Harmony uses the Qt system font
  and `"JetBrainsMono Nerd Font"`, respectively. Icon and emoji fonts stay
  separate. The system greeter does not read a user's session settings.
- `appearance.adwaitaPopups` defaults to `false`. Set it to `true` to try the
  Adwaita-styled Controls, Audio (output and microphone), Session, Network,
  Bluetooth, Battery, Calendar, Tailscale, Tunnels, Notification History, and
  Now Playing popups.
  Their QML controls follow the desktop's light or dark style; no GTK runtime is required.
- `bluetooth.popupAgent` controls incoming Bluetooth input-device trust prompts
  while the popup owns the lease. It defaults on; pairing initiated by another
  device is not accepted.
- `network.captivePortalCheck` defaults off and sends no probe traffic when
  off. When enabled, Network can surface a Wi-Fi sign-in prompt; an active
  Tailscale exit node must be cleared first.
- `dictation.enabled` defaults off. Enable it after configuring
  [Voxtype](../docs/INTEGRATIONS.md#voxtype). Settings appear in the microphone
  popup when supported; observation alone never starts recording. The
  `~/.local/lib/harmony/harmony-panel/dictation.sh` client accepts `start`,
  `stop` and `toggle` for user bindings.

See [Settings.js](Settings.js) for accepted values and
[desktop integrations](../docs/INTEGRATIONS.md) for wallpaper, idle policy,
low-battery policy and OSD bindings.

## Development

The [design language](DESIGN_LANGUAGE.md) defines popup composition and motion.
[STYLE.md](STYLE.md) covers component contracts; [BACKEND.md](BACKEND.md)
covers observations, action ownership and failures.

Run `make check` and an isolated install from the source root. On your desktop,
verify popup focus and placement across displays, radio state and discovery,
and notification capture with sample content. Static checks do not exercise
live radio, account, capture or session actions.

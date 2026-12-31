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
- **Calendar** opens from the clock or `harmony-ipc panel calendar toggle`. Enable Calendar
  for a Google account in GNOME Online Accounts to see a read-only agenda.
  Select calendars in Google Calendar; Harmony does not edit events. Set
  `HARMONY_CALENDAR_EVENTS=0` in the panel environment for date-only mode.
- **Controls** shows brightness and Dark style. The footer opens system
  readings or the session menu. When Harmony idle handling is enabled, Keep
  awake blocks automatic idle handling through logind, not manual suspend.
- **Session** also opens with `harmony-ipc panel session toggle`,
  independent of bar visibility. See the [lock guide](../docs/LOCK.md) for
  locker setup and preview.
- **Network** and **Bluetooth** start discovery while their popups are open
  and the radio is available. Bluetooth releases its own discovery during
  pairing and resumes after success; a failed pair keeps its error visible.
  Closing the popup releases only Harmony's discovery, not another client's.
  When firewalld is running, expand the connected Wi-Fi network to select a
  **Firewall zone**. NetworkManager applies the choice immediately and saves it
  for future joins. **Default** clears the profile override. Zones that accept
  incoming connections by default (`ACCEPT`), such as the stock `trusted`
  zone, ask for confirmation first.
- **Tailscale** shows routing in account context. Selecting an exit node starts
  routing through it; **None** stops exit-node routing. There is no separate
  switch.
- The **bell** opens history and Do not disturb. The [notification service](../harmony-notifications/README.md)
  owns the data and live cards. History opens with data already available, or
  waits offscreen for a reply or a bounded error.
- **Print** runs the separate native screenshot selector. Screenshots include
  whatever is already visible, including notifications and the previous screenshot
  preview. Starting or canceling a capture doesn't dismiss either.
  See [optional screenshot bindings](../docs/ACTION_HELPERS.md#screenshots-and-recording-status)
  to make Print capture the focused display directly.
  The recording indicator observes external recordings; it does not start them.

Super+Shift+Space toggles the bar across displays. Hiding the bar releases its
space and closes its popover without stopping background services.

```sh
harmony-ipc panel bar toggle
harmony-ipc panel bar resetOrder
```

The bar also accepts `show`, `hide` and `visible`. If there is no resident, check
`systemctl --user status harmony-shell.service` and `journalctl --user -u harmony-shell.service`.
To restart just the panel, run
`systemctl --user kill --kill-whom=main --signal=SIGUSR1 harmony-shell.service`.

## Screenshot backend

The panel starts the shared Python listener (`backend_server.py`) at startup,
not on capture. Screenshots are the only operations it serves so far.

The handler writes one private PNG. A clipboard failure doesn't
prevent saving. Dismiss the preview to save the original or select it to
annotate with Satty. Escape in the selector still cancels before capture.
If Satty fails or produces no valid output (including Escape or copy only),
Harmony saves the staged original or leaves an already saved file untouched.
Editing from a saved screenshot's notification atomically replaces that file
only after validating the private edit and checking the original is unchanged.
A detected external change leaves the file alone. That check
can't exclude an external writer racing the final rename.

For a **source-only check**, run `quickshell --path "$PWD/screenshot-preview.qml"`
from the checkout. This starts only the screenshot workflow, without
deploying, changing settings or taking a screenshot.
In another terminal in the checkout, check readiness:

```sh
quickshell ipc --path "$PWD/screenshot-preview.qml" call screenshotPreview status
```

Once `listenerReady` and `workerReady` are true and `error` is empty,
replace `status` with `capture` or `captureDisplay` for a real screenshot.
Call `preview false`
before capture to save directly and notify after the overlay closes, or
`preview true` to restore the preview.
These actions use the real desktop, clipboard and screenshot folder. Live
verification of focus, mixed-scale output, clipboard, notifications and
Satty is still required. The guardian continues accepted edits and recovery
after listener failure. If the guardian itself dies, check the screenshot
folder and private runtime original manually. Nothing replays on restart.

Finish or cancel the selection, dismiss any preview and finish editing first.
Stop only the trial from the checkout:

```sh
quickshell kill --path "$PWD/screenshot-preview.qml"
```

## Live settings

Edit `${XDG_CONFIG_HOME:-$HOME/.config}/harmony/settings.jsonc`. It accepts
plain JSON, `//` and `/* … */` comments, and trailing commas. Omitted keys use
defaults. Invalid saves leave the last valid panel settings in effect; check
the journal for the field that failed.

If you already have `settings.json`, Harmony reads it until `settings.jsonc`
exists. You can rename it whenever you like without editing its contents.
If both exist, `settings.jsonc` wins; the files are not merged.

For editor completion and validation, copy the `$schema` reference from the
settings example for your release. It points to the schema at that release's
tag. For development or offline editing, use `"$schema": "./settings.schema.json"`
with the [local schema](../config/harmony/settings.schema.json) next to your
settings. Setup preserves existing settings, including their `$schema` reference.
The schema flags unknown keys as likely typos; Harmony still ignores them and
enforces cross-field rules at runtime.

```jsonc
{
  "$schema": "./settings.schema.json",
  "panel": {
    "launcherButton": true,
    "disabledModules": ["audio", "battery"],
  },
}
```

- `panel.disabledModules`: `tailscale`, `tunnels`, `bluetooth`, `network`,
  `audio` (both audio buttons) and `battery`. Hiding a button does not disable
  its service. Removing a name restores its saved slot.
- Audio pickers list available routes even when they require different card profiles.
  When switching profiles, the picker prefers one that preserves the other
  direction. Targeted WirePlumber smart filters aren't separate choices.
  Requires `pw-dump` and `wpctl`; if the route inventory cannot be read, the
  picker falls back to live devices.
- Easy Effects manages its own virtual devices; choose the physical device in
  Harmony and use **Effects** to load a saved preset. **No preset loaded**
  reports Easy Effects' preset state, not whether processing is bypassed.
- `panel.launcherButton`, `panel.trayInline` and `panel.tupleButton` are opt-in.
  Set `"tupleButton": true` under `panel` to show the Tuple popover. It uses the
  installed Linux `tuple` CLI (`PATH`, then `~/.local/bin` and `~/bin`). State
  observation can start the Tuple daemon. Sign in through Tuple before use.
  Search People or Rooms to start or join a call. The active-call view shows
  mute, share and leave controls. Tuple's icon shows a dot while you're sharing
  your screen, or a ring if Harmony loses share status after an active share.
  Share screen hands off to Tuple's native picker. Harmony rechecks the call
  before invoking `share` or `unshare`; the legacy commands cannot take a call
  ID. Incoming calls and remote-control permissions stay with Tuple.

  To diagnose a slow open, click the Tuple icon and find `harmony opening timing`
  with `"kind":"tuple"` in the shell journal. Times are milliseconds from
  activation. `firstVisibleFrameMs` is the first nontransparent frame;
  `firstSettledFrameMs` is the first frame after the opening motion;
  `firstContentFrameMs` is the first frame with the selected view's results or
  error. `fullyRenderedMs` is the first frame meeting both conditions. These
  measure Qt frame submission, not when the compositor displays the frame.

  `panel.hintDelayMs` defaults to 1500 (0 disables hints).
  `panel.edgeInset` sets the horizontal bar content inset and defaults to `0`
  (no extra inset).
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
- Rest on the top pixel of an exclusive fullscreen output to reveal the bar.
  The overlay can consume that pixel and prevent direct scanout. Explicitly
  hiding the bar disables the edge.
- `workspaces.animation`: `fade`, `slide` or `none`; `workspaces.durationMs`
  accepts 0–1000.
- `appearance` controls the semantic `popup` palette. Inline and popover trays
  share one button glyph: `trayGlyph` defaults to `"layers"` (three dots) and
  also accepts `"circle"`.
- `appearance.popup.surface.opacity` controls the fill in both color schemes
  and defaults to `0.90`. Light mode uses its own tint.
- With `appearance.popup.accent.color` set to `"dynamic"`, `darkTone` and
  `lightTone` select Matugen primary tones for filled controls independently. They default to `30`
  and `70`, respectively. Either accepts a primary tone number or the named
  preset `"material"` or `"zenbones"`. Move a legacy numeric `tones` setting
  to `darkTone`, or copy a legacy named preset to both keys. The old key is
  still read when the corresponding new setting is absent. Accent text, icons,
  and other marks on the surface use Matugen's `primary` role instead, for
  a lighter shade on dark surfaces and a darker shade on light surfaces.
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

See [Settings.js](Settings.js) for runtime validation and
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

# Action boundaries

Harmony includes its own shell entrypoints, resident backends, and SSH tunnel
tool. It does not vendor a desktop distribution's launch, session, brightness,
capture, or OSD scripts.

## Included commands

- `harmony-ipc`: a native Quickshell IPC call without a config path in the caller.
- `tunnelctl`: optional SSH tunnels managed through user services. No tunnel
  definitions, credentials, or SSH configuration are bundled.

The Arch package installs these commands in `/usr/bin`. Installation does not
execute them or activate desktop services.

Use `harmony-ipc RESIDENT TARGET FUNCTION [ARG ...]` for direct bindings.
`RESIDENT` is `panel`, `wallpaper`, or `notifications`; `TARGET`, `FUNCTION`,
and any arguments are the existing Quickshell IPC names and arguments. For
example, `harmony-ipc wallpaper wallpaper next` selects the wallpaper resident
and calls `next` on its `wallpaper` target. The wrapper doesn't start or retry
anything. It passes through the IPC reply and exit status unless the call
times out after two seconds. A reply of `false` is not a transport error.

Bind `harmony-ipc panel launcher toggle` to open or close the launcher.
The shell coordinator waits for the supervised launcher if it is starting or
recovering, then sends the toggle once. The immediate IPC reply says whether
the panel accepted the request, not whether the launcher opened.

## Direct tool handoffs

Online Accounts and help links use direct application/URL launches.
Session actions use `harmony-lock` and standard systemd power commands.
Log out uses `uwsm stop` and is available only in a detected UWSM session.
Harmony does not pre-close windows, clear unrelated state, or manage brightness.
The lock path checks that the locker exists before submitting it.

Native audio input uses the resident controller and bounded `wpctl` commands;
the shared LED observer owns hardware LED synchronization. No OSD compatibility
wrapper or copied brightness/monitor helpers are included.

## Screenshots and recording status

Screenshots use the native Quickshell selection service and result preview.
With the Hyprland integration selected, `screenshot capture` opens the
selector and `screenshot captureDisplay` captures the focused display without
opening it. With the default integration, both capture the first display
without a selector. Both modes use the same result preview.
Both capture what's visible without dismissing existing UI. A dedicated
Quickshell worker stays warm with no capture window or stream between requests;
the PNG export and clipboard handoff still run in the separate listener.

To opt in, replace your existing Print binding with this pair. The dedicated
screenshot key is `KEY_SELECTIVE_SCREENSHOT` (evdev 634); Hyprland uses XKB
`code:642`.

```lua
local screenshot = "harmony-ipc panel screenshot "
hl.bind("Print", hl.dsp.exec_cmd(screenshot .. "captureDisplay"),
  { description = "Screenshot focused display" })
hl.bind("code:642", hl.dsp.exec_cmd(screenshot .. "capture"),
  { description = "Open screenshot selector" })
```

The unused Capture strip, its shortcut, and its recording/OCR backend are not
included. The bar can observe recorder liveness and submit an explicit,
current-user SIGINT stop request; it does not start or manage an encoder.

## Dependencies and licenses

Install external tools separately; see [dependencies](DEPENDENCIES.md). The
installer does not supply a full compositor configuration or personal app
shortcuts. Existing desktop entries can launch applications directly without
packaged launch wrappers.

Original Harmony code is MIT-licensed. Bundled third-party components retain
their notices in [NOTICE](../NOTICE) and the referenced license files. Helper
verification uses static checks and inert probes, never real capture, audio,
connectivity, authentication, power, or session actions.

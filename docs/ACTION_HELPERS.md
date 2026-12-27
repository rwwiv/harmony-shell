# Action boundaries

Harmony includes its own shell entrypoints, resident backends, and SSH tunnel
tool. It does not vendor a desktop distribution's launch, session, brightness,
capture, or OSD scripts.

## Included commands

- `harmony-launcher`: resident launcher shortcut and explicit startup options.
- `harmony-menu`: bounded IPC to already-running native Harmony surfaces.
- `tunnelctl`: optional SSH tunnels managed through user services. No tunnel
  definitions, credentials, or SSH configuration are bundled.

Put `~/.local/bin` on the session's `PATH`. Installation does not execute these
commands or activate desktop services.

## Direct tool handoffs

Online Accounts and help links use direct application/URL launches.
Session actions use `harmony-lock`, `uwsm stop`, and standard systemd power commands,
without pre-closing windows, clearing unrelated state, or managing brightness.
The lock path checks that the locker exists before submitting it.

Native audio input uses the resident controller and bounded `wpctl` commands;
the shared LED observer owns hardware LED synchronization. No OSD compatibility
wrapper or copied brightness/monitor helpers are included.

## Screenshots and recording status

Screenshots use the native Quickshell selection service and result preview.
`screenshot capture` opens the selector; `screenshot captureDisplay` captures
the focused display without opening it. Both use the same result preview.
Both capture what's visible without dismissing existing UI. A dedicated
Quickshell worker stays warm with no capture window or stream between requests;
the PNG export and clipboard handoff still run in the separate listener.

To opt in, replace your existing Print binding with this pair. The dedicated
screenshot key is `KEY_SELECTIVE_SCREENSHOT` (evdev 634); Hyprland uses XKB
`code:642`.

```lua
local screenshot = [[timeout --kill-after=1s 2s /usr/bin/quickshell ipc --path "$HOME/.local/share/harmony/panel.qml" call -- screenshot ]]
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

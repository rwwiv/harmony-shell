# Action boundaries

Harmony includes its own shell entrypoints, resident backends, and SSH tunnel
tool. It does not vendor a desktop distribution's launch, session, brightness,
capture, or OSD scripts.

## Included commands

- `harmony-launcher`: resident launcher shortcut and explicit startup options.
- `qs-dmenu`: a one-shot picker for scripts.
- `harmony-menu`: bounded IPC to already-running native Harmony surfaces.
- `tunnelctl`: optional SSH tunnels managed through user services. No tunnel
  definitions, credentials, or SSH configuration are bundled.

Put `~/.local/bin` on the session's `PATH`. Installation does not execute these
commands or activate desktop services.

## Direct tool handoffs

Audio settings open `wiremix`, Bluetooth settings open `bluetui`, and network
settings open `nmtui` through `xdg-terminal-exec`. The panel submits a bounded,
fixed Hyprland launch transaction; the terminal application's lifetime is not
bounded by that timeout. Settings handoffs do not unblock radios or implement
window-focus/reuse logic. Only compositor admission is acknowledged, not app
readiness. Harmony-specific terminal window rules live in `harmony.lua`.

Online Accounts and help links likewise use direct application/URL launches.
Session actions use `harmony-lock`, `uwsm stop`, and standard systemd power commands,
without pre-closing windows, clearing unrelated state, or managing brightness.
The lock path checks that the locker exists before submitting it.

Native audio input uses the resident controller and bounded `wpctl` commands;
the shared LED observer owns hardware LED synchronization. No OSD compatibility
wrapper or copied brightness/monitor helpers are included.

## Screenshots and recording status

Screenshots use the native Quickshell selection service and result preview.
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

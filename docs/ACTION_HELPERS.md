# Action boundaries

Harmony includes its own shell entrypoints and resident backends.
It does not vendor a desktop distribution's launch, session, brightness,
capture, or OSD scripts.

## Included commands

- `harmony-ipc`: a native Quickshell IPC call without a config path in the caller.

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

## SSH tunnels

Use **Tunnels** to create, enable, retry or stop a forward. Enabling also
restores it at the next graphical login. OpenSSH runs noninteractively:
configure the host key and key or agent first. A connected row means SSH
confirmed the forwarding request, not that the destination application is
healthy. Reverse Unix socket reconnects may require the remote administrator
to configure `StreamLocalBindUnlink`.

Harmony leaves connected tunnels alone when locking. New starts and
reconnects wait in `start-pre` until unlock, before SSH can prompt the
agent. This doesn't cancel an authentication request already in progress.

The package includes `harmony-tunnel@.service`. There is no `tunnelctl
install` step. Saved definitions stay in `$XDG_CONFIG_HOME/tunnelctl/`
(normally `~/.config/tunnelctl/`). Enabling or retrying generates a private
environment file under `$XDG_CONFIG_HOME/harmony/tunnels/`. Stop the tunnel
before editing its JSON, then enable it again. Do not edit the generated file.

### Moving an existing tunnel

Before upgrading, note which tunnels are enabled. Turn them off in the old
panel or run the following for each legacy instance. This interrupts that
tunnel. Don't do it from a session that depends on it.

```bash
name=YOUR_TUNNEL
systemctl --user disable --now "tunnelctl@$name.service"
systemctl --user show "tunnelctl@$name.service" -p ActiveState -p UnitFileState
```

Expect `ActiveState=inactive` and `UnitFileState=disabled`. If not, check
`systemctl --user status "tunnelctl@$name.service" --no-pager` before
continuing. For a prototype trial, run `python3 -B dev/examples/tunnels/trial.py
stop "$name"` from the checkout instead. Harmony blocks the new controls
while a legacy or trial instance with that name is active or enabled.

After upgrading, run `systemctl --user daemon-reload` and load the updated
panel. Turn the previously enabled rows back on, then check:

```bash
systemctl --user show "harmony-tunnel@$name.service" -p ActiveState -p SubState -p UnitFileState
```

Expect `active`, `running` and `enabled`. If it keeps retrying, inspect
`journalctl --user -u "harmony-tunnel@$name.service" -n 30 --no-pager`
and the row's details. Correct the cause and choose **Retry**. To roll
back, turn the new row off before restoring the old package and enabling
the old unit. Neither the installer nor the panel migrates running connections.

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

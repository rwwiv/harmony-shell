# Desktop integrations

## Hyprland

Setup installs `integrations/hyprland/harmony.lua` to
`~/.config/hypr/harmony.lua`. It does not touch the main Lua configuration or
bindings. Load `require("harmony")` once in the main configuration. The module
owns outside-press handling, bar modifier feedback, native OSD events, lock feedback, and Harmony
authentication window rules. Keep these rules in that module.

The unfocused bar may receive pointer presses without keyboard modifiers.
Non-consuming observers report Ctrl+left presses over the bar and Escape
during that press. Only a matching local press and drag can move a module.
The focused application can still receive Escape.

The module requires Hyprland's Lua API, including `hl.bind`, `hl.dispatch`,
`hl.dsp.event`, `hl.get_layers`, and `hl.get_cursor_pos`. It does not require an
installer-built compositor. Verify your version before enabling it; the live
baseline is 0.57.2. After your configuration change, run the ordinary reload
yourself and inspect `hyprctl configerrors`. Do not restart the compositor to
test setup.

## Desktop wallpaper

`harmony-shell.service` launches the panel, wallpaper, idle, notifications,
and launcher as independent residents. It restarts each independently.
Setup no longer installs the old panel, launcher, and notification units.
Disable those units if they are still enabled. Polkit and the locker remain
outside the coordinator.

For a panel-only restart, run
`systemctl --user kill --kill-whom=main --signal=SIGUSR1 harmony-shell.service`.
`SIGUSR2` restarts only wallpaper. The journal logs each resident's PID and
outcome.

Stop the external wallpaper daemon and hotplug helper so Harmony is the only
wallpaper renderer.

In `${XDG_CONFIG_HOME:-$HOME/.config}/harmony/settings.jsonc`, set
`"wallpaper": {"image": "/path/to/image.jpg"}` or
`"wallpaper": {"folder": "/path/to/wallpapers"}`.
If `settings.jsonc` is absent, Harmony still reads `settings.json`.
In folder mode Harmony shuffles every 15 minutes without repeating until it
has shown every image. Set `intervalMinutes` in the `wallpaper` object to
change the cadence (1–1440 minutes) or to `0` for manual shuffle only. Bind
`quickshell ipc --path ~/.local/share/harmony/wallpaper.qml call -- wallpaper next`
to pick another image. The wallpaper process saves the current selection and shuffle history in
`${XDG_STATE_HOME:-$HOME/.local/state}/harmony/wallpaper.json` so
they survive panel restarts and the locker can read the selection independently.
If the wallpaper setting is omitted, Harmony doesn't draw a desktop wallpaper.

Harmony maps one non-interactive background surface per output, retains the
previous image when a replacement can't be decoded, and skips fades when
reduced motion is enabled. During testing, the panel journal logs selection
wait, image load, and first frame submission. Check native rendering, hotplug, and reduced motion before
uninstalling the old backend.

## Idle handling

Harmony supervises an idle resident independently of the panel. Idle handling
is off by default. Stop `hypridle.service` before adding this section to
`~/.config/harmony/settings.jsonc`; the idle bridge refuses to start alongside
it. Leave the old unit installed while validating lock, sleep and wake.

```json
{
  "idle": {
    "enabled": true,
    "lockSeconds": 300,
    "suspendSeconds": 600
  }
}
```

Both timeouts are measured from last activity. Suspend must be later than
lock. Keep awake, Wayland inhibitors, D-Bus screensaver inhibitors, and
logind idle inhibitors suppress idle actions, not lid-close or manual sleep.
For any sleep request, the resident uses a logind delay inhibitor, which
it releases when the Wayland lock is confirmed or its three-second
deadline expires. Logind caps the delay independently; a failed lock
doesn't veto sleep. The resume hook
uses `system-wake` from your session's PATH. The locker is started by
Hyprland, not in the coordinator's service.

The panel-only restart leaves idle running. To roll back, set `idle.enabled`
to `false` and start `hypridle.service` again.
Replace any shortcut that stops or starts Hypridle with Harmony's Keep awake
action: `quickshell ipc --path ~/.local/share/harmony/panel.qml call -- idle toggleKeepAwake`.

## Low-battery power profile

To replace `powermon.service`, stop it and add this section to
`~/.config/harmony/settings.jsonc`:

```json
{
  "power": {
    "lowBattery": {
      "enabled": true,
      "lowPercent": 20,
      "recoverPercent": 25
    }
  }
}
```

The policy is off by default. At or below the low threshold on battery, it
switches to Power Saver. On AC or above the recovery threshold it restores
the previous profile, unless the profile changed manually in the meantime.
It listens to UPower and the power-profiles daemon over D-Bus and confirms
its writes by reading the active profile back. Session restarts preserve
the episode in `$XDG_STATE_HOME/harmony/power.json` (normally under
`~/.local/state`). An interrupted, unconfirmed switch never causes a later
restore. Finish any active episode under the old service before switching;
Harmony does not import the old service's state.

The panel also watches `ActiveProfile` on the power-profiles daemon independently
of the low-battery policy. A confirmed change, including one made by a hardware
Mode key, shows the new profile on the focused screen. Starting Harmony or
reconnecting to the daemon does not show an OSD.

On ThinkPads where the Mode key updates the kernel profile before the daemon
reports it, set `"acpiProfileOsd": true` inside `"power"` in
`~/.config/harmony/settings.jsonc`. This starts a resident `acpi_listen` that
triggers a short, read-only check of `/sys/firmware/acpi/platform_profile`
after a ThinkPad profile-toggle event. A recognized kernel transition shows
immediately and its later D-Bus echo is suppressed. If no usable changed
profile is read, the daemon notification still supplies feedback. Harmony
does not bind the key or set the profile.

## Keyboard shortcuts

`harmony-menu keybinds` toggles the resident shortcut sheet through bounded
IPC. The integration does not assign a shortcut.

The sheet snapshots `hyprctl -j binds` on opening. Only described bindings are
shown; internal Harmony observers and lid-switch hooks are omitted. It groups
whole sections, measures the real renderer to balance their heights, and pins
the current section header in each column until the next one pushes it out.
Filtering matches keys, actions, categories, and original physical codes.
Key names remain atomic when wrapping; long names take a full-width line rather
than breaking inside a word or overlapping the action.

`Hyper` means Super+Ctrl+Alt+Shift; `Meh` means Ctrl+Alt+Shift. These are display
aliases only: the actual bindings are unchanged, and expanded names remain
searchable. The footer shows both expansions inline with Esc, using dmenu's
dim 11px monospace hints, 20px inset, and 32px height. The filter placeholder
matches; entered queries remain at full contrast. Narrow layouts show compact
alias names with the full legend available on hover.

Optional XKB lookup uses the main keyboard's reported configuration and active
layout group. Custom global keymap files and unresolved symbols keep their
numeric code labels. Lookup failure does not discard the binding list. Reads and
compilation are bounded and canceled on close; the sheet never executes binding
commands or polls while closed.

Esc, an outside click, another toggle, or opening another exclusive Harmony
surface dismisses it. Notification history is excluded while it is open, and
capture waits for compositor-confirmed release of its layer. Set
`HARMONY_KEYBINDS=0` in the panel service environment to disable the surface.

## Notifications and OSD

Do not run competing notification servers. Stop or disable the existing owner
through its normal mechanism before starting Harmony. The panel unit pulls in
the standalone notification service. Setup installs but does not activate it.
See the [notification guide](../harmony-notifications/README.md) for activation
and IPC.

Native OSD runs in the resident panel. To bind audio, brightness or media
without spawning an IPC client, call the installed Harmony Lua module from
the key callback. For example, after loading `harmony.lua`:

```lua
hl.bind("XF86MonBrightnessUp", function()
  harmony_outside.osd("brightness", 5)
end, { repeating = true, locked = true, description = "Brightness up" })
hl.bind("XF86AudioNext", function()
  harmony_outside.osd("media-next", 0)
end, { locked = true, description = "Next track" })
```

When moving an existing `osd admitV1` binding, keep its action, value and key
flags. Install both the updated integration and panel before switching the
bindings. Existing `audio(action, value)` callbacks and direct IPC still work.
Do not bind two feedback providers to the same key.

## Voxtype

Setup installs only the theme package at `~/.config/voxtype/osd/harmony/`.
Select `frontend = "quickshell"`, `style = "harmony"`, and `layout = "custom"`
in Voxtype's existing `[osd]` configuration; preserve your transcription backend, language,
hotkeys, audio devices, and service configuration. See the installed/source
[theme README](../integrations/voxtype/osd/harmony/README.md) for the exact keys.
Enable Harmony's dictation feature in `~/.config/harmony/settings.jsonc` only
after Voxtype works independently. `voxtype-osd.toml` is a package manifest, not
a replacement main configuration. The theme alone does not install or start
the dictation engine, its audio bridge, or a microphone capture process.

## Authentication

The Polkit service uses Quickshell's native agent. It does not replace PAM,
authorization policy, or the system Polkit daemon. Keep your existing agent
until you explicitly switch and verify registration. See
[Polkit activation and rollback](../harmony-polkit/README.md).

## Installation precedents

- [Quickshell distribution guide](https://quickshell.org/docs/v0.3.2/guide/distribution/):
  named user configs under `~/.config/quickshell/<name>`, distro configs under
  an XDG config directory. [Explicit paths are supported](https://quickshell.org/docs/v0.3.2/guide/introduction/).
- [Caelestia](https://github.com/caelestia-dots/shell/blob/main/CMakeLists.txt):
  `/etc/xdg/quickshell/caelestia` by default; manual dotfile installs use a named
  Quickshell config. Desktop dotfiles and package installation are separate.
- [Noctalia's Quickshell-era Nix package](https://github.com/noctalia-dev/noctalia/blob/v4.5.0/nix/package.nix):
  a packaged runtime selected by explicit path. Current Noctalia is no longer
  the same plain-Quickshell installation model.
- [DankMaterialShell 1.6](https://duxlabs.dev/blog/v1-6-release): shell resources
  embedded in the DMS binary, with separate setup/autostart integration.

Harmony's explicit-path runtime preserves the currently installed locations.
Source and machine configuration remain separate, and installing files does
not activate desktop services.

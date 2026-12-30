# Desktop integrations

## Hyprland

Run `harmony-config hyprland` to set `"compositor": "hyprland"` in Harmony
settings and copy the packaged helper to `${XDG_CONFIG_HOME:-$HOME/.config}/hypr/harmony.lua`.
It won't overwrite a different helper or edit your main Hyprland file. If
you maintain a custom copy, set the compositor field yourself. Load
`require("harmony")` once in the main configuration. The module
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

An omitted compositor field or `"compositor": "default"` uses layer-shell
keyboard focus for the launcher and full-display screenshots of the first
output. Workspace controls, fullscreen edge reveal, and the keybind sheet
need a compositor integration. The Lock action uses the systemd-managed
Wayland locker on either path.
`harmony-config default` selects the fallback without removing Lua files
or changing what Hyprland loads.

## Desktop wallpaper

`harmony-shell.service` launches the panel, wallpaper, idle, notifications,
and launcher as independent residents. It restarts each independently.
The package does not ship the old panel, launcher, and notification units.
Disable those units if they are still enabled. Polkit and the locker remain
outside the coordinator.

For a panel-only restart, run
`systemctl --user kill --kill-whom=main --signal=SIGUSR1 harmony-shell.service`.
`SIGUSR2` restarts only wallpaper. The journal logs each resident's PID and
outcome.

Stop the external wallpaper daemon and hotplug helper so Harmony is the only
wallpaper renderer.

In `${XDG_CONFIG_HOME:-$HOME/.config}/harmony/settings.jsonc`, set
`"wallpaper": {"session": {"image": "/path/to/image.jpg"}}` or
`"wallpaper": {"session": {"folder": "/path/to/wallpapers"}}`.
The older flat `wallpaper.image` and `wallpaper.folder` forms still work and
keep the locker's direct image-loading behavior.
If `settings.jsonc` is absent, Harmony still reads `settings.json`.
In folder mode Harmony shuffles every 15 minutes without repeating until it
has shown every image. Set `intervalMinutes` in `wallpaper.session` to
change the cadence (1–1440 minutes) or to `0` for manual shuffle only. Bind
`harmony-ipc wallpaper wallpaper next`
to pick another image. The wallpaper process saves the current selection and shuffle history in
`${XDG_STATE_HOME:-$HOME/.local/state}/harmony/wallpaper.json` so
they survive panel restarts and the locker can read the selection independently.
If the wallpaper setting is omitted, Harmony doesn't draw a desktop wallpaper.
With `wallpaper.session`, the wallpaper resident caches a JPEG for the locker
at the original dimensions before applying a new image. The locker renders
the blur at display time. The helper uses installed Qt 6 raster codecs (for example,
`qt6-imageformats` adds WebP and TIFF on Arch). SVG is not supported. The
helper requires a regular file, limits decoded pixels, memory, and runtime,
and keeps the previous wallpaper and cache if preparation fails.
The locker doesn't open the original image in this mode.

Harmony maps one non-interactive background surface per output, retains the
previous image when a replacement can't be decoded, and skips fades when
reduced motion is enabled. During testing, the panel journal logs selection
wait, image load, and first frame submission. Check native rendering, hotplug, and reduced motion before
uninstalling the old backend.

## Idle handling

Harmony supervises an idle resident independently of the panel. Idle handling
is off by default and requires Wayland idle notifications, Wayland session
locking, and logind. Enable it in
`~/.config/harmony/settings.jsonc` only if you
want Harmony to own automatic lock and suspend. Stop any other idle daemon
first; Harmony doesn't detect or manage external idle daemons.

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
doesn't veto sleep. After resume the Hyprland integration requests display
power on so no extra input is needed. Generic idle policy does not control
display power. An on-demand systemd user service owns the locker independently
of the shell coordinator.

Harmony restores D-Bus screensaver inhibitors across shell restarts only
for clients still connected to the same session bus. The private registry
under `$XDG_RUNTIME_DIR/harmony/` stores the bus ID, unique client names
and cookies, not application names or reasons.

Keep awake appears in Controls only while Harmony idle handling is enabled.
The idle resident holds the setting in memory: it survives a panel-only
restart and resets when idle handling or Harmony is restarted. It is not
saved in settings or state files. The shortcut action
`harmony-ipc panel idle toggleKeepAwake` has no effect when idle handling is
disabled. To return to an external daemon, set `idle.enabled` to `false` and
manage that daemon separately.

## Low-battery power profile

If Harmony should manage your low-battery power profile, stop any other tool
that changes profiles on low battery and add this section to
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

`harmony-ipc panel keybinds toggle` toggles the resident shortcut sheet through bounded
IPC. The integration does not assign a shortcut.

The Hyprland integration translates `hyprctl -j binds` on opening. The sheet
consumes key names or physical codes, modifiers, descriptions and context
without receiving executable commands. Only described bindings are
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
through its normal mechanism before starting Harmony. The shell coordinator
starts the standalone notification resident. Installation doesn't activate it.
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

Copy `/usr/share/harmony/integrations/voxtype/osd/harmony/` into
`~/.config/voxtype/osd/` to make the theme available to Voxtype.
Select `frontend = "quickshell"`, `style = "harmony"`, and `layout = "custom"`
in Voxtype's existing `[osd]` configuration; preserve your transcription backend, language,
hotkeys, audio devices, and service configuration. See the installed/source
[theme README](../integrations/voxtype/osd/harmony/README.md) for the exact keys.
`voxtype-osd.toml` is a package manifest, not a replacement main configuration.
Voxtype owns recording, settings, and the OSD. Replace any
`harmony-ipc panel dictation start`, `stop`, or `toggle` bindings with
`voxtype record start`, `stop`, or `toggle` respectively. The old
`dictation` and `backend.dictation` settings can be removed from Harmony's
settings file. Installing the theme does not start Voxtype or change its
configuration.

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

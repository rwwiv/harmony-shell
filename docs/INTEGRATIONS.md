# Desktop integrations

## Hyprland

Setup installs `integrations/hyprland/harmony.lua` to
`~/.config/hypr/harmony.lua`. It does not touch the main Lua configuration or
bindings. Load `require("harmony")` once after ordinary bindings. The module
owns outside-press handling, native OSD events, lock feedback, and Harmony
authentication window rules. Keep these rules in that module.

The module requires Hyprland's Lua API, including `hl.bind`, `hl.dispatch`,
`hl.dsp.event`, `hl.get_layers`, and `hl.get_cursor_pos`. It does not require an
installer-built compositor. Verify your version before enabling it; the live
baseline is 0.57.2. After your configuration change, run the ordinary reload
yourself and inspect `hyprctl configerrors`. Do not restart the compositor to
test setup.

## Keyboard shortcuts

The Harmony Lua module replaces **Super+K** with a native compositor event for
the resident shortcut sheet. To choose another shortcut, override it after
`require("harmony")` in your own bindings. `harmony-menu keybinds` toggles the same
surface through bounded IPC; neither route starts a separate UI or Python process.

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

Esc, an outside click, Super+K again, or opening another exclusive Harmony
surface dismisses it. Notification history is excluded while it is open, and
capture waits for compositor-confirmed release of its layer. Set
`HARMONY_KEYBINDS=0` in the panel service environment to disable the surface;
remove/override the Lua shortcut separately if you also want to free Super+K.

## Notifications and OSD

Do not run competing notification servers. To use Harmony's separate service,
stop/disable your existing notification server through its normal mechanism,
then create the marker and enable the service yourself:

```sh
mkdir -p ~/.config/harmony
touch ~/.config/harmony/notification-service
systemctl --user enable --now harmony-notifications.service
```

Read the panel's notification documentation before switching an already-running
panel from its legacy in-process backend. The setup script never performs this
handoff. The shipped panel service wants the notification service, whose
`ConditionPathExists` keeps it inactive without the marker.

Native OSD runs in the resident panel. Audio bindings can call the Lua module's
`audio(action, value)` method; other event types use the panel's OSD IPC. The
old opt-in marker and compatibility wrapper are no longer used. Existing
audio/media bindings are user configuration, not setup output; do not give
multiple feedback providers ownership of the same keys.

## Voxtype

Setup installs only the theme package at `~/.config/voxtype/osd/harmony/`.
Select `frontend = "quickshell"`, `style = "harmony"`, and `layout = "custom"`
in Voxtype's existing `[osd]` configuration; preserve your transcription backend, language,
hotkeys, audio devices, and service configuration. See the installed/source
[theme README](../integrations/voxtype/osd/harmony/README.md) for the exact keys.
Enable Harmony's dictation feature in `~/.config/harmony/settings.json` only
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

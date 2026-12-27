# Harmony Shell

A Wayland desktop shell built with Quickshell: panel, launcher, notifications,
OSD, keyboard shortcut reference, screenshot UI, authentication agent, and a
Voxtype OSD theme. Hyprland is an optional compositor integration.

## Install

Use Arch Linux with Quickshell 0.3.2, Python 3.11 or newer, and systemd user
services in a Wayland session. See [dependencies](docs/DEPENDENCIES.md) for
compositor protocol requirements and optional features. The live baseline
is Hyprland 0.57.2 with Quickshell 0.3.2; other compositors aren't yet verified.

`makepkg -fsi` from the checkout builds and installs the shell, locker, and
SDDM theme without activating them. See [Arch packages](deploy/README.md#arch-packages)
for first-time setup, or the [migration guide](docs/ARCH_MIGRATION.md) if you
previously ran `setup.sh`. The old installer is not needed for migration.

Import the graphical session
environment into the systemd user manager using your session manager (UWSM
already handles this). The installed services need `WAYLAND_DISPLAY` and a
session D-Bus. Import `HYPRLAND_INSTANCE_SIGNATURE` too if you're using the
Hyprland integration.

## Connect your desktop

On Hyprland, run `harmony-config hyprland` to select the integration and
install its Lua helper. Load it once after ordinary bindings:

```lua
require("harmony")
```

Use `harmony-ipc panel launcher toggle` to open or close the launcher.
`harmony-ipc panel session toggle` and `harmony-ipc panel network toggle`
open resident panel surfaces. Print addresses the separate
native screenshot service; the old Capture strip and Super+Ctrl+C are retired.
The integration observes native compositor events; it does not supply your
whole Hyprland configuration. See [integration notes](docs/INTEGRATIONS.md).

When the Hyprland integration is selected, `harmony-ipc panel keybinds toggle`
opens the shortcut reference. It reads Hyprland's current described bindings,
groups them into balanced columns, and keeps section headers
visible while scrolling. The sheet grabs input while you edit the
filter; press Enter or click the results to finish editing without clearing
the query. Press Esc, click outside, or toggle again to close. Rows are
reference text, never commands to execute.
Walker and Elephant are not used or installed; the old main/toggle/hardware/share
menus are retired.
The footer explains the Hyper and Meh modifier aliases; expanded names still
work in the filter.

After reviewing the installed files, stop any competing notification server.
If upgrading, disable any old `harmony-panel`, `harmony-launcher`, and
`harmony-notifications` units. The package does not remove or disable users'
existing units.

```sh
systemctl --user daemon-reload
systemctl --user enable --now harmony-shell.service
```

The shell unit supervises the panel, wallpaper, idle, launcher, and notification
residents independently.
Do not run two notification servers or two Polkit agents. Polkit activation is separate,
because registering an agent can present pending authentication requests.
See the [Polkit guide](harmony-polkit/README.md) before switching agents.

The coordinator preloads the launcher at login; it needs no Hyprland
autostart entry.

The native session locker shares the greeter presentation and reads the
[Harmony wallpaper setting](docs/INTEGRATIONS.md#desktop-wallpaper).
`harmony-shell` includes the locker and its PAM profiles. It does not change
idle or key bindings. Review [lock setup and owner validation](docs/LOCK.md)
before launching it.

The resident panel provides native OSD feedback. Use Harmony's native compositor
events or OSD IPC for keybindings; no compatibility wrapper or SwayOSD server is
included. See [integration notes](docs/INTEGRATIONS.md) for Voxtype configuration;
installing its theme alone does not change Voxtype.

## Installed layout

```text
/usr/share/harmony/              QML, artwork, integrations, notices
/usr/lib/harmony/                Private helpers
/usr/bin/                       Harmony commands
/usr/lib/systemd/user/           User unit definitions
/usr/share/sddm/themes/harmony/  Login theme (harmony-sddm only)
~/.config/harmony/               User settings and opt-in markers
~/.local/state/harmony/          Persistent state
```

See the [panel](harmony-panel/README.md), [launcher](dmenu/README.md), and
[notification service](harmony-notifications/README.md) guides for usage and
settings.

## Development and release status

For development on non-Arch Linux, use the [developer home install](docs/DEVELOPMENT.md).

Source checkouts include fake-backed [greeter](docs/GREETER_UI_DESIGN.md#native-preview)
and [locker](docs/LOCK.md#preview-without-locking) previews. Neither preview is
installed or authenticates.

Try the source-only screen-share picker in Hyprland with
`qs -p ./share-picker-preview.qml`. Choose a local window or monitor directly
from its thumbnail. The preview never starts a share or changes portal
settings. Use Ctrl+1/Ctrl+2 to switch source types, the arrow keys to select
a thumbnail, Enter to confirm, and Esc to close.
Set `HARMONY_SHARE_PICKER_MOCK=1` to use sample sources without screen capture.

The optional `harmony-sddm` package supplies the Qt 6 theme without selecting it,
changing PAM, or activating services.

`make check` checks Python, shell, QML, and Lua syntax without starting the shell.
`make package` archives the committed source at `HEAD` under `dist/`. It does
not publish it. The archive can also be built with `makepkg`.
The old automated test suite has been removed; its rewrite is deferred. Static
checks and isolated installation do not verify rendering, authentication,
networking, capture, or hardware. Live behavior still requires owner checks.

The release source includes the current live panel, launcher component snapshot,
Polkit agent, keybind reference, screenshot entrypoint, helpers, Hyprland integration, and Voxtype
theme. Personal settings, accounts, tunnel definitions, caches, logs, and
screenshots are not release inputs.

Harmony's original code is [MIT-licensed](LICENSE). Bundled third-party code,
outlines, and data retain their own licenses; see [NOTICE](NOTICE).
Release checks are in `docs/RELEASING.md` in the source tree.

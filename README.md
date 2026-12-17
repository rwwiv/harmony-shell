# Harmony Shell

A Hyprland desktop shell built with Quickshell: panel, launcher, notifications,
OSD, keyboard shortcut reference, screenshot UI, authentication agent, and a
Voxtype OSD theme.

## Install

Use a graphical Linux installation with Hyprland, Quickshell 0.3.2, Python
3.11 or newer, and systemd user services. See [dependencies](docs/DEPENDENCIES.md)
for OS packages and optional features. No custom Hyprland or Voxtype build is
required by this installer. The live baseline was Hyprland 0.57.2 and Quickshell
0.3.2; older versions are not verified.

From a checkout or unpacked source archive:

```sh
./setup.sh --check
./setup.sh --dry-run
./setup.sh --install
```

The standard install does not fetch packages, use sudo, enable/start services,
reload the compositor, or replace your main Hyprland/Voxtype config.
Existing settings are retained; shipped runtime files are updated in place.
For upgrades, stop Harmony yourself before installation to avoid file-watcher
reloads against a partially updated tree, then restart it after setup succeeds.
The current release supports the default XDG directory layout only.
See [installer details and recovery](deploy/README.md).

For an isolated installation preview, without touching your desktop:

```sh
./setup.sh --install --destdir /path/to/empty/staging-home
```

Put `~/.local/bin` on your session's `PATH`. Import the graphical session
environment into the systemd user manager using your session manager (UWSM
already handles this). The installed services need `WAYLAND_DISPLAY`,
`HYPRLAND_INSTANCE_SIGNATURE`, `XDG_CURRENT_DESKTOP`, and a session D-Bus.

## Connect your desktop

Load the installed `~/.config/hypr/harmony.lua` once, after ordinary bindings,
from your Hyprland Lua configuration:

```lua
require("harmony")
```

Keep your existing launcher/media keybindings unless you choose to replace
them. `harmony-launcher` opens the launcher; `harmony-menu session` and
`harmony-menu network` open resident panel surfaces. Print addresses the separate
native screenshot service; the old Capture strip and Super+Ctrl+C are retired.
The integration observes native compositor events; it does not supply your
whole Hyprland configuration. See [integration notes](docs/INTEGRATIONS.md).

`harmony-menu keybinds` toggles the native keyboard shortcut reference. It reads
Hyprland's current described bindings, groups them into balanced columns, and keeps section headers
visible while scrolling. The sheet grabs input while you edit the
filter; press Enter or click the results to finish editing without clearing
the query. Press Esc, click outside, or toggle again to close. Rows are
reference text, never commands to execute.
Walker and Elephant are not used or installed; the old main/toggle/hardware/share
menus are retired.
The footer explains the Hyper and Meh modifier aliases; expanded names still
work in the filter.

After reviewing the installed files, stop any competing notification server and
start the panel yourself:

```sh
systemctl --user daemon-reload
systemctl --user enable --now harmony-panel.service
```

The panel's systemd unit pulls in Harmony's standalone notification service.
Do not run two notification servers or two Polkit agents. Polkit activation is separate,
because registering an agent can present pending authentication requests.
See the [Polkit guide](harmony-polkit/README.md) before switching agents.

The launcher has its own user service. The shortcut starts it on demand;
run `systemctl --user enable --now harmony-launcher.service` after `daemon-reload`
to preload it at login. On upgrade, remove the old Hyprland
`harmony-launcher start` autostart entry and run the previous
`harmony-launcher stop` before replacing the launcher files.

The native session locker shares the greeter presentation and reads
`~/.config/wallpaper`. Add `--with-lock` to `./setup.sh --install` to install
its PAM profiles alongside the normal Harmony files. Run it as your desktop
user; it uses sudo only if a locker PAM profile is missing. It does not change
idle or key bindings. Review [lock setup and owner validation](docs/LOCK.md)
before launching it.

The resident panel provides native OSD feedback. Use Harmony's native compositor
events or OSD IPC for keybindings; no compatibility wrapper or SwayOSD server is
included. See [integration notes](docs/INTEGRATIONS.md) for Voxtype configuration;
installing its theme alone does not change Voxtype.

## Installed layout

```text
~/.local/share/harmony/          QML, artwork, notices
~/.local/lib/harmony/            Python, shell, and supporting helpers
~/.local/bin/                   Launcher and desktop action wrappers
~/.config/harmony/              User settings and opt-in markers
~/.local/state/harmony/          Persistent state
~/.config/systemd/user/          Inactive service definitions
~/.config/hypr/harmony.lua       Hyprland integration
~/.config/voxtype/osd/harmony/   Voxtype OSD theme
```

Quickshell supports this explicit `--path` deployment. Conventional dotfile
shells often use `~/.config/quickshell/<name>` (Caelestia and Quickshell-era
Noctalia); packaged shells may use `/etc/xdg/quickshell/<name>`, while current
DMS embeds its shell in a wrapper binary. Harmony retains its existing split
between runtime, helpers, settings, and state instead of moving user data into
the source tree. [References](docs/INTEGRATIONS.md#installation-precedents).

## Development and release status

Source checkouts include fake-backed greeter and
[locker](docs/LOCK.md#preview-without-locking) previews for owner-run
checks. See `docs/LOGIN.md` in the source tree for the greeter preview. Neither
preview is installed or authenticates.

The experimental `greeter.qml` integration installs separately with
`./setup.sh --system-login --install --configure-greetd`, which requests sudo.
`./setup.sh -h` shows both installer modes. See `docs/LOGIN.md` in the source tree.
It uses the distribution's `/usr/bin/quickshell` and is not activated by setup.
Unpatched Quickshell 0.3.2 can mishandle delayed greetd cancellation replies,
breaking retries or account switching. The [upstream fix](https://github.com/quickshell-mirror/quickshell/commit/5c4f4c71484f84e12d45c3c988db3c80d3029670)
does not require any Harmony changes once it ships in the distribution package.

`make check` checks Python, shell, QML, and Lua syntax without starting the shell.
`make package` archives the committed source at `HEAD` under `dist/`. It does
not publish it. Unpack it and run the same `setup.sh` to install elsewhere.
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

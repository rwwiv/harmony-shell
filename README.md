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

Setup installs files only. It does not fetch packages, use sudo, enable/start
services, reload the compositor, or replace your main Hyprland/Voxtype config.
Existing settings are retained and overwritten runtime files are backed up.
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

The integration binds **Super+K** to the native keyboard shortcut reference,
replacing any earlier binding for that chord. It reads Hyprland's current
described bindings, groups them into balanced columns, and keeps section headers
visible while scrolling. Type to filter; press Esc, click outside, or press
Super+K again to close. Rows are reference text, never commands to execute.
`harmony-menu keybinds` is the equivalent IPC toggle. Walker and Elephant are
not used or installed; the old main/toggle/hardware/share menus are retired.
The footer explains the Hyper and Meh modifier aliases; expanded names still
work in the filter.

After reviewing the installed files, start the panel yourself:

```sh
systemctl --user daemon-reload
systemctl --user enable --now harmony-panel.service
```

Choose only one notification server and one Polkit agent. The standalone
notification service is opt-in through `~/.config/harmony/notification-service`;
without it the panel retains its legacy notification backend. Do not start
Harmony alongside another notification server. Polkit activation is separate,
because registering an agent can present pending authentication requests.
See the [Polkit guide](harmony-polkit/README.md) before switching agents.

An opt-in native session locker shares the greeter presentation and reads
`~/.config/wallpaper`. The session menu and launcher use `harmony-lock`; installation
does not change idle or key bindings. Review [lock setup and owner validation](docs/LOCK.md)
before launching it; PAM installation is a separate, explicit system change.

The resident panel provides native OSD feedback. Use Harmony's native compositor
events or OSD IPC for keybindings; no compatibility wrapper or SwayOSD server is
included. See [integration notes](docs/INTEGRATIONS.md) for Voxtype configuration;
installing its theme alone does not change Voxtype.

## Installed layout

```text
~/.local/share/harmony/          QML, artwork, fonts, notices
~/.local/lib/harmony/            Python, shell, and supporting helpers
~/.local/bin/                   Launcher and desktop action wrappers
~/.config/harmony/              User settings and opt-in markers
~/.local/state/harmony/          Persistent state and install backups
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

Source checkouts include `greeter-preview.qml`, a windowed, fake-backed greeter
preview and component gallery at native logical scale. See [the greeter design
guide](docs/GREETER_UI_DESIGN.md). The session locker has a separate fake-backed
`lock-preview.qml`; see
[the lock preview instructions](docs/LOCK.md#preview-and-native-entrypoints).
These previews are source-only and do not authenticate or change session state.

The experimental `greeter.qml` integration and `deploy/stage_login.py` build a
separate, inactive system-login payload. See `docs/LOGIN.md` in a source checkout.
It requires Quickshell with the greetd fix below and is not activated by setup.

**Quickshell greetd requirement:** upstream `0.3.2` mishandles delayed replies to
cancelled authentication attempts, which can break retries and account switching.
The greeter requires upstream fix
[`5c4f4c7`](https://github.com/quickshell-mirror/quickshell/commit/5c4f4c71484f84e12d45c3c988db3c80d3029670),
either in a release or backported onto `v0.3.2`. Do not substitute unpatched
`0.3.2` based on its version number alone. Rebuild Quickshell when Qt changes;
Quickshell uses private Qt APIs. This requirement is specific to real greetd
authentication, not the dummy previews.

For local greetd testing, keep the patched runtime separate at
`/opt/quickshell-greetd/bin/quickshell`; do not overwrite `/usr/bin/quickshell` or
change the desktop's `PATH`. Harmony's greetd example explicitly selects that
private runtime. See [the side-by-side build notes](docs/LOGIN.md#side-by-side-quickshell).

`make check` checks Python, shell, and QML syntax without starting the shell.
`make package` builds a local self-contained preview archive under `dist/`;
it does not publish it. Unpack it and run its `setup.sh` to install elsewhere.
The old automated test suite has been removed; its rewrite is deferred. Static
checks and isolated installation do not verify rendering, authentication,
networking, capture, or hardware. Live behavior still requires owner checks.

The release source includes the current live panel, launcher component snapshot,
Polkit agent, keybind reference, screenshot entrypoint, helpers, Hyprland integration, and Voxtype
theme. Personal settings, accounts, tunnel definitions, caches, logs, and
screenshots are not release inputs. The historical `migration/` tooling is not
an incremental installer.

Harmony's original code is [MIT-licensed](LICENSE). Bundled third-party code,
fonts, outlines, and data retain their own licenses; see [NOTICE](NOTICE) and the
[release checks](docs/RELEASING.md). Nothing here has been published as a release.

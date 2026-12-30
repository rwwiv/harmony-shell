# Local development on Linux

Use the home install when developing on a Linux system that doesn't use the
Arch package. It requires a compatible Wayland session, Quickshell 0.3.2,
systemd user services, and `/usr/bin/python3` with PyGObject and Pillow. Put Quickshell
on both the session's and user manager's `PATH`. Hyprland's tools are only
needed for its optional integration.
Install any feature dependencies you need separately; see
[dependencies](DEPENDENCIES.md).

The install builds the launcher, theme and wallpaper helpers with a C++17
compiler, `make`, `pkg-config`, Qt 6 Core and Gui, and TinySPARQL headers.
For a source checkout, `make launcher-command launcher-media theme-helper
wallpaper-cache` builds them under `build/`.

The calculator accepts only the shipped offline Numbat profile. Keep
`dmenu/calculator/numbat/config.toml` byte-for-byte in sync with the profile
in `native/launcher-command.cpp`, including whitespace.

From the source checkout, as your desktop user:

```sh
python3 -B deploy/dev_setup.py --check
python3 -B deploy/dev_setup.py --dry-run
python3 -B deploy/dev_setup.py --install
```

This copies the checkout's runtime to `~/.local/share/harmony` and
`~/.local/lib/harmony`, commands to `~/.local/bin`, and units to
`~/.config/systemd/user`. Use the default XDG paths. It creates a starter
settings file only if you don't already have one. It keeps user state and
unlisted files; rerun it to refresh the runtime after editing, but it doesn't
prune removed files.

There is no dependency installation, sudo, service activation, PAM change,
SDDM theme install, or fingerprint worker build. The lock UI can be developed
with the [source preview](LOCK.md#preview-without-locking) without touching
the host's PAM policy. The home install refuses to shadow an existing system
Harmony install. The Hyprland Lua module and Voxtype theme are copied under
`~/.local/share/harmony/integrations/` for you to review and configure
[separately](INTEGRATIONS.md).

`make wallpaper-noise` regenerates the bundled noise atlas with Pillow.
Normal builds use the committed atlas.

To run the home install, put `~/.local/bin` on your session's `PATH`. With the
graphical environment available to the user manager, run:

```sh
systemctl --user daemon-reload
systemctl --user start harmony-shell.service
```

Don't run a second notification server or Polkit agent in the same session.
The Polkit unit is separate. Unlike Arch packages, the developer install
keeps QML hot reload enabled, except in the locker. Stop the shell before
copying an update if you want to avoid Quickshell reloading a partially
updated tree; start it again after the copy finishes.

For an isolated staging check, use an empty directory outside your active
home layout. This skips the host dependency checks and the guard against
shadowing a system install. It does not activate anything:

```sh
stage_home=$(mktemp -d)
python3 -B deploy/dev_setup.py --install --destdir "$stage_home"
```

## Screenshot readiness

On a running panel, `harmony-ipc panel screenshot status` should report
`"backend": "shared"`, `listenerReady` and `workerReady` both true, and
an empty `error`. For the source-only preview, see “Screenshot backend”
in the checkout's `harmony-panel/README.md`.

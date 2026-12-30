# Dependencies

`PKGBUILD` declares the core Arch dependencies and optional feature packages.
The package names below are Arch names, not a claim of support for every
distribution.

## Shell and installation

- Quickshell 0.3.2, including its Hyprland, Wayland, PipeWire, MPRIS, tray,
  notifications, Bluetooth, Networking, and Polkit modules. Qt Quick Controls, Layouts,
  Effects, Shapes, and QtQml modules must be available to its Qt installation.
- A Wayland compositor with layer shell for desktop surfaces. Screenshots
  need screencopy, the locker needs `ext-session-lock-v1`, and idle handling
  also needs idle notifications. The Quickshell Hyprland module is imported
  even in fallback mode; it doesn't require the Hyprland executable.
- Python 3.11+, Bash, coreutils, findutils, systemd, a session D-Bus, GLib/GIO,
  iproute2, libnotify, and the freedesktop XDG utilities.
- `setpriv` (`util-linux`) preserves the notification resident's
  no-new-privileges restriction under the shell coordinator.
- `gdbus` (GLib) reads and watches the desktop portal's optional
  `org.freedesktop.appearance` `reduced-motion` preference. Without portal
  support, `HARMONY_REDUCED_MOTION=1` selects reduced motion.
- PyGObject (`python-gobject`) for resident D-Bus helpers. A native Qt
  helper handles launcher icon resolution, live icon refresh, and clipboard
  image thumbnails.
- Pillow (`python-pillow`) for the resident screenshot service.
- PipeWire and WirePlumber (`pipewire`, `wireplumber`, `pipewire-pulse` for
  `pactl`), plus `brightnessctl` for backlights/keyboard LEDs where supported.
  External monitor brightness uses `ddcutil-client` (`ddcutil-service`)
  and requires a unique match for the compositor's display serial.
- NetworkManager (`networkmanager`, including `nmcli`) and BlueZ
  (`bluez`, `bluez-utils`). Harmony Wi-Fi requires NetworkManager to manage the
  adapter.

Install `qt6-declarative` and `lua` for the development syntax checker's Qt 6
`qmlformat` and `luac`. When Qt 5 is also installed, `/usr/bin/qmlformat` may be
the wrong version; `make check` prefers the Qt 6 tool. Set `QMLFORMAT` explicitly
when your distro installs it elsewhere.
Use the distro's Python: the helper scripts rely on distro-provided GI typelibs,
not a pip-only virtual environment.

## Fonts

Harmony does not bundle fonts. Install `JetBrainsMono Nerd Font` for the panel
and shared controls' icon glyphs and as the default monospace family.
General text uses the Qt system font by default. Set `appearance.fontFamily`
and `appearance.monospaceFontFamily` to override both across the session.
Qt substitutes a local font if a family is missing.

## Feature dependencies

- **Hyprland integration:** Hyprland with Lua configuration and event APIs.
  The live baseline is 0.57.2. The Lua outside-press integration uses geometry
  available since 0.56.2. Legacy `hyprland.conf` syntax isn't interchangeable
  with Lua.
- **Keyboard shortcut names:** `xkbcli` (`libxkbcommon` on Arch) and
  `xkeyboard-config` resolve physical keycodes using the main keyboard's reported
  rules, model, layouts, variants, options, and active group. Missing tools,
  custom keymap files, or unsupported symbols retain `code:<n>` labels instead
  of hiding shortcuts. No Python, Walker, or Elephant is needed for the sheet.
- **Application launching:** `systemd-cat`, `gtk-launch` (`gtk3`), `gio`
  (`glib2`), `xdg-terminal-exec`, and your terminal. The launcher uses
  `uwsm-app` in detected UWSM sessions and a systemd scope otherwise.
- **Screenshots:** `wl-copy` (`wl-clipboard`) and `notify-send`
  (`libnotify`). Satty 0.23.1 or later provides optional annotation. The generic
  Capture strip and its OCR/recording pipeline are not included.
- **Recording indicator:** procps (`pgrep` and `pkill`) observes an external
  recorder and sends an explicit current-user SIGINT stop request. Harmony
  does not launch an encoder or require a recording backend.
- **Media controls:** a player exposing MPRIS to Quickshell. EasyEffects
  presets require `easyeffects`.
- **Power and lock:** `power-profiles-daemon` and UPower for native power profiles.
  Power-profile OSD feedback uses `python-gobject` with the Gio and GLib 2.0
  typelibs. The optional ThinkPad Mode-key fast path also needs `acpi_listen`
  and an accessible `acpid` socket.
  The [locker setup](LOCK.md) covers the bundled `harmony-lock` launcher and its
  PAM profiles. The package does not enroll fingerprints or configure your
  idle/session manager, suspend, or Polkit policies.
- **Dictation:** Voxtype with its Quickshell custom-QML OSD host. The theme
  consumes `daemonState` and the host's audio bridge. No Harmony-patched engine
  is installed or assumed; see the theme's own README.
- **Calendar:** `python-gobject` with the Gio and GLib 2.0 typelibs, and GNOME
  Online Accounts with a Google account whose Calendar access is enabled. The
  worker reads the Google Calendar API directly. The **Open Online Accounts**
  shortcut requires `gnome-online-accounts-gtk`.
- **File search:** LocalSearch/Tracker's indexed service and its TinySPARQL
  library. The launcher loads the library only for indexed queries.
  Calculator search uses optional `numbat`.
- **Clipboard history:** `cliphist`, `wl-clipboard`, and an existing clipboard
  watcher feeding cliphist. The package does not register a watcher or capture history.
- **Weather/location:** GeoClue and its authorization agent at
  `/usr/lib/geoclue-2.0/demos/agent`; weather uses the network when requested.
- **Dynamic wallpaper accents:** `matugen` with a wallpaper set in Harmony.
  Without a Harmony wallpaper, `dynamic` uses the default accent.
- **VPN/tunnels:** The resident VPN monitor uses the Tailscale CLI. SSH
  tunnels use OpenSSH and systemd user services (systemd 254 or newer for
  progressive retry delays). No SSH hosts, keys, tunnel definitions, or VPN
  state are copied into a release.

Missing optional integrations are not installed behind your back. A successful
dependency check establishes command/module availability only, not D-Bus
permissions, running services, a configured backend, or hardware support.

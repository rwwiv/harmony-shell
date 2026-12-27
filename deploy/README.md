# Offline release installation

From a source checkout or unpacked source archive:

```sh
./setup.sh --check
./setup.sh --dry-run
./setup.sh --install
```

Python 3.11+ is required by runtime helpers using `tomllib`. `--check` reports
missing commands at the paths the runtime uses (or on `PATH` for commands
without fixed paths) and missing top-level modules in `/usr/bin/python3`.
When it finds `pacman`, it reads the local package database and cached
repository indexes to suggest install commands for missing packages. If `yay`
is available, it points to the AUR for names not in the cache without querying
the AUR. On other systems it reports missing commands and modules without
package suggestions. Manually installed commands and modules count if available.

Missing core dependencies make `--check` and live `--install` fail; missing
optional dependencies do not. Live installs check only core commands and modules,
without querying the package manager. Apart from the Python floor, these checks
do not verify versions, fonts, Qt modules, Python GI typelibs, or a working desktop.
The standard install never installs packages, uses sudo or the network, starts
or stops services, enables services, reloads systemd, or changes the main
Hyprland or Voxtype configuration.
Activation is a separate user action. Only Harmony's Hyprland Lua integration and
Voxtype OSD theme are installed, not Hyprland or Voxtype binaries.
When the panel is enabled, it starts before systemd's XDG desktop autostart
target and waits up to ten seconds for the tray watcher. Autostart still
proceeds if the watcher is unavailable.
For upgrades, stop Harmony's running services yourself first, and restart them
only after setup succeeds. Quickshell watches runtime files; per-file updates
are not an atomic switch of the entire shell and can otherwise trigger reloads
against a mixed version. Setup never stops services for you.
After updating locker files in a live Wayland session, setup calls
`harmony-lock --restart`. The locker only retires an idle resident and reloads
on the next lock. Setup doesn't take over the session or force an older resident
to exit. Dry runs and isolated installs don't contact a live locker.
Harmony Wi-Fi requires NetworkManager. Setup preserves any previously installed
`90-networkmanager.conf` drop-in; the panel no longer reads the variable it sets.

To verify an install without touching the live home or needing desktop dependencies:

```sh
./setup.sh --dry-run --destdir /path/to/isolated-home
./setup.sh --install --destdir /path/to/isolated-home
```

`--destdir` is a home-like root, not a prefix prepended to the actual home path.
It ignores host XDG overrides. Live installation supports only the default
XDG config/data/state/cache paths, `/run/user/UID` runtime path, and default Harmony resource/helper roots;
nondefault overrides are rejected rather than silently installing elsewhere.

## Installed layout

- QML, JavaScript, artwork and licenses: `~/.local/share/harmony/`.
- Selected release guides retain their source-relative layout under `~/.local/share/harmony/`.
- Python, shell and Lua helpers, plus the Numbat profile: `~/.local/lib/harmony/`.
- Wrappers: `~/.local/bin/`.
- Default settings: `~/.config/harmony/settings.jsonc`, only if neither it nor
  `settings.json` exists.
- Local editor schema for development or offline use:
  `~/.config/harmony/settings.schema.json`, refreshed on install.
- Root `systemd/` units and drop-ins: `~/.config/systemd/user/`.
- Hyprland integration: `~/.config/hypr/harmony.lua`.
- Voxtype theme: `~/.config/voxtype/osd/harmony/`.

The optional native locker includes `lock.qml`, `lock/`, its shared presentation
and power-observation dependencies, and `harmony-lock`. PAM examples go
under `~/.local/share/harmony/examples/pam/`, never into `/etc/pam.d`. Installation
does not launch a locker or replace existing lock/idle bindings. Source-only lock
previews and the system login theme are excluded. See [the lock guide](../docs/LOCK.md).

Per-user installs preserve existing Harmony settings, persistent state, and
unrelated files. They do not prune files no longer shipped. Preflight rejects
file/directory collisions, special files, and symlinks at destinations and their
ancestors. Identical files are left alone; each replacement is atomic, but the
install as a whole is not. There is no per-user backup or automatic rollback.
If installation is interrupted, rerun it. To revert shipped runtime files,
install a known-good revision; that does not remove files unique to a newer
revision. Do not edit the source or destination during an install.

## Build a source archive

`make package` archives committed source at `HEAD`. Unpack it and run `setup.sh`
as you would in a checkout. Installation does not use Git.

For a published release, set `$schema` in `config/harmony/settings.jsonc`
**before tagging the release commit** to:

```text
https://raw.githubusercontent.com/rwwiv/harmony-shell/refs/tags/RELEASE_TAG/config/harmony/settings.schema.json
```

Replace `RELEASE_TAG` with the exact tag being published. The schema and the
settings example then come from the same revision, including in source archives.
Don't point a release at `main`. Untagged development can use the relative
`./settings.schema.json` reference. Setup doesn't rewrite existing settings;
users who want to track a newer schema can update their reference themselves.

Installation selects runtime files from the checkout or unpacked archive.
Runtime roots are explicitly limited to
`components/` (including `components/auth/`), `dmenu/`, `harmony-panel/`,
`harmony-polkit/`, `lock/`, the five home QML entrypoints, `bin/`, `config/harmony/`,
root `systemd/`, and the two integration paths above. Lock wallpaper shaders ship
as baked `.qsb` assets, not `.frag` source. Preview tooling, tests, unselected
docs, hidden paths and caches are excluded; unrelated root files are not scanned.
Superseded `harmony-panel/{systemd,hyprland}/` templates are ignored. Unknown
types inside runtime roots fail with an explicit classification error.
Root license/notice files and `licenses/` are included under the resource tree,
alongside bundled asset licenses. The Voxtype theme includes its `voxtype-osd.toml`.
The documentation allowlist includes the root README, this deployment guide,
dependency, integration, action-helper and lock guides, and activation guides
for notifications, Polkit and Voxtype. Design and development notes stay in
source. Existing license and notice files are preserved.

Component-directory aliases are materialized from their source-tree targets.
Escaping or cyclic source symlinks fail. Installed files are regular files,
not symlinks.

## Optional locker PAM profiles

`./setup.sh --install --with-lock` builds the locker fingerprint worker and adds
the two locker PAM profiles. The build uses the system C compiler and PAM and
libsystemd development headers, without sudo. Later plain installs rebuild the
worker if present. Setup invokes sudo only to add a missing profile or migrate
the exact previous Harmony password profile. It does not inspect the host login
stack. Matching profiles are left alone and custom profiles are refused.
`--dry-run --with-lock` lists changes without writing or invoking
sudo. An isolated `--destdir` receives the home files and a simulated `etc/pam.d/`
under the same root, without sudo.

PAM changes are journaled separately under
`/var/lib/harmony/lock-pam-backups/`. This mode never configures the display manager, key
bindings, or hypridle. See [lock setup](../docs/LOCK.md) before first use.

## Optional SDDM theme

`setup.sh --system-login --install` stages the Qt 6 theme under
`/usr/share/sddm/themes/harmony/`, without selecting it or changing PAM,
compositor configuration, or services. Its `--destdir` is a system root, not
a home-like directory.

Live installs and restores request sudo; checks, dry runs, and isolated installs
do not. `--restore BACKUP` accepts SDDM theme journals directly under
`/var/lib/harmony/login-backups/`. Use the installer that created older
non-theme journals to restore them.

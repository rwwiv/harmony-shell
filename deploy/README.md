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
- Default settings, only when absent: `~/.config/harmony/`.
- Root `systemd/` units and drop-ins: `~/.config/systemd/user/`.
- Hyprland integration: `~/.config/hypr/harmony.lua`.
- Voxtype theme: `~/.config/voxtype/osd/harmony/`.

The optional native locker includes `lock.qml`, `lock/`, its shared presentation
and power-observation dependencies, and `harmony-lock`. PAM examples go
under `~/.local/share/harmony/examples/pam/`, never into `/etc/pam.d`. Installation
does not launch a locker or replace existing lock/idle bindings. Source-only lock
previews and greetd authentication are excluded. See [the lock guide](../docs/LOCK.md).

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
the exact previous Harmony password profile on the stock Arch login stack.
Matching profiles are left alone and custom profiles are refused.
`--dry-run --with-lock` lists changes without writing or invoking
sudo. An isolated `--destdir` receives the home files and a simulated `etc/pam.d/`
under the same root, without sudo.

PAM changes are journaled separately under
`/var/lib/harmony/lock-pam-backups/`. This mode never configures greetd, key
bindings, or hypridle. See [lock setup](../docs/LOCK.md) before first use.

## Optional system-login files

`setup.sh --system-login` selects the separate system-root installer documented
in `docs/LOGIN.md`. Its `--destdir` is a system root, not a home-like directory.
Live installs and restores request sudo when run as a regular user. Checks,
dry runs, and isolated installs never request sudo.

The mode defaults to `/usr/bin/quickshell`, does not replace it or change desktop
PATH, and uses root-owned backups under `/var/lib/harmony/login-backups/`.
It never installs dependencies or activates services. Only `--configure-greetd`
writes greetd's configuration, with backups; display-manager selection remains a
separate owner action. Existing login JSON and greeter Sway settings are defaults
only and remain untouched on upgrades.

`--compositor-scaling` / `--content-scaling` explicitly migrate the scaling owner
in login JSON while deploying the matching runtime. Both original JSON and
changed runtime files share the guarded backup/restore journal. Legacy content
overrides are never silently reinterpreted as output scales. These flags are
not PAM-only operations; the normal system-login PAM policy also applies.

`--gnome-keyring` separately opts into two optional keyring hooks.
The full system-login install defaults to `--no-fingerprint`, using the system
auth include without Harmony's greetd fingerprint policy. `--password-first`
opts in to fingerprint after the first local password login per user per boot.
`--fingerprint` enables
the recognized greetd-only Arch auth profile with three
fingerprint attempts and no idle timeout; `--no-fingerprint` restores the system
auth include from that managed profile. These options have guarded backups and
refuse unsupported custom stacks. `--pam-only` applies explicit PAM options
without deploying unrelated runtime files or other configuration. No
system-login option changes SDDM, sudo, lock-screen PAM, enrollment or keyring
contents; see `docs/LOGIN.md` for policy and cancellation limitations.

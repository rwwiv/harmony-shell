# Offline release installation

From a source checkout, unpacked source archive, or staged release payload:

```sh
./setup.sh --check
./setup.sh --dry-run
./setup.sh --install
```

Python 3.11+ is required by runtime helpers using `tomllib`. `--check` reports
only missing commands and top-level Python modules from `dependencies.json`.
When it finds `pacman`, it reads the local package database and cached
repository indexes to suggest install commands for missing packages. If `yay`
is available, it points to the AUR for names not in the cache without querying
the AUR. On other systems it reports missing commands and modules without
package suggestions. Manually installed commands and modules count if available.

Missing core dependencies make `--check` and live `--install` fail; missing
optional dependencies do not. Live installs check only core commands and modules,
without querying the package manager. These checks do not verify dependency
versions, Qt modules, Python GI typelibs, or a working desktop.
The standard install never installs packages, uses sudo or the network, starts
or stops services, enables services, reloads systemd, or changes the main
Hyprland or Voxtype configuration.
Activation is a separate user action. Only Harmony's Hyprland Lua integration and
Voxtype OSD theme are installed, not Hyprland or Voxtype binaries.
For upgrades, stop Harmony's running services yourself first, and restart them
only after setup succeeds. Quickshell watches runtime files; per-file updates
are not an atomic switch of the entire shell and can otherwise trigger reloads
against a mixed version. Setup never stops services for you.
The shipped `90-networkmanager.conf` drop-in selects the NetworkManager backend;
review it before activating the panel on systems using another network manager.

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

- QML, JavaScript, artwork, fonts and licenses: `~/.local/share/harmony/`.
- Selected release guides retain their source-relative layout under `~/.local/share/harmony/`.
- Python, shell and Lua helpers, plus the Numbat profile: `~/.local/lib/harmony/`.
- Wrappers: `~/.local/bin/`.
- Default settings, only when absent: `~/.config/harmony/`.
- Root `systemd/` units and drop-ins: `~/.config/systemd/user/`.
- Hyprland integration: `~/.config/hypr/harmony.lua`.
- Voxtype theme: `~/.config/voxtype/osd/harmony/`.
- Installation journals/backups: `~/.local/state/harmony/install-backups/`.

The optional native locker includes `lock.qml`, `lock/`, its shared presentation
and sizing/power-observation dependencies, and `harmony-lock`. PAM examples go
under `~/.local/share/harmony/examples/pam/`, never into `/etc/pam.d`. Installation
does not launch a locker or replace existing lock/idle bindings. Source-only lock
previews and greetd authentication are excluded. See [the lock guide](../docs/LOCK.md).

Installations are additive per-file updates. They preserve existing Harmony
settings, persistent state, unrelated files, old backups and files no longer
shipped by the release. Obsolete files are not automatically pruned. Every changed
existing file is backed up, with its bytes and permission bits, before any runtime
file is replaced. Identical files are left alone. File/directory type collisions,
special files and symlinks at a destination or any ancestor are rejected during
preflight, including symlinked home/XDG directories. No existing tree is replaced.

Writes use temporary sibling files, fsync and atomic rename. The entire input and
all destination collisions are checked before writes; all backups finish before
the first runtime replacement. Newly created directory links are fsynced before
they are used for recovery. A unique persistent manifest records provenance,
paths, modes and before/after SHA-256 hashes. Catchable failures attempt guarded
rollback and retain the recovery journal. Following interruption or machine failure:

```sh
./setup.sh --restore ~/.local/state/harmony/install-backups/INSTALL-ID
# For an isolated home, also pass the same --destdir used to install.
```

Restore preflights every affected file and backup, refuses files modified since
installation, restores overwritten files, and removes newly installed files.
Directories and the backup journal remain. Inspect the manifest if recovery fails;
original overwritten files live under `INSTALL-ID/files/` with home-relative paths.
Restoring files does not restart anything. Use an exclusively owned source/payload
and destination, with no concurrent installer or file edits. This is not a
hostile-filesystem sandbox; SIGKILL cannot trigger automatic recovery.

## Build a payload

```sh
python3 -B deploy/stage.py --source /path/to/harmony-shell --output /path/to/new-payload
/path/to/new-payload/setup.sh --dry-run --destdir /path/to/isolated-home
```

Output must be new or empty, outside the source, with an existing parent and no
symlink ancestors. A payload includes its own `setup.sh`, Python installer and
dependency catalogue; it can be archived and unpacked anywhere. Alternatively,
use `./setup.sh --payload /path/to/payload --install`. Payload installation verifies
all listed file hashes/modes and rejects unlisted files.
Installation, activation, dependency and recovery guides are available without
the original checkout under `share/harmony/README.md` and
`share/harmony/deploy/README.md`. The selected documentation retains its
source-relative layout and is installed under `~/.local/share/harmony/`.

Staging reads current filesystem bytes, including untracked runtime files. Git is
not required; revision and dirty status are optional best-effort provenance, not
a claim the bytes match HEAD. Runtime roots are explicitly limited to
`components/` (including `components/auth/`), `dmenu/`, `harmony-panel/`,
`harmony-polkit/`, `lock/`, the five home QML entrypoints, `bin/`, `config/harmony/`,
root `systemd/`, and the two integration paths above. Lock wallpaper shaders ship
as baked `.qsb` assets, not `.frag` source. Preview tooling, tests, unselected
docs, hidden paths and caches are excluded; unrelated root files and migration
scripts are not scanned. Superseded
`harmony-panel/{systemd,hyprland}/` templates are ignored. Unknown types inside
runtime roots fail with an explicit classification error.
Root license/notice files and `licenses/` are included under the resource tree,
alongside bundled asset licenses. The Voxtype theme includes its `voxtype-osd.toml`.
The explicit documentation allowlist includes root `README.md`,
`docs/{DEPENDENCIES,INTEGRATIONS,RELEASING,ACTION_HELPERS}.md`, this deployment
guide, scoped component READMEs, and the Voxtype theme README. No root license
is selected or generated by staging; existing license/notice sources are preserved.

Component-directory aliases are materialized from their source-tree targets.
Auth components and shared artwork ship only at their canonical paths. Escaping
or cyclic symlinks fail. Output is regular files, preserving exact bytes
and ordinary mode bits, never deployment symlinks. Partial staging output is
cleaned on catchable failures; a caller-provided empty output root is retained.
Do not modify source files while staging or installing.

## Optional locker PAM profiles

`./setup.sh --install --with-lock` adds the two locker PAM profiles to the
standard install. It invokes sudo only if one of the profiles is missing.
Matching profiles are left alone and differing profiles are refused,
not replaced. `--dry-run --with-lock` lists changes without writing or invoking
sudo. An isolated `--destdir` receives the home files and a simulated `etc/pam.d/`
under the same root, without sudo.

User-file recovery uses the standard `--restore` command. PAM additions are
journaled separately under `/var/lib/harmony/lock-pam-backups/` and are not
removed by a home restore. This mode never configures greetd, key bindings, or
hypridle. See [lock setup](../docs/LOCK.md) before first use.

## Optional system-login files

In a full source checkout/archive, `setup.sh --system-login` selects the separate
system-root installer documented in `docs/LOGIN.md`. It is not part of a home-only
payload. Its `--destdir` is a system root, not a home-like directory. Existing home
installation commands and backups are unchanged.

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

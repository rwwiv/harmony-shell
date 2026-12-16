# Historical Harmony layout migration

These tools supported the one-time move from the old Quickshell checkout layout.
They are retained as a historical reference and to roll back that migration
using an existing migration backup.

For current installs, upgrades, and release recovery, use `setup.sh` as
documented in the [release installation guide](../deploy/README.md). The legacy
migration loader's allowlist does not include current release documentation or
installer metadata, so it cannot install current release payloads.

## Roll back the historical migration

As the owning user, stop `harmony-panel.service` and
`harmony-notifications.service`, close the migrated launcher if running, and
quiesce callers and settings writers before restoring files. Run from the source
checkout without `sudo`. Substitute the existing migration backup directory
containing `journal.json` if it differs from the example:

```sh
python3 -B migration/install.py rollback --home "$HOME" --backup "$HOME/.local/state/harmony-migration-20261102"
```

Keep the backup private and persistent. The journal records input artifact
locations for overlap checks; rollback does not require the original payload
or preparation directories to remain. It preserves intervening file changes
and reports conflicts. Resolve conflicts before restarting the restored
services.

If the primary checkout was relocated during cutover, restore it to its old
location (`~/.config/quickshell`, which must be absent before the move) and run
`git worktree repair` there before starting the old units. Reload the user
systemd configuration, start the restored services as appropriate, reload
Hyprland, and check `hyprctl configerrors`. The rollback tool only restores
files; it does not move the checkout, control processes, or reload anything.

## Historical preparation contract

`prepare.py` wrote private staging without modifying live files. Its output had
to be a new path outside the input home with an existing parent and no symlink
components. The migration tools use conventional
`~/.config`, `~/.local/share`, `~/.local/lib`, and `~/.local/state` locations;
`XDG_CONFIG_HOME`, `XDG_DATA_HOME`, `XDG_STATE_HOME`, and `XDG_CACHE_HOME` must be
unset/empty or equal those conventional paths (`~/.cache` for cache). All
commands reject mismatches, rather than silently migrating the wrong home.
`XDG_RUNTIME_DIR` is not copied or relocated by these tools.

`home/` mirrors only the staged destination files. `manifest.json` records
SHA-256 and permission modes of every inspected original, including existing
destination settings and explicit `null` entries for missing optional files.
It also records staged hashes/modes. The installer rechecks all entries
(including absence and refusal of symlinks) before replacing anything. These
hashes are preflight inputs, not authorization to install. Settings contents
are never printed, parsed, or included in the manifest. The staged settings are
still private user data: do not publish the output or add it to git.

All nine external integrations are required: `harmony-menu`, `harmony-launcher`,
`harmony-swayosd-client`, `theme-set`, `qs-dmenu`, the two user units,
Hyprland `bindings.lua`, and Voxtype's separate `HarmonyOsd.qml`.
Known references are rewritten:
QML/IPC paths go to `~/.local/share/harmony`, Python/shell/Lua helper paths to
`~/.local/lib/harmony` retaining `harmony-panel` and `dmenu`. The launcher keeps
`Launcher.qml` in `share/harmony/dmenu` and executes `launcher_entry.py` from
`lib/harmony/dmenu`. `qs-dmenu` imports Python from `lib/harmony/dmenu`, not
the QML share directory. Names such as `harmony-panel.service` are not renamed.
Unrelated bytes, line endings, and file modes are preserved.

Only `settings.json`, `native-osd`, and `notification-service` migrate from
`~/.config/harmony-panel` to staged `~/.config/harmony`. Only `capture.ini`
migrates from `~/.local/state/harmony-panel` to staged `~/.local/state/harmony`.
Backups, arbitrary files, and transient runtime data are not copied. Existing
different destination contents fail preparation before output creation;
identical contents preserve the existing destination mode. Symlink files and
ancestors are refused rather than followed. No originals are removed. I/O
failure while writing may leave incomplete staging, which must not be installed.

## Historical installer and rollback contract

The legacy installer performs these checks before writing files or backups:

1. Require manifest `version == 1` and the expected absolute `home`. Restrict
   relative paths to the integration/config/state allowlist above; reject
   absolute paths, `..`, links, and non-regular files. Do not trust manifest
   paths as arbitrary install targets.
2. Check every `originals` entry against the live home: `null` means absent,
   otherwise both SHA-256 and permission mode must match. Open without
   following symlinks, including ancestors. This detects both source changes
   and destination collisions since preparation.
3. Check every `staged` entry under `OUTPUT/home` against its hash/mode. Require
   every destination to have an `originals` entry. Require the migration
   source/destination pairs to match the allowlist; no wildcard discovery/copy.
4. Require both `~/.local/share/harmony` and `~/.local/lib/harmony` absent,
   even if an existing directory is empty. Validate the deployment manifest's
   entire file inventory, hashes, modes, required runtime entrypoints, and
   destination suffix allowlist. Reject unlisted files/directories and links.
   `bin`, `config/harmony`, and `state/harmony` may only be empty placeholders.
   Validate `templates/systemd` entries but do not install them: the prepared
   actual user units preserve local customizations.

After preflight, `BACKUP/journal.json` records each destination's `before`
hash/mode (`null` means absent), installed `after` hash/mode, runtime root
ownership, each file's pending/writing/installed phase, created directory
device/inode identities, and installation status. `BACKUP/files/`
contains existing destination bytes with private mode 0600; original modes
remain in the journal. Atomic per-file replacement restores intended file
modes. Originals in legacy config/state are never deleted.

On a write failure, the installer attempts guarded rollback automatically and
retains all journal/backups. Explicit rollback first validates every required
backup. It restores/removes only files matching the installed hash **and mode**;
already restored files are skipped. Changed or symlinked files are preserved,
and pending files that installation never attempted are not claimed as owned.
Other owned files are rolled back, and the command reports failure with
`rollback_incomplete` status. Review conflicts manually; retrying is safe after
they are resolved. Created directories are removed only with `rmdir`, never a
recursive delete, and only when their recorded device/inode identity matches.
New runtime-generated files are kept, with their containing
directories, even after successful rollback. Such leftover roots intentionally
prevent another initial migration until the owner reviews them.

The manifests/journal are not signed and are not locks: artifacts must remain private,
and the owner must quiesce concurrent settings writers for final preflight and
installation. Hash checks alone cannot prevent a writer racing installation.
Per-file replacement is not an atomic multi-file/session cutover; services and
callers must be coordinated separately. An identical-byte/mode intervening
rewrite is indistinguishable from an owned file. Power loss/SIGKILL may leave
partial installation, a temporary `.harmony-migrate-*` file, or an unjournaled
newly created empty directory; inspect
the retained journal and use explicit rollback. This is not a transactional
filesystem or a crash-recovery service. Ownership covers file bytes/modes, not
ACLs, xattrs, timestamps, hardlink topology, or directory permissions. The
required-entrypoint check and manifest inventory are not a dependency-closure
proof or a signed bill of materials: a consistently omitted non-entrypoint
dependency requires source/runtime testing to detect. Do not substitute wildcard
copies for the installer or restore backups over intervening changes.
If backup creation fails, the journal remains `backing_up`; no live replacements
have started, and rollback refuses that incomplete backup. Keep it for inspection.

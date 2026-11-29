# Offline preparation and owner-run file migration

`prepare.py` writes only private staging. `install.py` installs or rolls back
files only when explicitly run by the owner. Neither tool moves the repository,
invokes runtime helpers, controls processes, or reloads/restarts anything.

Run preparation and read-only preflight from the source checkout. Payload and
prepared paths must be new, disjoint, outside the input home, with existing
unlinked parents. The backup must also be new and disjoint from those artifacts,
but may live inside the home in a safe persistent directory. It must not overlap
any managed runtime/config/state directory or an integration source directory,
including ancestors and descendants. No symlink components are permitted.
Use different names rather than overwriting previous runs.
Run as the owning user, not with `sudo`.

```sh
python3 -B deploy/stage.py --source "$PWD" --output /tmp/opencode/harmony-payload
python3 -B migration/prepare.py --home "$HOME" --output /tmp/opencode/harmony-prepared
mkdir -p -m 700 "$HOME/.local/state/harmony-migration"
python3 -B migration/install.py preflight --home "$HOME" --payload /tmp/opencode/harmony-payload --prepared /tmp/opencode/harmony-prepared --backup "$HOME/.local/state/harmony-migration/initial"
```

There is no automated suite; its rewrite is deferred. Follow the static checks
and isolated installation guidance in the [root README](../README.md). These
scripts document the one-time layout migration, not routine release upgrades.

Staging uses tracked source files, not arbitrary untracked additions. Ensure
the intended runtime additions are tracked before staging. It does not copy
`out.txt`. Preflight does not create the rollback directory or change live files.

Only after the separate owner-coordinated stop/quiescence procedure, install:

```sh
python3 -B migration/install.py install --home "$HOME" --payload /tmp/opencode/harmony-payload --prepared /tmp/opencode/harmony-prepared --backup "$HOME/.local/state/harmony-migration/initial"
```

Installation repeats the complete preflight, then saves rollback copies before
any live replacement. This command does not stop or start anything. The owner
must coordinate service and caller cutover separately. For rollback, first
perform the separately coordinated quiescence procedure, then run:

```sh
python3 -B migration/install.py rollback --home "$HOME" --backup "$HOME/.local/state/harmony-migration/initial"
```

Keep the rollback directory private and durable until cutover is verified. The
example stores it under `~/.local/state/harmony-migration`, separate from both
legacy and migrated state. Do not store the only rollback copy in disposable
`/tmp/opencode`. The journal records input artifact locations for overlap checks;
rollback does not require those temporary payload/prepared directories to remain.
The owner-created parent above is not managed or removed by rollback.

The preparation output must not exist, must be outside the input home, and must have an
existing parent with no symlink components. The input uses conventional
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

## Installation and rollback contract

The installer completes these checks before any write (including backups):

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
have started, and rollback refuses that incomplete backup. Keep it for inspection
and use a new backup path on a fresh attempt.

## Owner cutover, not performed here

- Coordinate the installed QML and helper deployment with all callers: menu,
  launcher, `qs-dmenu`, OSD compatibility client, theme notification marker, user units,
  Hyprland dictation/outside-press bindings, and Voxtype's separate settings
  reader. Preparing a subset does not produce an activatable migration.
- Recheck the manifest immediately before installation. Back up live integration
  files and settings with their modes. Resolve divergent settings explicitly;
  do not overwrite either version. Review any custom XDG locations and callers
  not covered by this allowlist.
- Move the primary source checkout from `~/.config/quickshell` to
  `~/Developer/personal/harmony` as a separately coordinated owner operation.
  Inventory linked worktrees and their git metadata first. Preserve the
  untracked `out.txt` and all other uncommitted/untracked work; use git worktree
  repair for the moved main checkout and linked worktrees, then verify their
  status and gitdir links. Do not delete the old checkout as a substitute for
  moving/repairing it. No move or repair command is run by this tool.
- Install the coordinated artifacts and migrated config/state, reload user
  systemd units, then perform the owner-approved service restart and binding
  reload. Old resident processes still own old IPC paths until restarted;
  changing callers alone can split the session. The runtime namespace becomes
  `$XDG_RUNTIME_DIR/harmony`, not a copied legacy runtime directory.
- Verify launcher, panel, notifications, dictation, OSD, theme changes, and
  capture preferences together. Keep old files/backups for a coordinated
  rollback until the new session is verified. No activation commands are
  included in the prepare tool.

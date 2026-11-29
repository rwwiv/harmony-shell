# Harmony layout cutover

The migration is prepared, not active. The installer changes files only; these
session-affecting commands are owner-run. Stop on any failure. Do not use menu,
media, dictation, launcher, capture or theme commands during the cutover. Finish
recording/dictation first and close editors that could write Harmony settings.

The payload and integration snapshots below are private local artifacts. They
must be regenerated after source or settings changes; preflight rejects changed
integration inputs. Rollback storage is persistent, not under `/tmp`.

## Prepared artifacts

From the development checkout, these commands prepare and check the files without
installing them (the output paths must not exist when preparing):

```sh
python3 -B deploy/stage.py --source "$PWD" --output /tmp/opencode/harmony-payload-20261102
python3 -B migration/prepare.py --home "$HOME" --output /tmp/opencode/harmony-integrations-20261102
python3 -B migration/install.py preflight --home "$HOME" --payload /tmp/opencode/harmony-payload-20261102 --prepared /tmp/opencode/harmony-integrations-20261102 --backup "$HOME/.local/state/harmony-migration-20261102"
```

These artifacts contain settings: do not publish them. Nothing under the existing
`~/.config/harmony` theme/branding tree is replaced except the explicitly listed
migrated settings and flags. The separate Voxtype OSD remains in its own
repository; only its settings reader changes. Legacy settings/state remain in
place for rollback. Transient DND, notification and keep-awake state is not copied
into the new runtime namespace.

## Activate

Run from `~/Developer/personal/harmony-dev/quickshell`. The old launcher was
resident when this procedure was prepared; close it before changing IPC paths.

```sh
systemctl --user stop harmony-panel.service harmony-notifications.service
quickshell kill --path "$HOME/.config/quickshell/dmenu/Launcher.qml"
python3 -B migration/install.py install --home "$HOME" --payload /tmp/opencode/harmony-payload-20261102 --prepared /tmp/opencode/harmony-integrations-20261102 --backup "$HOME/.local/state/harmony-migration-20261102"
systemctl --user daemon-reload
systemctl --user start harmony-notifications.service harmony-panel.service
hyprctl reload
hyprctl configerrors
systemctl --user status harmony-panel.service harmony-notifications.service --no-pager
```

The notification unit retains its enable-marker condition. An intentionally
disabled notification service need not become active. If the launcher is already
absent, confirm that rather than treating an unrelated kill error as harmless.
If installation fails, inspect its rollback result before restarting services;
do not proceed to the remaining activation commands blindly.

Check the desktop before relocating the source repository:

- Open and close the launcher, then exercise a `qs-dmenu` picker. Both should work
  without starting a second resident launcher.
- Open Calendar, Session and Network from their usual menu routes. Verify the
  expected popup opens and a repeated toggle closes it.
- Use volume, mute and play/pause. Media feedback must remain a filled, centered,
  icon-only mute-sized pill, with no title or track.
- Receive a test notification and toggle DND yourself. Check dictation feedback
  with a short recording you start and stop. Verify your existing theme, popup
  settings and capture preferences are preserved.

## Roll back files

Keep the old source checkout in place until the new layout passes those checks.
Stop the new services and close the new launcher, if running, before rollback:

```sh
systemctl --user stop harmony-panel.service harmony-notifications.service
quickshell kill --path "$HOME/.local/share/harmony/dmenu/Launcher.qml"
python3 -B migration/install.py rollback --home "$HOME" --backup "$HOME/.local/state/harmony-migration-20261102"
systemctl --user daemon-reload
systemctl --user start harmony-notifications.service harmony-panel.service
hyprctl reload
hyprctl configerrors
```

Rollback preserves and reports intervening file changes instead of overwriting
them. Resolve any reported conflict before restarting. Files changed by the new
shell, including settings, may therefore require deliberate reconciliation.

## Relocate source after verification

Move the primary checkout, including its Git metadata and untracked
`harmony-panel/out.txt`, rather than cloning or deleting it. The destination must
still be absent. Run while no Git operation is active in any linked worktree:

```sh
mv -T -n "$HOME/.config/quickshell" "$HOME/Developer/personal/harmony"
git -C "$HOME/Developer/personal/harmony" worktree repair
git -C "$HOME/Developer/personal/harmony" worktree list
git -C "$HOME/Developer/personal/harmony" status --short
git -C "$HOME/Developer/personal/harmony-dev/quickshell" status --short
```

Confirm the move happened: `mv -n` does not overwrite a destination that appeared
in the meantime. Existing linked task worktrees stay where they are; repair
updates their links to the moved primary checkout. No symlink replaces the old
location. Keep rollback backups until the migration is accepted. If rolling back
after this source move, move the primary checkout back to its absent old path and
run `git worktree repair` there before starting the restored old service units.

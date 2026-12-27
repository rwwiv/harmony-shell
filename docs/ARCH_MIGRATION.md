# Move from `setup.sh` to Arch packages

This is a one-time migration. `harmony-shell` replaces the user-installed
runtime and supplies the locker PAM profiles. `harmony-sddm` replaces the
login theme only. The packages do not change your settings, enable services,
or restart the desktop. You don't need to run the old installer. If you only
want the theme, skip the shell cutover.

## 1. Audit and build before moving anything

From the checkout, run `makepkg -fs` to build both archives without installing
them. Pick the archives from that build; use only the ones you want to install.
Look for hardcoded references, not just command names. This search prints
matching path fragments rather than config contents:

```bash
rg -n --only-matching --hidden \
  '\.local/(share/harmony|lib/harmony|bin/(harmony-(launcher|menu|lock)|tunnelctl))|HARMONY_(PANEL_CONFIG|SHARE_ROOT|HELPER_ROOT)' \
  ~/.config/hypr ~/.config/systemd/user ~/.config/voxtype
```

Preview the handoff using the exact archives you want to install. The script
checks their file lists against this checkout and reports existing unowned
files, even if their contents are identical. For `harmony-shell`, it also
reports the current user's home wrappers, user unit fragments and drop-ins,
and running Harmony processes it can identify from their runtime paths.
Note which units are enabled. The audit doesn't change anything in your home
or stop processes. For the default `.pkg.tar.zst` archives, use Arch's
Python 3.14 or newer.

```bash
python3 -B deploy/prepare_arch_install.py \
  ./harmony-shell-0-1-x86_64.pkg.tar.zst ./harmony-sddm-0-1-any.pkg.tar.zst
```

Typical conflicts are `/etc/pam.d/harmony-lock` and
`/etc/pam.d/harmony-lock-fingerprint` for the shell, and files under
`/usr/share/sddm/themes/harmony/` and `/usr/share/licenses/harmony-sddm/`
for the theme. Older manual installs can also leave shared assets under
`/usr/share/harmony/`. If another package owns a path, resolve that ownership
before proceeding; don't move its files aside.

## 2. Install the packages

Stay logged in and unlocked. Keep an authenticated spare VT available if
replacing the lock PAM profiles or the active SDDM theme. Build first so any
gap between moving old system files and installing the packages is short.
Do not restart SDDM for the handoff.

- If keeping the current session for the cutover, run
  `~/.local/bin/harmony-lock --restart` **while unlocked**, before moving the
  old wrapper or PAM files. Only the old wrapper targets the old resident's
  QML path. If it can't retire the resident, use a fresh login for the switch.
- Pause idle or suspend locking before moving locker PAM profiles. The script
  refuses those moves if it finds a running locker and only moves known stock
  profiles. If it reports a customized file, review
  and back it up manually before switching. See the
  [lock policy notes](LOCK.md#install-and-try-it) for custom includes.
- Rerun the preview command with `--apply` as your desktop user. It uses sudo
  only to move the reported files into a private
  `/var/lib/harmony-arch-backup.*` directory with the original paths and
  metadata. Keep the printed directory for rollback. The script stops at
  the first error; if any files were already moved, restore them before
  retrying or concluding the handoff.
- Files outside the archives, including `theme.conf.user` and SDDM's
  configuration, are untouched. An existing `Current=harmony` selection
  still points to the same theme.

Install those same archives with `sudo pacman -U`; don't use `--overwrite '*'`
or run another package operation during the handoff. The script does not
install packages or restart services. If the transaction fails, restore any
moved system files before logging out or locking. After a successful install, reconcile any reviewed
custom locker policy with the packaged profiles. Future local edits to those
profiles are tracked by pacman's backup handling; review any `.pacnew` files.

## 3. Switch the shell to the packaged runtime

Keep `~/.config/harmony`, `~/.local/state/harmony`, Hyprland and Voxtype
configuration, and external helpers such as `keylight-ctl`.

1. From the checkout, preview the wrapper cleanup, then apply it once you've
   checked the list. The script verifies that `harmony-shell` owns the
   `/usr/bin` replacements and moves the old wrappers to a private backup
   directory under `~/.local/bin`. It does not touch units or bindings.

   ```bash
   python3 -B deploy/cleanup_arch_wrappers.py
   python3 -B deploy/cleanup_arch_wrappers.py --apply
   ```

   Note the printed backup directory for rollback. If the script refuses a
   symlink or a non-regular file, review it before moving it manually.
2. Back up and move aside the old base definitions for `harmony-shell.service`
   and `harmony-polkit.service` wherever `FragmentPath` located them. Review
   `.service.d` drop-ins: keep those you want, but fix or move aside any that
   override the program or point at the old runtime. If legacy standalone
   `harmony-panel`, `harmony-launcher`, or `harmony-notifications` units are
   enabled, disable them rather than running them alongside the coordinator.
3. Run `systemctl --user daemon-reload`. Confirm `FragmentPath` now points into
   `/usr/lib/systemd/user/`. Check the enablement symlinks: an existing
   `graphical-session.target.wants/` link can still point at the moved home
   unit. For only the units that should be enabled, use
   `systemctl --user reenable UNIT` to recreate those links and check them
   with `systemctl --user is-enabled UNIT`. Don't enable a second Polkit agent.
4. Replace direct calls into the panel, wallpaper, or notifications config
   with `harmony-ipc RESIDENT TARGET FUNCTION [ARG ...]`. Replace old
   `harmony-menu` calls with their native targets, for example
   `harmony-ipc panel session toggle`. Replace `harmony-launcher` with
   `harmony-ipc panel launcher toggle`, or use `toggleMode emoji` or
   `toggleMode clipboard` for a specific mode. Remove the old launcher
   autostart entry; the shell coordinator owns startup. Bindings for dictation can use
   `harmony-ipc panel dictation start` or `stop` instead of `dictation.sh`.
   Callers that need an acknowledgment should check the `true` reply, not
   just the exit status. Retired wrappers are not in the package; leave any
   old home copies in place until you've migrated their callers.
   Remove stale Harmony root overrides from the relevant environment or
   drop-in. Run `harmony-config hyprland` to retain the launcher grab and
   screenshot selector. Leave the existing Hyprland `require("harmony")` and Voxtype
   configuration in place; the package ships integration files but doesn't
   edit that configuration.

Verify `type -a` now resolves the Harmony wrappers to `/usr/bin` and use
`pacman -Qkk` on the packages you installed to check their files. Loaded units
can still have old processes after `daemon-reload`. Use a new login for the
cutover, or restart just the user services you want to switch now. Check
login and unlock yourself with your fallback VT available.

Keep the old `~/.local/share/harmony` and `~/.local/lib/harmony` trees until
the new session, bindings, and locker work and no configuration references
them. They do not need to be removed to install the packages.

## Roll back if needed

While unlocked, pause idle locking and retire the locker with
`/usr/bin/harmony-lock --restart` before removing the packaged wrapper or PAM
profiles. Remove only the new Harmony packages you installed, then restore
the saved system files, wrappers, base units, and any edited config.
Restore the old enablement links after a user
daemon reload, then start the old shell in a new login or restart only its user
services. If `Current=harmony` is set, restore the theme before the next SDDM
login. Leave user settings and state intact.

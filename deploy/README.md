# Installation

For local development without Arch packages, see the
[developer home install](../docs/DEVELOPMENT.md).

## Arch packages

Run `makepkg -fsi` from the checkout as your desktop user. The local recipe
builds the working tree, including uncommitted changes. `-f` rebuilds even
when the previous package has the same version. To install only the shell,
build with `makepkg -fs` and pass just the `harmony-shell` archive to `pacman -U`.
Use a compatible Quickshell build; the current baseline is 0.3.2.

`harmony-shell` installs launchers in `/usr/bin`, resources in
`/usr/share/harmony`, and user units in `/usr/lib/systemd/user`. It ships the
locker’s fingerprint worker and two standalone PAM profiles. Review the
[lock guide](../docs/LOCK.md) before using them. If you need a settings file,
copy `/usr/share/harmony/examples/settings.jsonc` to `~/.config/harmony/`
only if you have neither `settings.jsonc` nor `settings.json` there already.
Keep the example's tagged `$schema` URL if it has one. When copying a local
development example with a relative reference, point `$schema` to
`file:///usr/share/harmony/examples/settings.schema.json` for editor validation.
The Hyprland and Voxtype integrations are under `/usr/share/harmony/integrations/`;
they are not copied into your config. Copy `hyprland/harmony.lua` to
`~/.config/hypr/` for the [Hyprland setup](../README.md#connect-your-desktop).
`harmony-sddm` is standalone: it needs Qt 6 SDDM, not `harmony-shell` or
Quickshell. It bundles the shared QML it uses, but does not select the theme.

If you already installed with `setup.sh`, follow the
[one-time Arch migration guide](../docs/ARCH_MIGRATION.md) to check for
file conflicts and switch your user units, wrappers, and bindings.

Installation and upgrades don't select the theme, enable services, change
bindings, or restart the session. Packaged Quickshell entrypoints disable QML
hot reload so file replacements don't trigger reloads during an upgrade.
Settings and wallpaper watchers remain active. To load updated QML, log in
again or restart the relevant user service after the transaction. Use
`harmony-lock --restart` while unlocked to refresh an idle locker.

## Verify packages without installing

Run `make check`, then build with `makepkg -f` (no `-i`). Inspect the
resulting archives or extract them into empty temporary directories. This
doesn't contact the running shell or exercise PAM, rendering, or hardware.
The tray's startup ordering and other runtime behavior still need manual checks.

## Build a source archive

`make package` archives committed source at `HEAD`. Unpack it and run `makepkg`
as you would in a checkout. The Arch recipe doesn't need Git metadata.

For a published release, set `$schema` in `config/harmony/settings.jsonc`
**before tagging the release commit** to:

```text
https://raw.githubusercontent.com/rwwiv/harmony-shell/refs/tags/RELEASE_TAG/config/harmony/settings.schema.json
```

Replace `RELEASE_TAG` with the exact tag being published. The schema and the
settings example then come from the same revision, including in source archives.
Don't point a release at `main`. Untagged development can use the relative
`./settings.schema.json` reference. The package doesn't rewrite existing settings;
users who want to track a newer schema can update their reference themselves.

Packaging selects runtime files from the checkout or unpacked archive.
Runtime roots are explicitly limited to
`components/` (including `components/auth/`), `dmenu/`, `harmony-panel/`,
`harmony-polkit/`, `lock/`, the root QML entrypoints, `bin/`, `config/harmony/`,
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

## Legacy rollback

The migration guide uses the Arch archives and the files already installed by
the old `setup.sh`; it does not run that script. Use the matching old source
revision if you need to reinstall a per-user version or restore an SDDM journal
from `/var/lib/harmony/login-backups/`. Review any old locker policy backups
under `/var/lib/harmony/lock-pam-backups/` before restoring them manually.
These are separate from the backups created by the Arch migration scripts.

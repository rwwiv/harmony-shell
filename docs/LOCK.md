# Session lock

Harmony locks your existing Wayland session. It does not log in to a new
session or unlock an encrypted disk or keyring.

## Install and try it

Install the [`harmony-shell` package](../deploy/README.md#arch-packages). It
includes the locker, fingerprint worker, and the two locker PAM profiles
under `/etc/pam.d/`. Fingerprint unlock requires `fprintd` and an enrolled
finger. If you already installed the profiles with the old installer, see
the [migration guide](ARCH_MIGRATION.md) before installing the package.

Review `integrations/pam/harmony-lock` and
`integrations/pam/harmony-lock-fingerprint` before installing. The shipped
password profile supports local Arch accounts and systemd-homed. It does not
apply login-only checks for `/etc/nologin` or `/etc/shells`, or inherit other
login rules. Empty passwords remain allowed for local accounts configured that
way; the password lock does not protect such an account from someone at the keyboard.
Accounts using other authentication backends may need a custom policy.
The package also ships inactive copies under
`/usr/share/harmony/examples/pam/`. The password stack must not claim the
fingerprint reader. The package does not change the host’s login, sudo, or
display-manager PAM policies.
The locker password profile delays each failed attempt (two seconds nominal)
instead of counting failures toward a password lockout. Existing login
lockout counters are neither used nor reset by the locker.

Each password conversation loads `/etc/pam.d/harmony-lock` through a private
PAM configuration that denies fallback. If you customize that profile, use
absolute paths for `include` and `substack` rules so they resolve outside the
locker's private configuration directory. A missing password profile cannot
unlock the session via the host's `other` policy.

Installing the package does not lock the session or change your keybindings or idle settings.
Save your work and keep an authenticated spare VT available when first testing
the real lock. Run `harmony-lock` or choose **Lock** in the Harmony panel.

## Preview without locking

For appearance testing from the source checkout:

```sh
/usr/bin/quickshell --path "$PWD/lock-preview.qml"
```

The preview is source-only and never authenticates. Use dummy text. Start the
real locker through `harmony-lock`, which supplies its initial request.

For screenshots, set `HARMONY_LOCK_PREVIEW_SCREENSHOT=1` when running the
preview. This hides the controls and banner while keeping the default
fingerprint scenario.

## Use with keybindings and hypridle

Point your lock shortcut and idle lock command at `harmony-lock`. For Hypridle,
use `harmony-lock --immediate` for `before_sleep_cmd` and keep
`inhibit_sleep = 3` so Hypridle waits for the compositor to confirm the lock.
A queued service start or successful IPC reply does not confirm that the
session is already protected.

The first request starts `harmony-lock-<Wayland socket>.service`, a transient
systemd user service independent of `harmony-shell.service`. One locker
handles all monitors in that Wayland session. The unit is created on demand
and is not enabled separately. Do not stop or restart the unit while locked.

The locker stays resident after unlock. After updating the package, run
`harmony-lock --restart` while unlocked to retire the old resident. The next
lock starts a fresh process. The command refuses
while locking or locked and cannot stop older residents that lack restart
support.

## Wallpaper and displays

With `wallpaper.session` configured, the wallpaper resident saves a normalized
JPEG at the source dimensions in
`${XDG_CACHE_HOME:-$HOME/.cache}/harmony/lock/source.jpg`. The locker reads
that cache rather than decoding the original. It crops, blurs, tints, and
dithers on each display, just as it does with older flat wallpaper settings.
The blur uses a bounded intermediate texture; the final pass runs at the
display's resolution.
A missing cache uses the dark background. Each lock keeps its own snapshot,
including for newly attached outputs; later shuffles don't change it.

On a normal lock, initial lookup, image preload and the entrance animation
share a two-second budget before the compositor is asked to lock.
`harmony-lock --immediate` skips the wait and entrance animation. If it
locks before the lookup finishes, it can still apply that first result.

The wallpaper, clock, and lock controls fade in together on a normal lock.
The fade shares the two-second wallpaper budget. The entrance draws the
password box but takes no input; the real field takes over once the compositor
confirms the lock. No desktop capture or Hyprland xray is needed.

The clock appears on every display; only one shows the password box.
Hyprland doesn't expose a primary display, so each lock starts with its
currently focused output (or the first connector by name if focus is
unavailable). The prompt then follows keyboard focus between lock surfaces.
Moving the prompt clears any unsent password.

The locker and its preview use the compositor's per-output scale without
additional DPI correction. Physical-DPI sizing is specific to the greeter.

## Unlock

Type your password or touch the reader when the fingerprint icon
appears. You can type once the compositor confirms the lock and power
monitoring allows authentication, even while password PAM is starting.
Submitting early does not queue the password. If PAM asks for anything other
than the standard masked password prompt, the early draft is cleared.

The shipped fingerprint profile allows three failed verifications without an
idle timeout. If the reader is busy, unavailable, or out of attempts, use your
password. During suspend, Harmony keeps an active scan but cannot unlock. The
same scan continues after resume if the same lock is still active. Use
**Retry password** if a password conversation fails to start or run.
If you lock again while a previous scan is releasing the reader, you can use
your password immediately. Fingerprint becomes available once cleanup finishes.

## Troubleshooting

- **Fingerprint reader busy:** Stop any separate `fprintd-verify` or enrollment
  session before testing the lock. An external scan can claim the reader but
  cannot unlock Harmony.
- **No fingerprint device after resume:** Unlock with your password. Once
  `fprintd` has exited on its own, try `fprintd-list "$USER"` for a fresh probe.
  Some readers can reappear in `lsusb` before `fprintd` can use them. Harmony never
  restarts the daemon automatically.
- **Lock never becomes ready:** Look for `operation=lock` with `result=secure`
  in the locker output. Run it from a terminal to see its output directly.
  A PID or a successful launcher exit does not confirm a lock.
- **Lock wallpaper missing after sleep:** After unlocking, run
  `journalctl --user -b -u 'harmony-lock-*.service' -o short-iso --no-pager | rg 'wallpaper|PrepareForSleep'`.
  `wallpaper-state` shows whether the lock took an image snapshot, whether the
  cache arrived after locking, and each output's readiness before sleep and
  on wake. Readiness does not prove that a frame was presented.
  These records do not include wallpaper paths.
- **Lock UI is unusable:** From your authenticated spare VT, inspect the locker
  and compositor before stopping anything. If the compositor refuses to take
  a replacement locker, ending the graphical session may be the only recovery
  and can lose unsaved work. Keep your previous locker and bindings available
  for rollback.

Quickshell 0.3.2 can release a lock if it cannot create a valid lock surface,
including during monitor hotplug. Graphics initialization failure can instead
leave the session locked without a usable prompt. Test password, fingerprint,
suspend/resume, and monitor hotplug in a disposable session before relying on
automatic locking. Static checks and isolated installs do not exercise those
paths.

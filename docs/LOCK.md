# Native session lock

Status: opt-in implementation, pending owner-run VM and hardware validation.
Harmony's Lock action dispatches `harmony-lock`. Neither installation mode
edits desktop bindings or hypridle, or launches the locker.
Never run `lock.qml` as a rendering smoke check: it acquires a
real compositor lock. Use the separate fake-backed preview below.

## Install the locker

Run from a checkout or unpacked release as your desktop user:

```sh
./setup.sh --install --with-lock
```

This adds the locker PAM profiles to the standard Harmony installation. It
uses sudo only for those profiles. Plain `--install` still installs the
locker runtime and inactive PAM examples but leaves system PAM alone.
Review the policy below before choosing `--with-lock`. Use
`./setup.sh --dry-run --with-lock` to preview it without sudo or writes.

## Boundaries

The locker runs separately from the panel, notifications and greetd. It uses
Quickshell's `WlSessionLock`/`WlSessionLockSurface` (`ext_session_lock_v1`), not an
overlay window. Authentication is disabled until the compositor reports `secure`,
an interactive output exists, and power monitoring is available without a pending
transition. A process being alive, an accepted IPC request, or `locked=true` is
not proof of protection. Look for `operation=lock,result=secure` in its output.

The shared artwork, credential editor and controls are presentation only.
Both greeter and locker instantiate `components/auth/AuthScene.qml`; the scene owns
the compact, centered secondary action directly beneath its authentication
challenge. While the reader is active, the locker shows a centered fingerprint
icon below the password field. The instruction is available on hover and to
assistive technology. The locker offers **Retry password** if needed.
The locker and greeter use the standard 16px group spacing below the mark at
baseline scale.
The secondary action sits close to the challenge, targeting an 8px baseline gap
between visible edges without overlapping the challenge and button hit target.
The first prompt appears without a slide or fade when authentication becomes
ready. Later method switches and
authentication-state changes use the shared phase translations and incoming
content fade. Layout and authentication change immediately; no credential or
outgoing content is retained for animation. Withdrawal and motion-off settle
immediately. The fake preview's **Motion** control exposes the same opt-out.
`lock/Controller.qml` uses PAM for the process's actual UID; it never connects to
greetd, selects another account, launches a session, opens a shell or invokes a
power action. The existing logind provider is used read-only for power-transition
observation. No Python starts on a button/key path. Layout selection and Caps
Lock indication are not implemented; the session's existing keymap applies.

Quickshell 0.3.2 explicitly unlocks if its surface component returns null or the
wrong root type, including on hotplug. The owner accepted this upstream dependency
behavior rather than maintaining a Harmony patch. Harmony logs a lost/refused
lock and cancels authentication; it cannot undo that upstream release. Graphics
initialization failure can instead crash the process and leave the compositor
locked. Neither behavior is presented as successful authentication.

Crashes/disconnections must not expose the desktop on a conformant compositor,
but may leave no usable unlock UI. Automatic replacement/recovery depends on
compositor policy. The investigated Hyprland setting
`misc:allow_session_lock_restore` is false; a replacement hyprlock process is not
a guaranteed recovery path. Keep a separately authenticated retained VT and save
work before pilot checks. Do not add automatic force-unlock recovery.

## Authentication

The locker starts separate password and fingerprint PAM conversations. The field
accepts input as soon as password PAM is ready; scanning doesn't interrupt typing.
The first successful conversation cancels the other before releasing the lock.
The `harmony-lock-fingerprint` PAM example uses `pam_fprintd.so max-tries=3
timeout=-1`: PAM counts failed verifications and enforces the limit without an
idle reader timeout. Scan-quality retries are not necessarily failed
verifications. Exhaustion, unavailable hardware or module failure removes the
fingerprint hint without resetting the password field, and does not retry while
the current prompt is active. After suspend, observation loss or loss of all
outputs, the locker starts fresh PAM conversations once authentication is
available again. PAM owns the scan limit for each fingerprint conversation.

Set `HARMONY_LOCK_PARALLEL_AUTH=0` in the lock process environment before starting
the resident to restore fingerprint-first behavior with **Use password**. If the
locker is already resident, replace that process while unlocked; an IPC lock
request does not change the resident's environment.

The independent 35-second deadline bounds PAM startup until its first fingerprint
message, and bounds password startup/verification. Waiting at a fingerprint or
password prompt has no idle/typing deadline. Retry remains
subject to the host PAM stack, including faillock; Harmony never resets counters.
Fatal password failures retain the lock and offer **Retry password**. Cancellation
invalidates the attempt before aborting its PAM child; stale completions cannot
unlock a replacement attempt. Authentication and drafts are withdrawn across
observed power transitions, monitor observation loss and the loss of all outputs.

The password service example mirrors the inspected hyprlock auth policy with
`auth include login`. Review the target's include chain: it must not claim the
fingerprint reader, which belongs to the separate fingerprint service.
Quickshell calls `pam_authenticate` only, not
`pam_acct_mgmt`, `pam_open_session` or password-change functions. Account-expiry
and session-management checks are not supplied by this client. Never point it at
a user-controlled PAM directory or run the locker as root.

The two profiles installed by `--with-lock` are:

- `integrations/pam/harmony-lock`
- `integrations/pam/harmony-lock-fingerprint`

The installer adds missing profiles under `/etc/pam.d/`, leaves matching files
alone, and refuses differing files so it won't overwrite local policy. It
does not edit the PAM stacks for sudo, greetd, or login. Missing password
service prevents the initial lock request; a presence check does not establish
that the stack can authenticate. Fingerprint supplies no password for
encrypted keyrings or LUKS.

## Wallpaper and outputs

Read `~/.config/wallpaper` directly as an image path, following its symlink on
each new lock. There is no awww/swww query, screenshot, wallpaper-history lookup
or dependency on a wallpaper daemon. All outputs use that image with an
aspect-preserving crop, heavy separable Gaussian blur and warm dark veil; missing/unreadable images retain
the opaque `#100e0d` canvas. The password field uses a 50% opaque fill so the
wallpaper shows through without dimming the text or focus outline.
Images load asynchronously without delaying lock
acquisition and are not watched while locked. Existing surfaces retain their
loaded image; the next lock or a newly connected output loads the current path.
Image decode resolution is bounded, independently of output geometry.

The blur uses a maximum 512-pixel working long edge, a sigma-16 kernel with
three-sigma support, and RGBA16F intermediate textures, without an initial 8-bit
mipmap chain. Darkening and static blue-noise dithering share the final shader
pass, so a later overlay does not erase the noise. Two independent noise tiles
produce zero-mean triangular noise, limited to 1.25 8-bit code values in either
direction by default. Alpha stores their thresholds to avoid color-management
remapping. The pattern stays fixed, not animated. The preview's **Dither** button
compares this finishing pass on/off without changing blur, tint or UI.
Owner preview review found this version visibly better than the earlier
ordered-dither renderer; retain the blue-noise treatment.
Shader failure logs the stage and retains the neutral
canvas without affecting the authentication scene. The textures contain only
the loaded wallpaper image, never captured desktop contents. Software rendering
does not establish shader appearance or GPU support.

Shader sources, baked `.qsb` assets and the original blue-noise atlas live under
`lock/shaders/`. From the source checkout, run `make wallpaper-shaders` after
shader edits, using Qt's `qsb` (Arch: qt6-shadertools) matched to the supported Qt
version. `make wallpaper-noise` regenerates the atlas with the standalone Python/
Pillow generator. Both steps are build-time only. The payload carries the baked
assets; no compiler, image generator or helper process runs on a button/key path.

Only one output has a credential group. `HARMONY_LOCK_OUTPUT=CONNECTOR` selects
the preferred connector at each lock; otherwise the first connected connector in
name order wins. Removing it clears drafts and selects another. Reconnecting a
preferred output does not steal the prompt. No outputs means no authentication,
not an unlock. Compositor keyboard focus is separate from QML focus; native checks
must verify initial focus and clicking the interactive output after using a
noninteractive output. Pointer movement never relocates the prompt.

Sizing reuses the greeter's physical-density calculation at 144 DPI, including
the lock window's actual DPR, with its existing conservative bounds. It does not
change desktop output modes, refresh rates or scale. Boot/greetd keep their opaque
neutral canvas and do not read this user-home wallpaper.

## Preview and native entrypoints

Owner-run, normal window, fake controller only; enter dummy text:

```sh
/usr/bin/quickshell --path "$PWD/lock-preview.qml"
```

The preview offers password with and without fingerprint, password retry, backend
failure and neutral/wallpaper specimens. Submission stays pending; no timer
pretends to authenticate. Closing it exits only the preview. This source-only
entrypoint and its `dev/preview/` implementation are excluded from release payloads.

The locker uses the same distro Quickshell as the desktop services. Use a trusted
build matched to installed Qt; if Quickshell reports a Qt version mismatch,
resolve it before enabling automatic locking. The private greetd build and
its backport are not required for session locking.
The native process also needs `busctl` and `gdbus` for read-only logind observation;
the launcher uses `flock` and `timeout`. On Arch these come from systemd, glib2,
util-linux and coreutils. Fingerprint requires fprintd and existing enrollment.

After separate PAM authorization and VM validation, the owner can invoke the
real source entrypoint:

```sh
/usr/bin/quickshell --path "$PWD/lock.qml"
```

It stays resident after authenticated unlock so Wayland can process the release.
File watching is disabled. Only a `lock lock` IPC admission method is exposed;
there is no IPC unlock. After explicit file installation, `harmony-lock` launches
the installed entrypoint or sends that bounded IPC request to its resident. Its
default runtime is `/usr/bin/quickshell`; `HARMONY_LOCK_QUICKSHELL` selects another
reviewed, Qt-matched executable. Do not interpret its return as compositor lock
acknowledgement, or use it as a synchronous suspend gate.

The panel and launcher ask Hyprland to start `harmony-lock` so their bounded
action handlers do not own the resident locker. To switch automatic paths after
testing, point the lock key, hypridle `lock_cmd`, `before_sleep_cmd` and the
idle-lock listener at `harmony-lock`. Keep `inhibit_sleep = 3` for hypridle's
compositor-acknowledged sleep handling. A logind delay inhibitor can expire;
process names, fixed sleeps and IPC admission cannot replace secure acknowledgement.

## Owner verification and recovery

Static `make check`, lint and isolated `setup.sh --install --destdir` establish
syntax/packaging only. No automated check may lock a desktop, authenticate,
capture the screen, change power state or switch VTs. Use a disposable VM first,
then a saved-work hardware pilot, with an independently authenticated retained VT.

Verify first focus on each preferred connector, mixed-scale sizing, wallpaper
fallback, Ctrl+A replacement, reveal/conceal, protected copy/cut/primary export,
wrong-password retry and host lockout policy. Verify password entry while the
reader is active, three failed fingerprint verifications without losing a
password draft, and missing/busy reader or module failure. Verify either method
can succeed while the other is waiting and simultaneous completions unlock only
once. Check **Use password** separately with parallel authentication disabled.
An abandoned attempt must not unlock a later lock or post-resume attempt.

While locked, remove/reconnect active/passive/all outputs and suspend/resume.
Verify that fingerprint scanning is offered again once authentication resumes.
Exhaust graphics resources only in the VM, and deliberately terminate/disconnect
the locker. Check that normal desktop content/input never becomes available after
process failure; separately document the accepted upstream surface-creation
release behavior. Check logind monitoring loss and failed acquisition. Do not
approve the integration from one successful password/fingerprint attempt.

On UI failure, use the retained VT and inspect without stopping the compositor:

```sh
pgrep -af 'quickshell.*lock.qml'
journalctl --user -b --no-pager --grep='harmony-lock|quickshell.service.pam'
hyprctl getoption misc:allow_session_lock_restore
```

Direct source-launch output belongs to its launching terminal unless the owner
routes it to the journal. Process presence does not establish protection. If
the locker died and the compositor refuses replacement, recovery may require
ending the graphical session from the separately authenticated VT, losing unsaved
work. There is no promised in-session recovery in this implementation. Do not
force-unlock automatically or change restore policy during a failure. Keep
hyprlock installed and retain the previous routes for rollback in subsequent sessions.

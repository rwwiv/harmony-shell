# Native session lock

Status: opt-in implementation, pending owner-run VM and hardware validation.
Installation copies files only. Harmony's Lock action dispatches `harmony-lock`;
installation does not edit desktop bindings, hypridle or live PAM.
Never run `lock.qml` as a rendering smoke check: it acquires a
real compositor lock. Use the separate fake-backed preview below.

## Boundaries

The locker runs separately from the panel, notifications and greetd. It uses
Quickshell's `WlSessionLock`/`WlSessionLockSurface` (`ext_session_lock_v1`), not an
overlay window. Authentication is disabled until the compositor reports `secure`,
an interactive output exists, and power monitoring is available without a pending
transition. A process being alive, an accepted IPC request, or `locked=true` is
not proof of protection. Look for `operation=lock,result=secure` in its output.

The shared artwork, credential editor and controls are presentation only.
Both greeter and locker instantiate `authui/AuthScene.qml`; the scene owns
the compact, centered secondary action directly beneath its authentication
challenge. The locker supplies **Use password** or **Retry password** as needed.
Spacing matches the artwork-to-heading ink gap to the instruction-to-button-label
ink gap, excluding the button's padding and hit target. The first prompt appears
without a slide or fade when authentication becomes ready. Later method switches and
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

Fingerprint starts first. The separate `harmony-lock-fingerprint` PAM example
uses `pam_fprintd.so max-tries=3 timeout=-1`: PAM counts failed verifications and
enforces the limit without an idle reader timeout. Scan-quality retries are not
necessarily failed verifications. Exhaustion, unavailable hardware or module failure switches to
password. The visible **Use password** button cancels fingerprint immediately;
only one conversation is active. Once started, a fingerprint conversation that is
withdrawn for suspend, observation loss or loss of all outputs also falls back to
password, rather than resetting its scan budget. Each new lock starts with fingerprint again.

The independent 35-second deadline bounds PAM startup until its first fingerprint
message, and bounds password startup/verification. Waiting at a fingerprint or
password prompt has no idle/typing deadline. Retry remains
subject to the host PAM stack, including faillock; Harmony never resets counters.
Fatal password failures retain the lock and offer **Retry password**. Cancellation
invalidates the attempt before aborting its PAM child; stale completions cannot
unlock a replacement attempt. Authentication and drafts are withdrawn across
observed power transitions, monitor observation loss and the loss of all outputs.

The password service example mirrors the inspected hyprlock auth policy with
`auth include login`. Review it against the target system rather than assuming
that include is portable. Quickshell calls `pam_authenticate` only, not
`pam_acct_mgmt`, `pam_open_session` or password-change functions. Account-expiry
and session-management checks are not supplied by this client. Never point it at
a user-controlled PAM directory or run the locker as root.

PAM services are **examples, not installed policy**:

- `integrations/pam/harmony-lock`
- `integrations/pam/harmony-lock-fingerprint`

A separately authorized owner/system administrator must review and install them
root-owned under `/etc/pam.d/` before native use. Missing password service prevents
the initial lock request. The source entrypoint performs the same presence check;
it does not establish that the stack can authenticate. No sudo/greetd PAM changes
are needed. Fingerprint supplies no password for encrypted keyrings or LUKS.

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
/opt/quickshell-greetd/bin/quickshell --path "$PWD/lock-preview.qml"
```

The preview offers fingerprint, exhaustion/fallback, password retry, backend
failure and neutral/wallpaper specimens. Submission stays pending; no timer
pretends to authenticate. Closing it exits only the preview. This source-only
entrypoint and `lock-preview/` are excluded from release payloads.

Use a trusted Quickshell build matched to installed Qt. The investigated private
runtime is `/opt/quickshell-greetd/bin/quickshell` (Qt 6.12.1); its greetd backport
does not change session-lock behavior. The distro binary was built for Qt 6.12.0
while the runtime is 6.12.1. Do not move the private runtime into desktop PATH or
replace the distro package implicitly. Rebuild it when Qt changes.
The native process also needs `busctl` and `gdbus` for read-only logind observation;
the launcher uses `flock` and `timeout`. On Arch these come from systemd, glib2,
util-linux and coreutils. Fingerprint requires fprintd and existing enrollment.

After separate PAM authorization and VM validation, the owner can invoke the
real source entrypoint:

```sh
/opt/quickshell-greetd/bin/quickshell --path "$PWD/lock.qml"
```

It stays resident after authenticated unlock so Wayland can process the release.
File watching is disabled. Only a `lock lock` IPC admission method is exposed;
there is no IPC unlock. After explicit file installation, `harmony-lock` launches
the installed entrypoint or sends that bounded IPC request to its resident. Its
default runtime is the private path above; `HARMONY_LOCK_QUICKSHELL` selects another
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
wrong-password retry and host lockout policy. Verify three failed fingerprint
attempts, automatic password fallback, **Use password** during an active scan,
missing/busy reader, module failure and cancellation near a successful scan.
An abandoned attempt must not unlock a later lock or post-resume attempt.

While locked, remove/reconnect active/passive/all outputs, suspend/resume, exhaust
graphics resources only in the VM, and deliberately terminate/disconnect the
locker. Check that normal desktop content/input never becomes available after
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

# System login integration

Status: native greeter under owner-run validation. It is the login screen at boot
and after logout.
The native greetd transport requires Quickshell's cancellation-reply fix, either
in an upstream release or backported to `v0.3.2`. Unpatched `0.3.2` is unsupported.
Nothing here is deployed or enabled by the home installer.

## Boundaries

Production compositor candidates must have a stable 1.0-or-later release.
Sway remains the current host; no replacement has been selected.
Evaluate alternatives against demonstrated runtime, dependency or maintenance
cost. A single fullscreen greeter is not, by itself, a reason to prefer a kiosk
compositor or replace Sway.

`greeter.qml` uses `login/GreeterController.qml` and the approved shared screen.
greetd/PAM retains authentication authority. A successful PAM flow launches only
an argv from the root-controlled session allowlist; no UI text becomes a command.
Session environment is limited to the fixed Wayland/XDG desktop fields.

Greeter/compositor output goes to the journal under `harmony-greeter`; the
allowlisted user-session command is exec-wrapped by `systemd-cat` under
`harmony-session`. Stdout has info priority and stderr error priority; neither
stream is discarded. The wrapper preserves argv, exit status and process ID,
including the compositor PID used for cleanup. Inspect these with
`journalctl -b -t harmony-greeter -t harmony-session`. Journal setup failure stops
that command rather than silently dropping its diagnostics. The wrapper's own
setup/exec failures can still be reported on the console before the target runs.

This removes those commands' output from the VT during graphical handoff. It
does not change VT switching or add an artificial startup delay, nor capture output from
profiles greetd sources before invoking the command. A remaining flash of boot
or profile text needs separate identification; it is not proof these log streams
are still being written to the console.

The owner's native login test confirmed that journal routing removed the text
flash. That observation does not establish the duration of the separate graphical
handoff or desktop startup.

The settings loader reads `/etc/harmony/login.json` once and freezes its validated
snapshot for the process lifetime. Configuration is not live desktop state. User
names, labels and session choices may be configured; passwords, tokens and arbitrary
environment fields are not accepted. Replacing a request clears the input and its
undo history. Verification keeps a disabled-grey bullet count, never the response.
QML/Qt strings do not guarantee immediate memory zeroization.

One output has the interactive prompt. A display of the preferred type takes
over when it connects if the prompt is on the other type. The active display
stays put among equally preferred displays; when choosing among multiple
eligible displays, connector name breaks ties alphabetically.
Moving the prompt clears the draft without cancelling authentication. Other outputs
show the neutral background without keyboard focus or a credential field. No
developer controls appear in the production host.

This slice includes account/session policy, greetd adaptation and logind power
requests. Native layout switching and Caps Lock observation are not wired.
Unsupported actions are hidden rather than pretending to work. The standalone
design preview keeps its fake controls and never connects to the login backend.

Keep only `[default_session]` in greetd's session settings. If a local override
added `[initial_session]`, remove that table to disable automatic login at boot.

The dummy backend deliberately supplies sample accounts, sessions and keyboard
layouts. None is discovered from the host. Its power menu includes Sleep; the
preview makes no system power requests.

### Fingerprint login

The full system-login installer defaults to password-first for local Unix accounts:
it enables fingerprint **after the first password login per user per boot**.
It is a greetd PAM policy, not a
UI setting. With a separately authenticated VT available, run:

```sh
./setup.sh --system-login --check
./setup.sh --system-login --dry-run
sudo ./setup.sh --system-login --install
```

The first login skips the reader and requires a nonempty local password. This
profile does not support homed-only accounts. Its check, dry-run and install
require `/usr/bin/cc` and Linux-PAM development headers (`gcc` and `pam` on
Arch). The helper builds during setup, never at login. The PAM module remembers
the password branch on that conversation, then records eligibility under `/run`
when greetd closes the opened PAM session, normally at logout. This proves
password authentication, not that the desktop started successfully. Failed
authentication attempts, cancelled pre-login requests and unauthenticated
greeter sessions don't qualify. An unclean session exit may require another
password login. Other users remain independent. Reboot clears eligibility;
locking, unlocking and suspend do not. Installing mid-session does not credit
a previous login. On later logins a failed or unavailable reader falls back to
the password; there is no immediate switch while a fingerprint scan is waiting.
This does not change screen-lock, sudo or LUKS authentication.

To verify, log in with a password, log out normally, and check that the reader
is offered on the next login. After reboot, verify the password is required
again. To restore fingerprint from the first login without changing other PAM
services, run `sudo ./setup.sh --system-login --install --pam-only --fingerprint`.

The opt-in standard PAM flow tries a fingerprint first, with
`max-tries=3 timeout=-1`. There is no idle scan countdown. Three failed
verifications, missing enrollment or an unavailable reader lead to the password
path. Scan-quality retries do not necessarily consume attempts; the module owns
that count, not translated UI text. There is no immediate **Use password instead**
button: the owner chose the standard serialized flow rather than a greetd fork.
Recognized English placement prompts display as “Touch the fingerprint reader to log in”.
Errors, swipe directions and unfamiliar/localized instructions remain unchanged;
this presentation mapping never selects an authentication method or result.

Inspect and enable it explicitly:

```sh
./setup.sh --system-login --check --pam-only --fingerprint
./setup.sh --system-login --dry-run --pam-only --fingerprint
```

After saving desktop work, run `scripts/test-greetd.sh --fingerprint` from an
already logged-in retained plain VT other than VT1. The helper checks first,
then stops the display managers, applies only the requested PAM update with a
backup, and starts greetd. It does not deploy unrelated runtime changes. Use
`scripts/test-greetd.sh --no-fingerprint` to restore the distribution auth include
from Harmony's profile. The install journal also supports byte-exact guarded
restoration. Neither option changes sudo, SDDM, lock-screen PAM, enrollment or
keyring encryption. Pass the desired override on subsequent full installs;
without one they apply password-first. A `--pam-only --gnome-keyring` update
leaves the fingerprint selection alone.

The installer recognizes the stock Arch greetd/system-local-login/system-login/
system-auth authentication chain and refuses custom authentication policy before
writing anything. Instead of prepending a `sufficient` rule that skips security
gates, it expands the recognized **auth** chain into greetd's local profile:
secure-TTY, nologin, shell and faillock preauth checks precede fingerprint;
environment and faillock completion follow either successful verifier. The
ordinary `--fingerprint` password path retains the existing homed/unix/authfail
controls; `--password-first` uses the local password verifier instead. Account and
session policy still use the shared system-local-login includes. Optional
GNOME Keyring hooks are preserved and compose with the managed profile, but a
fingerprint does not provide the password to unlock an encrypted keyring/home.

This is a dedicated auth-policy snapshot: after system PAM policy changes,
re-run `--check --pam-only` with the selected fingerprint policy and reconcile the profile before
continuing to use it. Automatic integration refuses changed base auth rules;
it does not silently copy new policy or replace administrator customizations.

**Cancellation limitation:** with no idle timeout, changing accounts or cancelling
while the reader waits may remain blocked until PAM produces another message.
Keep the retained VT available; use the SDDM recovery commands below if needed.
Harmony acknowledges real PAM info/error messages, keeps retry messages
non-terminal, and shows the password field only when PAM actually asks for it.
Its request watchdog stops after a method instruction rather than treating an
idle fingerprint wait as an outstanding user response. Native reader verification
remains owner-run; installation/checks never authenticate or enroll a finger.

Source inspection against installed greetd 0.10.3 and fprintd 1.94.5 establishes:

- `pam_fprintd` accepts `timeout=-1 max-tries=3`. Its Linux verification loop also
  has a SIGINT/signalfd interruption path returning `PAM_AUTHINFO_UNAVAIL`, followed
  by device release. This depends on the caller blocking SIGINT correctly; a bare
  signal to an arbitrary worker can instead terminate it. It is a candidate for
  cooperative backend interruption, not an exposed greeter API.
- greetd's public create request accepts a username, not an authentication method
  or arbitrary PAM service. Its per-connection request loop awaits the next PAM
  message before reading another request. `get_question()` holds the context's
  write lock across that wait, and cancellation needs the same lock. With an
  indefinitely waiting module, ordinary cancellation is not a reliable immediate
  escape, even through another connection. Its worker cancellation message is
  consumed by the PAM conversation, not by fprintd's verification event loop.
- A QML call to fprintd `VerifyStop` is not a shortcut: fprintd requires the same
  D-Bus connection that claimed the device. Restarting the daemon or signalling
  loosely discovered root PIDs is not an acceptable fallback mechanism.

The Quickshell cancelled-response backport does not resolve this daemon-side
interruption limitation. An immediate password-switch action remains separate
backend work: it would need explicit capability, worker/attempt identity, safe
signal masking and verified reader release, without manufacturing PAM success.
No such backend extension is included in this standard-flow integration.

Evidence: [greetd request loop](https://github.com/kennylevinsen/greetd/blob/0.10.3/greetd/src/server.rs#L69-L93),
[context wait/cancellation](https://github.com/kennylevinsen/greetd/blob/0.10.3/greetd/src/context.rs#L223-L249),
[worker conversation](https://github.com/kennylevinsen/greetd/blob/0.10.3/greetd/src/session/conv.rs#L11-L27),
[fprintd PAM module](https://gitlab.freedesktop.org/libfprint/fprintd/-/blob/v1.94.5/pam/pam_fprintd.c),
and [device claim checks](https://gitlab.freedesktop.org/libfprint/fprintd/-/blob/v1.94.5/src/device.c).
The matching Arch greetd 0.10.3-2 recipe applies no authentication/cancellation
patches (its source edit removes a documentation feature attribute).

### Per-output content sizing

The default remains `scaling.owner: "content"` until compositor-owned sizing has
passed owner-run native review. The new opt-in `owner: "compositor"` moves the
same physical-size target to Sway; it does not combine both size adjustments.
This affects only the greeter and its physical preview, never the desktop or
native lock-screen output configuration.

#### Compositor-owned sizing

QS collects logical pixel density and geometry, then the output controller
selects `native DPI / referenceDpi`, applying the global `factor`, conservative
bounds and rounding to Wayland's 1/120 scale increments. The automatic scale is
bounded to 0.75–4 before the factor; the final output scale is bounded to 0.5–4.
The 144-DPI default retains the approved physical geometry, subject to rounding.
Refresh and scale changes share one serialized IPC/readback path.
This policy owns output scale when enabled; use `outputScales` for administrator
overrides rather than competing static Sway scale rules. Sway recomputes logical
geometry/cursor mapping when scale changes, so native review includes layout
and pointer feel, not just the credential group's size.

Use Sway's actual output scale to recover native DPI from Qt's logical density.
Do not multiply by QScreen DPR: Qt Wayland can report screen DPR 2 for an output
scaled at 4/3. The initial measurement requires Qt geometry to match the Sway
snapshot within one logical pixel. Native density is then cached per screen
connection/native resolution, avoiding feedback from rounded logical dimensions
after changing scale. Automatic targets also use a one-step (1/120) deadband
across UI reloads; explicit overrides remain exact. Reconnects invalidate the cache. The legacy content
resolver remains unchanged for rollback and other consumers.

The greeter uses content factor **1** in this mode, retaining the authored field,
gap and 1.2× footer preference. It initially waits for policy/readback completion,
with a three-second display budget, then shows the UI even if output setup fails.
Missing metrics or rejected commands leave the current Sway scale in place and
emit `operation=output-scale` diagnostics (shared query failures use
`output-policy`); they never trigger extra QML scaling.
Subsequent coherent metrics/hotplug updates can be applied while the UI is live.

Example:

```json
"scaling": {
  "owner": "compositor",
  "mode": "physical",
  "referenceDpi": 144,
  "factor": 1,
  "outputs": [],
  "outputScales": [
    {"name": "DP-1", "scale": 1.25}
  ]
}
```

`outputScales` is an optional exact connector override, replacing the automatic
output scale. Legacy `outputs[].factor` values remain content multipliers and
are not reinterpreted. Compositor ownership requires physical mode and an empty
legacy `outputs` list; migration refuses other combinations before writes.

Preview explicitly from an already logged-in plain spare VT:

```sh
/usr/bin/python3 -B scripts/vt-preview.py greeter --scale-owner compositor \
  --quickshell /opt/quickshell-greetd/bin/quickshell
```

This changes only that preview compositor's outputs. The default preview remains
content-owned; nested previews cannot enable compositor-owned scaling. Scale-only
testing can also use `--refresh unchanged`. No running pre-feature preview gains
scale changes through a source reload without the explicit startup environment.
The explicit runtime option matches production's Qt-compatible private build;
it does not change desktop PATH or the nested preview's system-runtime default.

After native review, `scripts/test-greetd.sh --compositor-scaling` explicitly
deploys the runtime and migrates/backups login JSON in the same install journal.
`--content-scaling` selects the legacy path without discarding saved output-scale
overrides. Omission preserves existing ownership/settings. Guarded restore of
the enablement journal restores both original runtime and original configuration;
do not roll back only the runtime while leaving new config fields behind.
These scaling flags cannot be combined with PAM-only installation.

Verify both displays, repeated scale/refresh readback, text/icon appearance,
cursor size/speed, tap/click targets, menus, hotplug and VT return. Geometry may
retain the same physical target while font pixel-size rounding changes slightly.
No real output changes are part of automated checks.

#### Legacy content-owned sizing

Harmony sizes the greeter independently of Sway's output scale. Automatic physical
sizing is the default, including when an existing login JSON has no `scaling`
field. Sway still selects output modes and Qt's rendering DPR; no scale commands
or global Qt scale overrides are applied.

Each output gets its own style. Geometry, typography, hit targets and popup
constraints scale directly, without a whole-scene image transform. The authored
64-unit artwork, 284-unit field and 30-unit gap retain their proportions; footer order is
unchanged. Short screens retain scrolling/clearance rather than fit-to-window zoom.

The initial reference is 144 DPI (a 284-unit field is approximately 50mm wide
when the automatic correction is not bounded). Quickshell forwards Qt's physical
pixel density in device-independent dots/mm. Multiply by screen DPR to recover
native DPI, then divide by reference DPI and **window** DPR for the content
multiplier. Screen and window DPR can differ under fractional scaling. The
automatic correction is bounded to 0.75–2; a global adjustment and final 0.5–3
bound apply afterward. These are initial defaults, not calibrated hardware claims.
This retained conversion fits the greeter's original coarse 1×/2× Sway defaults;
fractional-host consumers need separate review because Qt screen DPR can round
up. It is not the native-density calculation used by compositor ownership.

Invalid density or native DPI outside 50–500 falls back to the configured factor,
normally 1. Qt can supply a plausible estimate when EDID dimensions are missing
or inaccurate; that estimate cannot be distinguished from real physical data here.
Viewing distance is also unknown. Use a manual override when necessary. Logs with
`operation=content-scale` report the output, source, recovered DPI, both DPRs and
resulting factor, never input contents. Scale changes close menus without clearing
the credential draft.

Optional fields in `/etc/harmony/login.json`:

```json
"scaling": {
  "mode": "physical",
  "referenceDpi": 144,
  "factor": 1,
  "outputs": []
}
```

Use `mode: "native"` for the previous fixed-logical-size behavior. `factor`
adjusts automatic or native sizing globally. An entry such as
`{"name": "eDP-1", "factor": 0.9}` in `outputs` replaces the final multiplier
for that connector, rather than multiplying the automatic result. Names are exact
Quickshell output names, not monitor identities. Factors accept 0.5–3 and reference
DPI accepts 96–192. Existing settings are preserved by installation.

Owner-run native checks must cover both monitors, readable feedback, popup
clamping, click targets, keyboard navigation and hotplug. Static and synthetic
checks do not establish physical size or rendering quality. Source edits never
update the installed greeter implicitly.

The source-only nested preview accepts `--scaling native|physical` (physical by
default) and `--ui-scale 0.5..3`. For example,
`/usr/bin/python3 scripts/nested-preview.py greeter --scaling native --ui-scale 1.25`
exercises enlarged layout and menus without authenticating. A nested compositor
may report synthetic physical dimensions; use it for layout, not calibration.

### Footer data and actions

Production accounts and sessions come from the validated, frozen login JSON,
not from the preview's sample lists or automatic OS/session-file discovery.
The account remains visible with one configured user; the session control hides
with one session. Selected labels are bounded and elided visually, retaining the
full accessible name. Choosing an account cancels/replaces authentication;
choosing a session selects only an allowlisted launch command.

The power control consumes the logind provider's capabilities, status, errors and
pending state, and routes confirmed actions back through the greeter controller.
No preview capability or dummy action is used in production. The keyboard
selector is different: its production provider remains unimplemented, so the
control is hidden and the compositor's configured keymap applies. The preview's
sample layout choices are not evidence of native layout switching. Developer
spacing/fullscreen controls are also excluded from production.

The physical preview uses Qt's default renderer, while the production launcher
currently requests Qt's software backend. Greeter icons request analytic curve
rendering where supported and use Qt's antialiased raster fallback in software
mode. Software offscreen checks cover scaling and edge coverage, not native
GPU-driver artifacts or actual display throughput.

### Persistent input preferences

`/etc/harmony/login-input.sway` holds local Sway input directives shared by the
greeter and physical VT preview. This file is system-local configuration, not a
copy of desktop input settings or a source-tree hardware profile. Fresh installs
create an empty commented default; upgrades preserve its contents. The nested
preview does not read it.

The physical preview includes this file when present, on its next launch. It
builds the combined config inside its private temporary directory, without
modifying the checkout. The production Sway template includes it directly.
Existing `/etc/harmony/greeter.sway` is also preserved on upgrade, so add
`include /etc/harmony/login-input.sway` there once when adopting this setting.
Do not reload the live compositor as part of editing: apply through the next
owner-run preview or greeter launch.

Use `swaymsg -t get_inputs` in the active compositor to identify exact input names.
Per-device identifiers avoid slowing every mouse when tuning a TrackPoint.
`pointer_accel` accepts -1 to 1; `accel_profile adaptive` selects velocity-dependent
acceleration. These directives configure the dedicated compositor only, not the
logged-in desktop. Do not put commands or autostarts in the input snippet.
New greeter and physical-preview compositor defaults enable touchpad tap-to-click;
the local input snippet can override this. Existing preserved greeter configs
need `input type:touchpad tap enabled` in the shared snippet to adopt it.

### Automatic refresh selection

The refresh policy selects the highest advertised refresh rate at each active
output's **current resolution**, without itself changing resolution, scale,
rotation or position. Optional compositor-owned sizing separately changes scale
as described above. On initial connection, Sway normally supplies the display's preferred
mode; Harmony raises only its refresh rate. It does not trade resolution for Hz
or construct custom modes. Mode availability still depends on the connected
GPU, cable and dock, not just the panel's specification.

Selection runs at startup and when Quickshell's screen list changes. A 15-second
snapshot also covers resume/DPMS without a screen-list change. Bounded Sway IPC
queries and mode requests run outside
interactive button/key handlers. Failures are logged and do not hold up
authentication or remove the UI. Rejected targets are not repeatedly attempted
for the same connected output; reconnecting allows another attempt. Readback
distinguishes a mode-request acknowledgement from an observed refresh change.
Once an upgrade is observed, its attempt is cleared so a later same-screen
refresh regression can be corrected; rejected/unconfirmed targets stay suppressed.
Look for `operation=output-refresh` in the UI logs.

The system-owned login JSON accepts `"maximumRefresh": false` to leave Sway's
mode selection unchanged, including explicit administrator output settings.
The default is `true`, including when this optional field is absent.

Fresh physical VT previews use the same policy. `--refresh unchanged` disables
it for comparison or recovery. Nested previews do not request physical modes.
Existing previews started before this capability was added do not enable mode
changes on a source reload; exit and launch the helper again to test it. Mode
selection and actual animation throughput require owner-run native validation.

### Greeter power requests

The production power menu is independent of the keyboard selector. It remains
visible when permissions cannot be checked or all actions are denied, showing a
quiet status or a failure rather than disappearing. Restart and shutdown are
individually disabled; Sleep appears only when permitted. Each action requires
confirmation, and opening another popup never commits it.

`PowerController.qml` queries logind's `CanReboot`, `CanPowerOff` and `CanSuspend`.
Only `yes` permits a request; `challenge` never opens an authorization dialog.
The fixed `busctl` commands use the system bus, explicit deadlines, no service
activation, no interactive authorization and method argument `false`. No Python
process starts on a button press.

The provider resolves logind's current unique bus owner before starting its
`gdbus` signal listener; monitoring and requests stay pinned to that owner.
Readiness also requires bounded `PreparingForShutdown` and `PreparingForSleep`
snapshots. The listener still sends GLib's activation-method request, but its
unique-name destination cannot activate logind. Its banners are not an AddMatch
acknowledgement, and snapshots are not atomic with signals. A stale true snapshot
can conservatively keep login paused; a false snapshot never releases a hold.

Authentication is withdrawn synchronously before a request is dispatched, including
when an external logind transition is observed. An RPC acknowledgement is not
completion: login remains paused through an observed `PrepareForSleep` or
`PrepareForShutdown` true-to-false cycle. A definite denial or failure before
dispatch can release the local hold. Timeout, disconnection or lost observation
cannot establish cancellation; an uncertain request keeps login paused and shows
an explanation. Recover from a retained VT rather than bypassing that hold.
Native permission, inhibitor and resume behavior still require owner-run checks.

## Quickshell dependency

The installed Quickshell 0.3.2 can report `ReadyToLaunch` for a cancellation
acknowledgement if the next authentication request has already started. Both
account switching and wrong-password recovery reproduced this with a private fake
peer, without PAM or a session launch. This is not proof of an authentication
bypass: greetd independently rejects an unauthenticated launch. It is still not a
sound login client lifecycle.

Upstream fixed the cancelled-response accounting in
[`5c4f4c71484f84e12d45c3c988db3c80d3029670`](https://github.com/quickshell-mirror/quickshell/commit/5c4f4c71484f84e12d45c3c988db3c80d3029670).
Treat this as a package dependency, not a Harmony-maintained commit allowlist.
For `v0.3.2`, backport the two greetd source files from that fix and verify the
cancel/retry behavior before installation. A build reporting `0.3.2` alone does
not establish whether it includes the fix. Do not replace acknowledgement-safe
response accounting with delays or deferred callbacks in the UI.

Quickshell uses private Qt APIs and must be rebuilt when Qt changes. Install a
trusted package built against the installed Qt; do not deploy a build that warns
about a Qt build/runtime mismatch. Harmony does not probe build metadata or run a
subprocess to approve the runtime. Configuration still must validate and freeze
before the authentication controller and fullscreen surfaces are loaded.

Native PAM/session validation remains incomplete. The host's original Arch `0.3.2-1`
package is unpatched and must not be used for the production greeter.

The local `v0.3.2` backport was built with all features enabled against Qt 6.12.1.
Its two changed source files match the upstream fix exactly. A private fake peer
reproduced false readiness on the original installed binary; the patched binary
passed delayed cancellation acknowledgement, pending-response cancellation, rapid
replacement and authentication-failure retry checks, including a genuine final
success after the stale responses. Harmony's actual controller also passed
account-switch and wrong-password retry checks without issuing a launch request.
These checks used no PAM, real credentials or session execution. The build is not
installed merely by compiling it; use a system package before live activation.

### Side-by-side Quickshell

Use `/opt/quickshell-greetd` as the secondary patched installation prefix:

- `/opt/quickshell-greetd/bin/quickshell`: the runtime used only by greetd.
- `/opt/quickshell-greetd/lib/qt6/qml`: its tooling metadata.
- `/usr/bin/quickshell`: remains owned by the distribution package and unchanged.

Do not add the private `bin` directory to the desktop's `PATH`, replace the system
binary, or symlink the greeter to a user-writable build checkout. The whole private
prefix and its ancestors must be root-owned and not group/other writable.

The historical local package name `quickshell-greetd` collides with the unrelated
AUR greeter project. On December 4, 2026, an upgrade from local `0.3.2-1.1` to
that project's `2.1.0-1` removed this private prefix while leaving Harmony's
configured runtime path unchanged. The local runtime package is now named
`harmony-quickshell-runtime`, preserving the configured prefix; do not downgrade the unrelated
greeter package or substitute an unpatched system binary for real authentication.

The companion checkout is `../quickshell`, based on `v0.3.2` with only the upstream
cancellation fix backported. Configure a **separate** build for the private prefix:

```sh
cmake -S ../quickshell -B ../quickshell/build/greetd -GNinja \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX=/opt/quickshell-greetd \
  -DINSTALL_QML_PREFIX=lib/qt6/qml \
  '-DDISTRIBUTOR=Local v0.3.2 + upstream greetd fix 5c4f4c7'
cmake --build ../quickshell/build/greetd --parallel 6
```

The existing verified `../quickshell/build/src/quickshell` was configured for `/usr`.
Do not relocate its installation with just `cmake --install --prefix`: upstream's
`qs` alias embeds the configured binary directory. Configuring the private prefix
up front avoids writing an alias under `/usr/bin`. The companion
`packaging/README.md` describes the local `harmony-quickshell-runtime` Arch package that
owns only this private prefix, with no replacement/conflict against `quickshell`.
These are build/install instructions, not a claim the private prefix is installed.

The greetd example selects the executable explicitly:

```toml
[default_session]
user = "greeter"
command = "/usr/lib/harmony/login/run-greeter /opt/quickshell-greetd/bin/quickshell"
```

The compositor launcher passes that exact runtime path to `run-ui`; there is no
desktop-global environment override. With no executable argument, the launcher
uses `/usr/bin/quickshell`, appropriate only once that package includes the fix.
Both installations still share the system Qt libraries, so the private runtime
must also be rebuilt after Qt updates.

## Configuration

### Nested interface development

With Sway installed, run from a Wayland desktop as your normal user:

```sh
/usr/bin/python3 -B scripts/nested-preview.py greeter
```

Add `--outputs 2` for two virtual output windows. Each requests 1280×800 at scale
1; the parent compositor still controls window placement and available size.
This source-only environment uses `login/SurfaceHost.qml` with the fake
`PreviewController.qml`. Only dummy credentials should be entered.

F2 resets to the greeter prompt, F3 shows simulated session startup, F4 retries,
F5 switches light/dark, F6 toggles simulated Caps Lock, F7 shows a visible-response
challenge, F8 a security-key instruction, F9 backend unavailability, and F10 moves
the preferred output and starts a new fake prompt. F11 shows the fake fingerprint
login prompt; F12 compares progress in the prompt slot (the preview default)
with progress in a separate row. Neither layout has an idle heading. Enter submits the
dummy response and leaves verification pending until a preview control changes
the state. No timer pretends that authentication succeeded. `greeter-preview.qml`
is the windowed greeter design playground with the component gallery, sizing
controls and loading studies.

Close with Ctrl+Shift+Esc inside the nested compositor or Ctrl+C in the launch
terminal. The launcher forces the Wayland-only backend (no DRM fallback), creates
private runtime/config/cache/state directories and a separate session bus, and
supervises QS, Sway and the bus in separate child process groups, then cleans them
and their temporary files up on exit. UI startup failures propagate to the launcher.
It inherits neither the
greetd socket nor the desktop's bus/settings. This is development isolation, not
a sandbox against malicious QML. Nothing is installed or activated. Production
launchers deliberately continue to refuse nesting.

Nested rendering/input checks do not verify PAM, physical outputs, VT handoff or
session launch.

### Physical-output preview from a spare VT

After logging into a spare Linux VT as your normal user (for example Ctrl+Alt+F3),
run from this checkout, without sudo:

```sh
/usr/bin/python3 -B scripts/vt-preview.py greeter
```

`./preview-greeter.sh` selects compositor-owned scaling and the private
Quickshell runtime for the same physical preview.

This is still a dummy preview, not a greeter login session. It does not register
PAM/login hooks, change VT login, stop a display manager, install files, authenticate
or launch a desktop. The helper requires an already active local logind `tty`
session and its foreground native `/dev/ttyN` terminal owned by the caller.
Logind must report the matching positive physical VT number and session TTY.
Desktop terminals, SSH, root and background invocation are refused. It rechecks the
session immediately before starting Sway; it never activates a different VT.

kmscon is not a supported launch environment. An owner-run attempt froze the
preview VT and input reached the existing desktop. A matching logind VT number
did not establish a safe graphics/input handoff; the precise failure mechanism
is not established. The helper refuses PTYs before starting any children. It
does not stop or replace kmscon. Use a separate plain getty VT instead; supporting
kmscon requires an explicit, independently validated ownership/handoff design,
not merely relaxing terminal validation.

Sway uses DRM/libinput with logind seat access, not a nested backend or a separate
seat daemon. The physical monitors on that seat show the preview while this VT
is active. The other desktop remains running on its own VT; switching back should
restore it. Normal VT switching remains available. The compositor uses default
output resolution/scale defaults, matching the uncustomized greeter host, rather than the
nested preview's virtual 1280×800 outputs. Custom installed Sway output settings
are not read. The refresh policy raises the rate at that resolution to the
highest advertised value unless `--refresh unchanged` is supplied. Physical
density and window DPR therefore come from real outputs,
though EDID accuracy and perceived sizing still need human review.

The preview uses the same function keys as the nested preview; F10 toggles the
preference between external and internal displays. Exit with **Ctrl+Shift+Esc**
to return to the launching VT shell. Then switch back to your desktop's existing
VT (VT1 if that is where it runs).
`--ui-scale 0.9` or `--ui-scale 1.1` adjusts content size on the next launch;
`--scaling native` disables physical-density correction for comparison. Neither
option persists settings. Use dummy text only.

The helper shares the nested preview's private bus/runtime and supervised cleanup,
but allows native rendering instead of forcing Qt's software backend. It inherits
no greetd socket, desktop bus, display socket, Qt scale override or desktop settings.
Only the explicit system-local `login-input.sway` snippet is shared with the greeter.
On startup/UI failure, supervised children stop and the helper returns an error.
If graphics/input become unresponsive, switch to another VT and send TERM to the
helper PID from `pgrep -af 'scripts/vt-preview.py'` using `kill -TERM PID`
(replace `PID` with the printed helper PID); do not stop greetd or the
existing desktop to end this preview. Native DRM acquisition, VT switching and
return-to-desktop behavior require owner verification; static checks do not prove
them. This harness remains source-only and is excluded from installed payloads.

### Production settings

`config/login.example.json` is a template, not an active configuration. Replace
`CHANGE_ME` with an intended login account and review each session command. Set
`preferredOutput` to `external` (the default) or `internal`. The greeter infers
internal panels from DRM connector names: `eDP` (including
[Apple Silicon panels under Asahi Linux](https://github.com/AsahiLinux/linux/blob/asahi/drivers/gpu/drm/apple/dcp.c)),
`LVDS`, `DSI`, `DPI`, and `SPI`. Other names count as external. A missing or
empty value defaults to `external`. An exact connector name is also accepted
as an override for drivers with unusual naming. The greeter does not inherit
desktop focus.

The default command starts the installed upstream Hyprland desktop entry under
UWSM. It does not invoke an Omarchy wrapper. The launcher supplies a minimal Sway
configuration with US keyboard layout; review `integrations/greetd/sway.conf` for
the target machine. The UI does not advertise an unobserved layout selector.

Keep `/etc/harmony/login.json`, `/etc/harmony/greeter.sway`, the launchers and every
QML/JS/resource ancestor root-owned and not group/other writable. Settings contain
public account/session metadata and may be 0644 for the dedicated greeter user.
Do not launch a greeter from user-writable QML, symlink it into a home directory,
or put credentials in this JSON. The dedicated `greeter` account must not be root.

## Offline system payload

Run as a regular user from the checkout, choosing a new output path:

```sh
/usr/bin/python3 -B deploy/stage_login.py --output /tmp/opencode/harmony-login-payload
```

Output must not already exist. Its ancestors must be real directories owned by
root or the current user, without group/other write permission unless protected
by the sticky bit. Assembly uses an exclusively created 0700 directory, published
as 0755 only after completion. Use an exclusively owned source and destination;
this is not a sandbox against another process with the same UID. Root invocation
is refused; staging does not need privileged filesystem access.

The payload is a system-root tree plus a SHA-256/mode manifest:

- `usr/share/harmony/`: greeter, shared visuals and validated login controller.
- `usr/lib/harmony/login/`: dedicated compositor/UI launchers.
- `etc/harmony/greeter.sway`: inactive compositor defaults.
- `usr/share/harmony/examples/`: JSON and greetd configuration templates.
- `usr/share/doc/harmony-login/`: this guide.
- `usr/share/licenses/harmony-login/` and artwork notices: retained licenses.

It deliberately does not create `/etc/greetd/config.toml`, active login JSON,
service links, PAM overrides, users or boot images. Staging does not install the
payload. The explicit system-login mode below installs root-owned files; the
ownership of an unprivileged staging tree is not suitable for live login.

The two small PreviewPosition/PreviewSlider visual types remain dependencies of
the shared scene, but production fixes `previewToolsEnabled` to false. Preview
entrypoints, fake controllers, gallery and simulated displays are excluded.

## System-login file installation

The full source checkout/archive supports `setup.sh --system-login`. This is
separate from the default home installer and is not included in a home-only
release payload. It installs files only: no package installation, account creation,
service enable/start/stop, display-manager selection, compositor reload or boot
configuration changes. Install or restore from the logged-in desktop while
greetd manages the session. The next greeter launch reads the installed UI.
Let the operation finish before logging out: files are replaced atomically
one at a time, not as an entire tree.

The default runtime is `/opt/quickshell-greetd/bin/quickshell`; it must already be
installed root-owned, along with greetd, its dedicated `greeter` account and PAM
configuration, Sway, Hyprland, UWSM, `busctl`, `gdbus` and `systemd-cat`. Use
`--quickshell /usr/bin/quickshell` only
after separately verifying that the system package includes the upstream fix.
No command changes the desktop PATH or replaces the distribution's binary.

An isolated system-root install uses a real non-root account name only to generate
public login metadata; it does not copy the account's home settings or state:

```sh
mkdir -p /path/to/isolated-system
# Seed this root with the target's /etc/pam.d/{greetd,system-local-login,system-login,system-auth}
# and /usr/lib/security/pam_fprintd.so to validate the default policy offline.
./setup.sh --system-login --dry-run --destdir /path/to/isolated-system \
  --login-user YOUR_ACCOUNT --configure-greetd
./setup.sh --system-login --install --destdir /path/to/isolated-system \
  --login-user YOUR_ACCOUNT --configure-greetd
```

Here `--destdir` is a **system root**, unlike the home-like root of the default
installer. Run isolated operations as a regular user, never root; the existing
destination and its ancestors must be trusted directories owned by you or root,
without other-user write access except sticky directories. Same-UID concurrent
mutation is outside this installer contract. `--check` inspects live dependencies
and cannot be combined with `--destdir`. A verified `stage_login.py` payload may
be supplied with `--payload`.

For a later owner-controlled installation, first inspect dependencies and changes:

```sh
./setup.sh --system-login --check
./setup.sh --system-login --dry-run --login-user YOUR_ACCOUNT --configure-greetd
sudo ./setup.sh --system-login --install --login-user YOUR_ACCOUNT --configure-greetd
```

`--login-user` is required when `/etc/harmony/login.json` is absent. Its initial
session is the allowlisted Hyprland/UWSM command in the example policy; optional
`--login-label` and `--preferred-output` supply public defaults. Existing login
JSON and greeter Sway settings are preserved. `--configure-greetd` explicitly
backs up and writes `/etc/greetd/config.toml` with the chosen runtime; without it,
greetd's configuration is untouched. Writing this file does not activate greetd
or replace SDDM as the selected display manager.

### Optional GNOME Keyring integration

`--gnome-keyring` explicitly adds optional auth and session hooks to
`/etc/pam.d/greetd`, after its existing `system-local-login` includes. It requires
the installed `pam_gnome_keyring.so` module and the recognized stock greetd stack;
custom control flow or incompatible existing hooks require manual review and
produce no installation transaction. Existing compatible hooks are preserved.
GNOME Keyring hooks are opt-in, independently of the default greeter PAM policy.
PAM changes use the same guarded
backup/restore journal as other files. Neither mode changes SDDM, sudo PAM or
keyring contents/passwords.

For an owner-run password-login installation, add `--gnome-keyring` to the check,
dry-run and install commands above. This supplies the missing greetd integration
when the Login keyring password matches the account password. It does not supply
a password to autologin or fingerprint authentication.

In the separate cold-boot investigation, SDDM autologin reported no available
password and the keyring daemon asserted before greetd started. The owner
manually unlocked the Login keyring, so its current state cannot establish
whether it unlocked automatically. Leave SDDM and the keyring files unchanged
pending an untouched SDDM cold-boot timeline.

For that diagnostic, boot normally through the unchanged SDDM configuration,
record the first unexpected prompt's exact title and time, and leave it locked
until these read-only logs have been collected:

```sh
journalctl -b -u sddm.service --no-pager -o short-iso \
  --grep='Reading from|Session .*selected|Starting Wayland user session|gkr-pam:'
journalctl -b _COMM=gnome-keyring-d --no-pager -o short-iso \
  --grep='assertion|discover_other_daemon|control socket|Secret Service'
```

This distinguishes a reproducible SDDM initialization failure from later
display-manager switching. It does not recover or inspect any secret contents.

After that separate diagnostic, an existing installation can be updated from the
source checkout. Inspect the PAM changes before installing:

```sh
./setup.sh --system-login --check --gnome-keyring
./setup.sh --system-login --dry-run --gnome-keyring
```

Keep a separately authenticated VT available when changing PAM. There is no
need to stop the display manager to install the files.

```sh
sudo ./setup.sh --system-login --install --gnome-keyring
```

This preserves existing login JSON and greetd configuration and does not change
the selected boot manager. Keep the printed backup path for guarded restoration.

The installer uses the same snapshot, atomic-write and guarded recovery engine as
the home installer. System-login journals live under
`/var/lib/harmony/login-backups/INSTALL-ID`. All backups finish before runtime
writes. To restore an installation:

```sh
sudo ./setup.sh --system-login --restore /var/lib/harmony/login-backups/INSTALL-ID
```

Restore refuses files changed since installation, restores overwritten files and
removes only newly installed files owned by that journal. It does not change
service selection or restart anything. For isolated roots, also pass the same
`--destdir`. Inspect generated configuration and complete the owner-run checks
below before any actual display-manager switch. No real PAM/seat/session behavior
is established by the isolated file-installer checks.

## Before any live switch

Use a disposable VM first, with the fixed Quickshell dependency:

1. Install a supported Quickshell build, greetd, Sway and the selected user session
   through the OS package manager. The payload installer does not install these
   dependencies. Rebuild Quickshell if its Qt build/runtime versions do not match,
   and verify that its source/package contains the cancellation fix. Do not use
   verbose version reporting when collecting basic version metadata; it also
   gathers environment/system diagnostics.
2. Install the reviewed Harmony files through the explicit system-login installer,
   without enabling services. Confirm files/modes and root-owned settings; the OS
   greetd package supplies its dedicated greeter account and PAM configuration.
3. Save the previous `/etc/greetd/config.toml` and display-manager configuration
   before replacing anything. Keep another working VT and know the original
   display manager. The observed host baseline is SDDM; do not assume that for a VM.
4. Only then select Harmony's inactive greetd example through the target system's
   normal display-manager workflow. This guide intentionally does not prescribe
   an activation command before the required VM validation.

Starting the production entrypoint can take over display/input. Do not run it as a
desktop preview or an automated rendering check. `greeter-preview.qml` is the separate,
fake-backed, owner-run design preview.

## Owner-run checks and recovery

For an existing installation, `scripts/test-greetd.sh` saves the explicit
stop/install/start sequence. Save desktop work, exit the preview and run it as
your normal user from a retained plain VT other than VT1. It checks dependencies,
stops SDDM/greetd, installs this checkout with its default PAM policy and starts greetd.
Its optional `--fingerprint`, `--password-first` and `--no-fingerprint` modes apply only the managed
PAM profile instead of deploying runtime files.
`--compositor-scaling` / `--content-scaling` instead deploy the runtime and
explicitly migrate scaling ownership in login JSON, leaving PAM alone.
It refuses desktop terminals and kmscon, does not change boot-manager selection,
and prints recovery commands on failure. It is source-only, never auto-run.

Verify first prompt/focus, password success, empty input, wrong-password retry,
account changes during a pending attempt, session selection, alternate PAM prompts,
transport loss and launch failure. Test display loss/reconnection and 16:9/16:10
scaling. Confirm an abandoned request cannot launch a replacement account/session.
Inspect `journalctl -b -u greetd --no-pager`; a running compositor is not evidence
of successful login. Never use real authentication as an automated check.

For power, check independent menu visibility, denied actions, confirmation and
Escape first. Only when ready to end or suspend the session, exercise the real
actions yourself from the native greeter. Verify that delayed shutdown cannot
restart authentication and that resume or confirmed cancellation starts a fresh
request. After a fresh password login with keyring integration, check whether the
Login keyring needs a separate prompt; don't infer success after manual unlocking.

On failure, switch to the retained VT. These read-only checks identify the selected
manager and its failure:

```sh
readlink -f /etc/systemd/system/display-manager.service
systemctl --no-pager status greetd.service
journalctl -b -u greetd.service --no-pager -n 80
```

For a machine whose saved baseline is SDDM, the owner can restore it from that VT:

```sh
sudo systemctl stop greetd.service
sudo systemctl start sddm.service
```

The last command presents the original greeter and may take display/input. Run it
yourself when ready. This assumes SDDM remains the selected boot manager. If you
explicitly changed that selection, restore the saved service selection separately.
Restore the saved greetd configuration separately; no Harmony script removes
existing configuration or persistent data.

## Verification limits

`make check`, Qt 6 lint and isolated staging do not prove PAM, focus, session
startup or hardware behavior. A fake protocol peer proves only the tested message
ordering. Offscreen checks without a greetd socket must not create an authentication
request. The existing automated suite remains retired; no old runners or fixtures
are restored by this integration.

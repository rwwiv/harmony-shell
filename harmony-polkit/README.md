# Harmony Polkit

Entrypoint: `../polkit.qml`. Uses Quickshell 0.3.2's native Polkit agent,
Harmony's live settings, shared controls, desktop color scheme, and dynamic
accent. No authentication backend, policy, or PAM configuration is replaced.
The package installs the agent but never starts it or replaces an existing agent.

The prompt is a normal floating window titled `Harmony Authentication`, with
standard window focus and no custom layer-shell grab. Its Hyprland window rule
owns centering, radius-16 rounding, the 1px border, blur, and background dimming;
the border matches the OSD's neutral dark/light edge colors without a focus tint.
Native shadows remain disabled. QML fills the entire client rectangle at 92%
opacity, without a second outline or transparent perimeter. The live shared
`PopupSurface.qml` has an opt-in `compositorDecorated` property for this case;
other Harmony surfaces retain their existing decoration by default.
All Harmony Polkit window and border rules live in `~/.config/hypr/harmony.lua`.
The desktop scheme handler only forwards light/dark state to its
`set_color_scheme` function.

The 260px-wide vertical card
defaults to a fingerprint glyph, switching to a lock when PAM requests input,
alongside a short target-user
heading, a monospace command block, and stacked actions. Scan instructions are
available to accessibility, not repeated as visible text. Errors and other
authentication methods retain their messages. The disclosure contains only
labelled Account and Action metadata, with the action ID in small monospace text;
it does not repeat the request or PAM instructions.
Application messages have an additional 8px inset and vertical breathing room.
The command block is inset 12px from the content column. A standalone Cancel
button is centered at 60% of that column; password actions retain full-width
stacked buttons. Commands wrap at word boundaries, splitting only tokens too
long to fit; wrapping does not insert characters into the command text.
This follows the request-led hierarchy of
[Apple's authentication dialogs](https://eclecticlight.co/2025/12/18/how-to-recognise-a-genuine-password-request/)
and hyprpolkitagent's command treatment, not Apple's platform-specific
Touch ID/password switching. It has no automatic expiry. Screenshot protection
is temporarily disabled in the Hyprland rule for live design review.

Quickshell omits structured command metadata. `Presentation.js` therefore only
compacts the exact English pkexec-128 message templates for the standard exec
action. Other policies, locales, and unrecognized messages remain verbatim.
pkexec already shortens command lines over 80 bytes; its ` ... ` stays visible,
and this agent cannot recover the missing arguments. The initial fingerprint
icon is a presentation preference, not proof a scan is underway. A password
request switches it to a lock; a fresh scan instruction can restore it, but a
stale scan message cannot do so after submission. Other method instructions stay
visible. The selected flowing-loop artwork is displayed at 112px from a 1024px
alpha-mask asset, tinted with the current accent (foreground when accents are disabled). It is raster
artwork, not a traced SVG. Asset-loading failure logs a warning and falls back to
the installed Nerd Font; software rendering uses that fallback too. Nothing parsed for presentation
is executed or used to decide authorization.

The fingerprint fades to the theme's error red on failure. Harmony retains
the error text and red tint for at least 1.5 seconds after each error, even if
Quickshell's `showInfo()` immediately replaces it with PAM's retry instruction.
After that minimum, feedback follows the latest native state; an error still
reported upstream remains visible. Another error restarts the hold. Password
fallback, completion, cancellation, and request or identity changes clear the
retained feedback immediately. This hold is independent of decorative motion.
The icon group reserves one status line for errors and verification. The lock
uses a shorter slot than the fingerprint to make room for typed input. While
verifying, the cleared input and Authenticate button stay in place, disabled.
Success closes the prompt immediately;
there is no success-color animation or visual hold.

The window sizes to its contents, with a screen-height cap and scrolling.
Fingerprint and security-key instructions are PAM messages; no input field is
shown until `AuthFlow.isResponseRequired`. Input follows PAM's echo flag,
accepts empty responses without imposing a password policy, and is cleared
with its undo history on submission, cancellation, request replacement, and
prompt changes. Even when PAM requests visible input, the field blocks copy,
cut and export to the primary selection. Paste remains available.
Responses are neither logged nor persisted. QML/Qt strings
do not provide a guarantee of immediate memory zeroization.

Escape, Cancel, and closing the window cancel the active request. The native
agent owns request queuing and retries. The UI uses the default identity chosen
by Quickshell (first permitted identity); account selection is not implemented
in this preview. Details shows the action ID; Quickshell's current public API
does not expose the request's arbitrary detail map or command line separately.

## Try it

Close any existing authentication prompt. Run these yourself, since starting
an agent can present pending requests and take keyboard focus:

```sh
systemctl --user daemon-reload
systemctl --user stop hyprpolkitagent.service
systemctl --user start harmony-polkit.service
journalctl --user -u harmony-polkit.service -b --no-pager -n 30
```

Look for `harmony-polkit registered=true`, not just systemd's `active` state.
The preview exits with failure if registration has not succeeded within eight
seconds; systemd retries at most three starts per minute. If registration fails,
use the rollback below rather than leaving both agents running.

Then run `pkexec /usr/bin/whoami` in your terminal. Check fingerprint success
(prints `root`), Cancel/Escape (no authorization), and the password fallback
after the reader exhausts its attempts. Check initial focus, no password-field
flash, and a wrong-password retry. Fingerprint, PAM, compositor placement, and
focus still require these live checks; static checks cannot establish them.

These commands make a session-only switch. The installer does not enable either
agent at login. Confirm the old agent's actual unit name on your machine rather
than assuming it is `hyprpolkitagent.service`.

## Roll back

```sh
systemctl --user stop harmony-polkit.service
systemctl --user start hyprpolkitagent.service
```

## Verification

Run `make check` from the source root for syntax validation. The previous test
suite has been removed pending a rewrite. No static check registers an agent or
proves authentication behavior; use the explicit owner-run checks above.

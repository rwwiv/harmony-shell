# Greeter UI design

Status: the approved UI applies to the native greeter documented in
[LOGIN.md](LOGIN.md).

The owner selected the open-canvas study on November 30, 2026: warm neutral
background, existing Harmony 和 artwork, one compact credential group and quiet
edge controls. After native review, the owner selected 64px artwork and a 264px
field width, the shorter “Password” label, compact icon/text menu rows, and no
picker row focus outline until keyboard navigation starts. Keep reviewing at
native logical scale. Design every secondary control and state, not only the
main screen.

## Scope

The greeter handles account login at startup and after logout. There is no
automatic login.

Use the windowed, fake-backed Quickshell preview for design work. It does not
connect to greetd, launch sessions, switch VTs or execute power actions.

The UI is original Harmony work. Do not copy or adapt Omarchy implementations.
Keep the existing Polkit UI, launcher and OSD unchanged.

## Composition

- The screen itself is the surface; no enclosing card, glow or drop shadow.
- Use the existing Harmony symbol outlines, preserving their notices. Start with
  the study's Mochiy outline, not a font-dependent substitute.
- Keep artwork, progress status, credential field and feedback on one vertical axis.
  Prompt, retry and pending states keep the field and its actions stationary.
- Reserve a feedback slot. Longer backend messages wrap and remain readable;
  do not truncate instructions or move the commit under the pointer.
- The greeter has no idle heading. It uses the selected account identity and the backend's
  appropriate credential prompt. Retain the artwork during session startup.
- Center the measured main block (artwork, status and visible credential field or
  activity indicator) on the full canvas, not at a raw height percentage.
  Exclude the footer, development chrome, empty field/feedback reservations and
  transient feedback lines from that measurement. Errors grow below the block
  without moving the input target. The same rule applies to 16:9 and 16:10 outputs.
- The requested gap from artwork bottom to the nominal input-slot top is 54 logical
  pixels. Account selection never occupies this gap or the central composition.
  Only the status row can require more
  clearance; do not overlap it to force the requested gap. Gap changes recompute the
  block's center rather than stretching with
  screen height. An optional pixel center offset nudges the complete composition;
  its default is zero. Short canvases enforce clearance and scrolling rather than
  overlap or shrink the controls.
- Login and phase statuses share one quieter, 17px secondary-ink line.
  The placement study offers both requested options: Status with controls puts
  it immediately above the lower input/progress row; Status by icon keeps it 8px
  below the artwork. The lower placement is the initial comparison, not a final
  selection. Inline activity always keeps its status and animated punctuation
  together in the lower row. Statuses include Verifying… and Starting session…,
  with no static Harmony text title or repeated status.
  Errors and method instructions follow the input/progress row in their own slot.
- Center the complete status phrase, including its ellipsis, then apply a slight
  optical correction to the right: one quarter of the ellipsis advance width.
  This is halfway to centering the words alone, not a fully hanging ellipsis.
  Accessibility receives the complete phrase as one label.
- The startup studies are pulsing dots, inline activity punctuation and an
  indeterminate line; the static startup option is removed. Pulse dots are 6px
  with 6px gaps, inline dots are 3px with 4px gaps, and the line is 96×3px. The
  standalone progress indicator begins 12px below the status line (8px spacing
  plus a 4px inset), rather than sitting at the bottom of an empty password slot.
  The smaller in-field dots use the same pulse at their original dimensions,
  with a static treatment when motion is disabled.
- No oversized clock, wallpaper dependency, decorative progress percentage or
  timed success screen in the initial design. These are proposal boundaries, not
  permanent exclusions from future owner-directed design.
- Dark and light use Harmony's semantic palette. No dependency on live desktop
  settings, gsettings or wallpaper-accent generation is allowed before login.
- In the greeter, put the session picker first at the bottom left when there are
  multiple sessions, followed by the account picker. Always show the selected account
  name, not an icon-only trigger. These menus open upward and align with their
  trigger's left edge, clamped to the viewport. Keyboard layout and power stay at
  the bottom right. Account/session controls do not affect main-block centering.

## Native scale

The production greeter now applies a per-output physical-density content
multiplier by default; see `LOGIN.md` for its formula, bounds and overrides.
Controls are laid out at that size, not enlarged as a rendered image. All sizes
below remain authored baseline units, including the approved 54px gap. The
standalone design preview keeps baseline sizing unless explicitly adjusted;
its native-size assertions do not establish production physical size.

The preview uses QML logical pixels with Qt's normal display scaling, without a
fitted screenshot canvas or automatic whole-scene zoom. Moving it between displays
must report the observed screen DPR and available logical dimensions. Keep preview
tools outside the simulated screen and label any optional fit-to-window view as
scaled, never as native size.

The displays observed during planning were 3072×1920 at 2× (1536×960 logical) and
3840×2160 at approximately 4/3× (2880×1620 logical). Use these as review targets.

The selected defaults are 64px artwork height and a 264×40px field, with a 17px
status and Harmony's 15px content/13px quiet text. Use the existing 4/8/16px
spacing relationships and neutral focus treatment. The bottom-row controls and
their menus use a further 1.2× size preference, applied to native geometry, text,
icons and hit targets; the central composition and outer footer inset are unchanged.
Selector carets use 12-unit artwork with a 4-unit text gap. They point up while
expanded and down while collapsed, mirroring their 1-unit optical offset with
their visual weight. Repeat clicks on a trigger close its popup, including when
the popup is dismissed between press and release.
Configured selector labels have a 240-unit width cap and elide rather than
overflowing the footer; their accessible names retain the complete labels.
Power-menu icon/text groups
are leading-aligned with an 8px gap; labels are not centered across a wide row.
The power menu sizes to its contents rather than matching the password field;
confirmation and feedback can grow it within the available window width.
Picker opening retains its selected checkmark without a focus outline. Arrow or
Tab navigation introduces the keyboard outline. Do not shrink existing shared
controls to compensate for an HTML preview's apparent scale.
Selector popups are non-modal: clicking another selector closes the current popup
and opens the chosen one with the same click. Clicking the current trigger toggles
it closed, and an outside click dismisses it. This also applies to the power menu
and source-only spacing controls; switching away never commits a power action.

## Multiple displays

Show one interactive credential group on the configured primary/preferred display,
not a mirrored prompt or a canvas spanning the combined desktop. Other connected
outputs show only the same neutral background. Use the selected output's own logical
bounds and DPR for horizontal centering and vertical anchors, so differently scaled
displays do not enlarge the controls or shift the group between screens.

The greeter host preference is external by default and can be set to internal.
Keep this preference in system-owned login settings rather than inferring it
from desktop focus.

Choose a connected output of the preferred type when available. Keep the current
output within the same preference tier; otherwise break ties by connector name.
If the active output disappears, move the single prompt to another available
output. A preferred type displaces a fallback on hotplug, but an equally
preferred new output does not.
Each move clears its draft and restores input focus without cancelling
authentication already in progress. If all outputs disappear, retain the request in its
controller and show it when an output becomes available. Pointer movement alone
never moves it.

Components includes a schematic dual-display specimen with a simulated primary
selection, connection toggles and a New prompt action. The thumbnails illustrate
placement without changing the actual display configuration. The greeter host
handles per-output surfaces, connector matching and hotplug recovery.

## Native preview

For the real per-output layer-shell host inside a nested Sway window, see
[Nested interface development](LOGIN.md#nested-interface-development). That
source-only harness uses a dummy greeter controller with function-key scenario
controls. Use the windowed design preview below for the full component gallery
and spacing studies.

From this checkout, run the source-only preview yourself:

```sh
quickshell --path "$PWD/greeter-preview.qml"
```

It initially opens a normal, resizable window, not a fullscreen greeter. Maximize or move it
with your window manager to inspect each display at its actual Qt scale. The
bottom strip reports DPR, logical screen/scene dimensions and field dimensions;
there is no whole-scene zoom. Bounds outlines the field's mapped slot. Mark and
Field cycle the candidate sizes without changing other Harmony surfaces.

The pixel-value button beside the keyboard selector opens two live sliders,
including in clean fullscreen mode. Icon / form gap defaults to 54px and covers
16–160 logical pixels in 1px steps. Center offset defaults to 0px and covers
−160–160px in 1px steps. The main block centers automatically from its component
bounds; offset is only an optional optical nudge. Bounds outlines both the input
slot and measured main block for native review. Minimum clearance can limit travel
on small windows. Values survive entering/leaving fullscreen but are not persisted
to disk. Esc closes the popup before exiting clean mode.

The expand button beside the scene's keyboard selector enters clean fullscreen
preview on that window's current output. It hides the development toolbar, warning,
diagnostics, debug bounds and the expand button itself, while retaining the actual
greeter composition and footer controls. Esc restores the tools and the previous
fullscreen state without resetting the
scenario or sizing choices. A compositor-operated fullscreen exit also restores
the tools. This changes only the preview window and is never invoked automatically
or by an agent-run check. Continue to use dummy credentials in clean mode.

The Status with controls / Status by icon selector compares both text placements
while the complete main block remains centered with fixed pixel spacing. Inline
activity keeps its inseparable text/dots together in that lower row, so the placement
selector explains that case instead of offering a misleading independent move.

The Startup selector offers Small pulse, Inline activity and Fine line, starting
with Small pulse. Selecting a style while Scene is on a credential prompt
switches the fake scenario to Session startup so the difference is visible. In
Components, Startup styles shows all three treatments together at native size.
Motion pauses the pulse/line loops and shows their static forms; dark/light,
64px artwork, the 264px field and 17px status text retain their current settings.
Inline dots replace the ellipsis, with the same partial optical-weight correction.

Scene previews the greeter prompt, verification, retries, session startup,
alternate PAM prompts, backend unavailability and withdrawn requests.
Components contains the individual controls, open-menu specimens, confirmations
and failure treatments. Switch dark/light, simulated Caps Lock, missing artwork
and motion from the toolbar. Layout, account and session choices are samples
only. Demo retry and Demo next phase supply fake outcomes;
submitting never authenticates. Use disposable sample text, not a real credential.

For a separate owner-run software-rendering inspection:

```sh
QT_QUICK_BACKEND=software quickshell --path "$PWD/greeter-preview.qml"
```

Close the first preview before launching another. Reset or leaving Components
clears its drafts and closes menus. Closing the preview exits only its process.
The preview entrypoint is excluded from release payloads. The explicit system-login
payload uses the shared `authui/` presentation with the real greetd controller
and logind power provider; see [LOGIN.md](LOGIN.md). The home installer does not
deploy that integration.

## Component designs to review

| Component | Presentation and states | Interaction contract |
| --- | --- | --- |
| Background and identity | Opaque neutral canvas; fixed-ratio Harmony artwork; dark/light and missing-art states | No decorative input capture or wallpaper lookup |
| Credential field | Empty, filled, focused, concealed, revealed, submitting and unavailable; neutral fill and 6px corners | Paste is allowed; secret text is never copied, logged or saved; clear text and undo state on submit, request replacement or withdrawal |
| Reveal control | Existing-style neutral eye glyph, visible and concealed forms, keyboard focus | Explicit action only; conceal on submit, focus loss and request changes; accessible name announces its action |
| Submit control | In-field arrow, hover, press, keyboard focus and pending | Enter submits the current request once; no arbitrary nonempty-password policy; no second activation while pending |
| Caps Lock indicator | Small inline mark only while active, with accessible text | Never change input contents or shift the submit target |
| Feedback | Reserved quiet/error text below the field; long and multiline messages | Error ink marks failure text, not the whole screen or field border; announce new messages without stealing focus |
| Waiting/startup | Pulsing in-field pending dots; selectable passive-startup activity studies and observed phase text | Static dots with reduced motion; no fake percentage or inference of success from request disappearance |
| Keyboard-layout control | Compact current layout and a floating, selected-row list; include variants where needed | Keyboard and pointer selection; Escape closes the list first; reflect actual layout changes and keyboard hotplug |
| Account control | Single-account identity and optional multi-account picker, with avatar/art fallback | Switching account clears credentials and ends the old authentication flow |
| Session control | Compact selected-session value and optional allowlisted session picker | No arbitrary command entry; hide the selector when only one session is supported |
| Power control | Quiet power glyph opening Sleep/Restart/Shut down, plus inline confirmation, pending, quiet status and failure | Independent of the keyboard selector; denied restart/shutdown rows remain disabled; Sleep is capability-gated; no actions in preview; Escape dismisses the innermost layer |
| Backend unavailable | Explanation replaces the password field | Include the explanation in main-block centering |

The gallery must show these controls individually and in context, including their
open menus and confirmation states. The production greeter displays fingerprint,
security-key and other PAM instructions only in response to backend requests.

Instruction-only challenges show the backend's text instead of the credential
field, without a generic three-dot mark or an inferred hardware-method icon.
The dummy security-key scenario is sample text, not detected hardware.

The preview's accounts, sessions and US/Colemak/German layouts are fixed specimens,
not discovered choices. Production accounts and sessions come from system-owned
allowlists; a single supported session has no picker. The production greeter
uses the compositor's configured keymap and hides the layout selector until it
can observe and change the actual layout.

During password verification, retain the submitted bullet count in disabled grey
instead of reverting to the Password placeholder. Clear the actual response and
editor history immediately; only the count is retained in the credential view.
Clear that count on retry, request replacement/withdrawal or leaving the surface.
Submission and verification share a request identity; state changes alone must
not be mistaken for a new credential request.

Keyboard selection, including Ctrl+A followed by typing, deletion or paste, works
in both masked and revealed credentials. Copy/cut shortcuts and context menus stay
blocked. Do not clear every selection to protect the primary clipboard: Qt exports
Normal-echo selections on left-button release, so the revealed editor owns those
pointer events for cursor placement without forwarding that export path. Masked
editing retains Qt's native pointer handling and password export protection.

## State and focus rules

Presentation accepts explicit request identity, prompt, echo mode, state, message,
capabilities and selected values. It emits intent signals, not shell commands.
The greeter and preview controllers each own their requests.
Keep sensitive responses off generic diagnostics and event-history models.

The design review covers initial prompt, typing/reveal, Caps Lock, submission,
wrong-password retry, long error, withdrawn/expired request, session startup,
alternate PAM prompts and backend failure.

Focus starts on the requested credential when available. Tab follows visible
interactive controls. Opening a menu moves focus into it; Escape returns focus
to its trigger.
Menus never submit credentials, and delayed responses cannot affect a replacement
request. Menu selection is read back from the controller, not assumed on press.

Use existing motion roles, including `m.shift` for phase replacement and
`t.pendingDelay` for waiting feedback. Motion never holds up authentication,
recovery or session launch. A disabled-motion presentation retains all state.
State-driven position changes use `m.shift` (140ms, OutCubic). Layout and state
settle immediately; separate paint translations ease the composition and input
anchor to their new positions without feeding animated coordinates back into
centering. Interrupted changes retarget from the current painted position.
Incoming authentication content uses the shared `ContentEntrance` fade on
`m.content`; outgoing content is dropped immediately, never retained with a
credential for animation. Method switching and backend replies arm motion before
changing presentation state.
Initial layout, sliders, window resizing and unavailable/withdrawn requests stay
immediate. Disabling preview Motion finishes active shifts immediately.

The Motion control is preview-only. The greeter does not query desktop settings
before login.

The startup pulse study uses Harmony's existing transcription rhythm (300ms
opacity legs, 120ms stagger). The 1400ms line sweep is an experimental preview
treatment, not a change to shared motion tokens. These loops indicate activity
without claiming measured progress or backend health.

## Verification boundary

The two preview adjustments use the standalone `PreviewSlider.qml`. Quickshell
failed to resolve the earlier inline slider type even though Qt lint passed;
the windowed preview previously reached Configuration Loaded in an
isolated offscreen load check. That check opens no desktop window and establishes
configuration loading only, not native layout, focus or fullscreen behavior.

Run `make check` and isolated `setup.sh --install --destdir` checks when runtime
files are added. They do not prove rendering or authentication. Owner-run native
preview checks establish size, focus and visual behavior; later owner-controlled
VM/hardware checks establish session handoff and authentication behavior. Do not
restore the retired automated suite.

## References

- Harmony: `harmony-panel/DESIGN_LANGUAGE.md`, `components/PanelStyle.js`,
  `components/PopupPalette.js`, and `harmony-polkit/`.
- [Apple login guidance and screenshot](https://support.apple.com/en-us/102633):
  inspected the credential grouping and edge controls, not a specification for
  Linux authentication or framebuffer handoff.
- [Breeze preview in KDE's Plasma/6.0 tree](https://github.com/KDE/plasma-workspace/blob/Plasma/6.0/lookandfeel/sddm-theme/preview.png):
  inspected compact account/credential grouping and separate secondary controls;
  this is a historical preview, not a claim about the latest Plasma release.
- [DMS greeter 1.6 documentation](https://duxlabs.dev/docs/1.6/dankgreeter/):
  documented visual continuity with its lock screen. No screenshot was available
  in the consulted greeter documentation, so no visual claim is based on it.

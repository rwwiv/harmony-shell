# Harmony design language

## Authority and scope

This is the canonical guide for future Harmony panel work, consolidating the
approved desktop rules as of October 7, 2026. `STYLE.md` retains implementation
notes and explicitly separated history; [shared controls](../components/STYLE.md)
documents reusable APIs. Superseded measurements, screenshots and study sheets
are not current specifications. Upcoming networking studies are proposals until
explicitly approved; they do not change the existing Network behavior.

Share presentation roles, not one universal Audio scaffold. Detailed information,
compact status and purpose-specific surfaces have related typography and geometry
but different compositions. Domain wrappers own labels, service observations,
request wiring and safeguards; shared components own paint and geometry. Import
through `components -> ../components`, preserving the consumer-local symlink.

## Hierarchy, spacing and alignment

Use the system font. Identity headers are single-line, regular 18px text through
`CompactPopupTitle`, not oversized or bold titles with redundant subtitles.
Header artwork fits a 26px envelope in its own native coordinate system; the
header row accommodates 32px actions. Do not resize bar artwork to match headers.
Purpose-specific confirmation questions can wrap; do not turn them into identity
headers or remove their activation safeguards.

Align fixed-family header ink with the body's leading edge. Use a fixed union
across service states, not the current state's ink bounds: quieter or narrower
states must not move the title or artwork. Measure the icon-to-title gap from ink,
not transparent canvas. Headers add no horizontal inset inside the content column.

| Role | Approved geometry |
| --- | --- |
| Frame | Equal margins, normally 16px; Session 20px. |
| Trailing action lane | 32px; overflow dots and leading-aligned command carets share its center. |
| Bluetooth header to summary | 16px, then an inset divider below Devices/Pair. |
| Switch | 44px hit target, independent of track/thumb paint. |
| Compact detail action | 32px minimum target, 28px pill paint. |
| Larger desktop control | 6px corners; not a global replacement for legacy control geometry. |
| Outer surface | 8px corners gated by live `appearance.roundedCorners`. |

Use `PanelStyle.js` tokens instead of copied numbers in menus. Center the whole
text/icon group for centered commands; selectors retain leading text and a
trailing caret. Keep labels, device identity and local feedback on stable leading
edges. Values can retain their purposeful property alignment; do not left-align
everything merely to share a scaffold. Verify mapped label and paint bounds,
not padding properties alone.

Flat command labels start at their content edge, without inheriting filled-button
padding. Hover and hit geometry do not determine label alignment. Filled pills,
fields and choice rows retain intentional internal padding; centered commands
still center the entire text/icon group. A leading compact disclosure aligns its
label with surrounding text, even when its padded pill extends into the frame
margin. Align dividers with the content column, without a second inset.
Feedback may use the frame margin only
with at least 2px clearance from the surface edge. Scrolling inventory preserves
feedback room on both sides while keeping its vertical clip. Reserve
its scrollbar in the margin, never by shifting device dots or disclosure carets
away from the shared trailing lane. Compare actual glyph ink, not just its canvas.

Related controls stay together; task groups have deliberate separation. Revealed
content needs its own spacing, and collapsing it leaves no phantom gap. Dividers
separate meaningful groups, not every row. Known device battery values, including
zero, belong to identity rather than the action lane.

## Control roles

- `CompactPopupTitle` supplies quiet identity; `PopupOverflow` holds existing
  external settings handoffs in top-right `⋮`, with 40px menu commands. Handoffs
  close the popup and release owned work and secrets before external navigation.
- `PopupDetailCommand` is a compact local action, such as Bluetooth
  Connect/Disconnect. Larger modes and commands use their own approved geometry.
- `PopupSwitch` displays observed On, Off or Unknown. Clicking requests a change;
  it does not establish success. Unknown is not an off-position thumb. Tailscale's
  client action is an observed-state switch, not a Connect/Disconnect pill.
- `PopupChoice` and readback-driven device wrappers choose values. Floating
  selectors do not become nested disclosure lists. Selection and keyboard
  navigation are separate states.
- Disclosures expose purposeful additional content, never a single low-value
  property. Battery has no Details disclosure in the approved desktop build.
- Desktop sliders and switches have rounded paint with independent hit geometry;
  sliders share the light switch thumb and neutral track palette. Legacy square
  roles, launcher/OSD silhouettes, icon contours and semantic dots remain separate.
- `PopupNavigation` remains available for independently approved navigation;
  its existence does not authorize restoring desktop settings footers.

Labels are short and literal, without trailing ellipses: Pair device, Choose
network, Network settings, Bluetooth settings, Custom. Keep the `⋮` icon.
Navigation, disclosure, selection and mutation are different roles, even when
they share a button primitive.

## Configurable palette and interaction

Use semantic Zenbones defaults through validated `appearance.popup` settings,
not literal colors in domain layouts. Accent emphasis is configurable and enabled
by default. `PanelSettings.qml` watches the settings file, debounces reloads and
applies a complete validated snapshot; invalid or unreadable settings retain the
last valid snapshot (defaults before the first valid load) and log diagnostics.
A theme engine can generate that contract without a second parser or daemon.
See [settings fields and validation](README.md#live-configuration) and `Settings.js`.

Primary/secondary text and resting control fills use the approved stronger
contrast. Button hover uses muted configured-accent tint; accent-off uses neutral
roles. Quiet text-only controls retain their purposeful foreground feedback rather
than becoming filled buttons. Overflow hover is circular, without an extra cursor
change. Continuous tracks remain neutral rather than becoming accent meters.

Selected dropdown rows use the configured selected tint and a right-side
checkmark; accent-off retains a neutral selected treatment. Bind authoritative
selection to observation/readback, not the latest request or hovered row. Local
draft choices remain drafts. Keyboard focus has an independent visible cue,
including on selected rows; focus never changes selection or dispatches actions.
Pointer-driven returns must not manufacture keyboard-focus highlighting.

Rounding changes paint, not dimensions or input targets. Keep geometry, opacity,
blur, artwork, bar metrics and semantic dots independent of palette changes.
Popup surface defaults to 96% opacity with fully opaque content; Session remains
opaque. List tint retains its independent 60% default. OSD and launcher stay at
75%, and the bar at 50%.

## Truthful observed state and feedback

The UI presents useful state, not a backend health report. Routine observations
stay quiet: no loading prose, dimming, flicker or layout shifts. Retained data is
not fresh mutation authority. Failed relevant Network reads show Unknown and
suppress affected SSID/metrics, never stale details or Last observed prose.
Unknown is distinct from confirmed Off, Disconnected, Unsupported and success.

Hide unavailable optional features; use neutral placeholders for missing details.
Do not invent telemetry, fake freshness or a second generic error banner. Keep
actionable failures, credentials, validation and recovery beside their initiating
control. Log diagnostic context even when fallback presentation stays quiet.
Requests, progress and failures must never masquerade as confirmed state.

Busy gates the affected operation, not unrelated navigation, copying, draft edits
or details. Preserve explicit activation, confirmation, fresh-state checks, target
identity, request correlation and lease ownership. Named brightness controls
require exact display mapping and fresh readback; no focused-display substitution.
Recording shows Stop only when observed active and never substitutes process age
for an unavailable timer. Native power-profile APIs retain their documented
optimistic-state limitation; do not invent guarantees absent from the API.

## Approved composition examples

| Surface | Approved family and composition |
| --- | --- |
| Audio | Flat information/control body; unboxed mute, leading device selector, rounded volume control. Applications is a compact local disclosure above unboxed streams; Mixer is in top-right overflow. No redundant subheading or inner card. |
| Battery | Charge, state and available estimate together, with available power-profile selection. No Details or invented properties. |
| Bluetooth | Compact title and observed power switch; 16px to Devices/Pair summary, divider below. Connected devices first, then single-line saved rows under one Saved devices heading; saved disclosure has breathing room. Compact connection pills, secondary `⋮`, local pairing prompts. Confirmed Off keeps only header/power and settings overflow; On restores inventory without scanning. |
| Tailscale | Compact title, centered status dot and observed client switch; two-line Exit node/name-with-caret and independently centered routing switch. Confirmed client Off hides routing; connected with routing Off retains it. Connection details and More options are matching quiet disclosures: no resting fill, equally padded hover shapes. Connection details starts collapsed and holds tailnet plus selectable, labelled IPv4/IPv6, without Copy. More options holds applicable LAN access, DNS, subnet routes and saved account selection. |
| Controls | Approved default desktop family has two labelled modes, Capture/Record, independently named brightness rows and tray. `panel.studyLayout` (default true) also selects dedicated Bluetooth/Tailscale bar entries; false preserves legacy Controls. Legacy split connectivity controls share observed paint and one animation clock, but keep independent actions and feedback. |
| Session | Headerless normal view, Lock/Sleep above Log out/Restart/Shut down; opaque filled commands, equal 20px margins. Confirmation keeps Cancel initially focused and explicit activation. |
| Network | Existing details-first plain Ethernet/Wi-Fi groups, read-only Ethernet, selectable details, semibold primary-size section headings and regular primary-size SSID. No Interface row or repeated Connected line. Choose network opens a focused picker and discovery; Refresh is picker-only. Settings is an overflow handoff. Networking study changes remain proposals. |
| DND, Keep awake, Calendar, Reminder, Tray | Compact title/corner alignment where applicable; preserve each surface's purpose, navigation and safeguards. Do not infer a new scaffold or navigation from another panel. |

Tailscale remembers an explicitly chosen node per account across menu close/helper
restart, not shell restart. Choosing while routing Off does not enable routing;
restoration requires a fresh eligible node. Observed routing and account selection
remain authoritative. Do not modify the external vpn-picker.

## Review and verification

Use approved corrected compositions, not historical screenshots, as examples.
Read the relevant domain safeguards before changing presentation. Offline fixtures
establish geometry and modeled interaction, not live compositor focus, scale or
hardware behavior. Native behavior remains user verification. Follow the focused
Network/Audio gates in `README.md` when implementing those presentation changes;
documentation edits do not require runtime action.

Do not test through real session, connectivity, power, recording, audio, brightness
or idle actions. Preserve the independent motion, OSD and bar contracts described
in `STYLE.md`; those are not templates for popover composition.

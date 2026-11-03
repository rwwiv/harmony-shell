# Panel style

## Current design authority

The [Harmony design language](DESIGN_LANGUAGE.md) is the one guide for
hierarchy, geometry, control roles, palette, interaction, motion and panel
compositions; read it first. This file records implementation contracts: the
Motion, Feedback and fallbacks, and Stable bar envelopes sections describe the
code as it is and change in the same commit as the code they describe. Where one
still describes behavior a guide rule replaces, that rule's native-status tag
names the commit that changes it. The [shared API guide](../components/STYLE.md)
documents components, not a universal menu scaffold.

The layout and artwork record below preserves prior work rather than silently
discarding it. Superseded headers, Battery Details, Tailscale client pills/Copy,
settings footers, accent-off defaults and Session layouts are not current guidance.
Historical layout passages inside the contract sections are explicitly marked
and never override the guide.

## Historical desktop/layout record (superseded)

Everything in this section, through Motion, is historical context, not an
alternative current specification. Accepted rules are consolidated in the
canonical guide; older conflicting measurements remain here only as provenance.

### Desktop build record, October 7

Latest first-build feedback supersedes the older presentation defaults below:
accent emphasis defaults on (still configurable), sliders and switches use rounded
desktop paint with independent hit targets, and compact info-and-controls headers
replace oversized titles. Existing fallback navigation lives in a top-right `⋮`,
not body footers; useful actions and disclosures remain beside their subjects.
Battery omits its low-value Details disclosure, retaining useful charge/state/ETA.
Bluetooth uses a 16px header/summary gap and a divider below the device summary,
while retaining 44px switch targets. Shared header artwork uses a 26px envelope,
larger than bar icons without changing their geometry.
Routine reads do not dim or flicker
confirmed values. Failed reads still become Unknown and writes retain freshness gates.
See `20261007-enable-harmony-accent-and-secondary-overflow.md` in the central vault.

The `20261007-105916-enumeration-and-disclosure` study is the current build
direction. This section supersedes historical layout descriptions below for
Controls, Bluetooth, Audio, Battery and Session. Their domain safeguards and
capabilities remain independent of the visual changes.

- Controls has two labelled temporary modes, Capture/Record commands and the
  existing tray. Bluetooth and Tailscale move to exclusive bar popovers. The new
  Controls arrangement is the default through `panel.studyLayout` (default true); false retains legacy Controls.
- Compact detail commands use pill paint inside independent 32px targets. Larger
  modes/commands use gentler 6px corners. These are roles, not a global radius change.
- Bluetooth attaches optional known battery information to identity, keeps normal
  rows single-line, and retains exceptional local states. Pair belongs with inventory,
  Saved owns its disclosure, and Bluetooth settings is the terminal handoff.
- Audio keeps mute unboxed and separates Applications content from its trigger and
  Mixer. Battery puts available remaining-time information with charge/state;
  additional properties retain a purposeful Details disclosure.
- Session is headerless in its normal view: one full-width Direct column, Lock/Sleep above Log out/Restart/Shut
  down. Filled commands, balanced insets and tighter confirmation spacing retain
  Cancel's initial focus and explicit activation safeguards. Its surface stays opaque.

Use Zenbones palette defaults and validated semantic settings. Accent emphasis is
optional and enabled by default; disabling it leaves active modes distinguishable with neutral
inverse state. The settings contract permits theme-engine generation without a
second theme parser. Independent launcher/OSD materials and semantic dots are not
redefined by this layout pass.

Approved interaction refinement: brighter primary/secondary text and stronger
resting control fills; muted configured-accent hover and observed selected rows,
with a right-side checkmark. Accent-off uses neutral state roles. Overflow hover
uses a circular fill without an additional cursor change. Focus remains distinct
and never changes selection or dispatches an action.

Tailscale routing separates chosen node from active routing: labelled Exit node
field with a right-side routing switch. Routing Off retains
the account-scoped choice in the root controller's memory, not a durable store.
Confirmed client Off hides the routing group; connected-but-routing-Off keeps it.
LAN access, DNS and subnet routes belong under Preferences; Account is a filled
selector in the main body whenever the snapshot is current.
Connected status sits beside the title with a centered dot; addresses are selectable
and individually labelled, without an extra Copy button.

Controls shows "Recording" with Stop only while confirmed active, never elapsed
time. Unknown blocks Record, not Capture, and has one reason line. Shared capture
admission rejects busy/pending launches in Controls and the shell entry point.
Capture/Record glyphs share the strip's 22px path table and retain a 1.5px stroke
when drawn at command size 16. Mode failures take a full-width, prefixed error
line. Elsewhere an unavailable timer stays unavailable, not recorder process age.

After capture, one divider introduces the entry row. Session is its trailing
quiet icon, with power ink on the content edge, its own Tab stop and literal
tooltip/name. It closes Controls immediately and opens Session on that screen.
The power path is shared through CustomIcon: default 1.5 at the entry, 1.25 for
Shut down. Other kinds retain their default weights and native boxes; the unused
second SessionIcon drawing is removed. Set reminder leads as a catalogue-labelled
Quiet text command, ink on the content edge and feedback outdented 12, without a
tooltip or chevron. It has its own Tab stop after Record, announces a dialog,
closes Controls on that frame and opens Reminder on the host screen. Session's
position stays fixed. The bell arrives separately.

DND and Keep awake have no separate popups. Their Controls tiles carry the
behavior descriptions in both tooltips and accessibility. Degraded feedback is
prefixed with its mode's name under the mode grid: stopped hypridle is independent of requested
inhibition; failed DND sound synchronization persists only while DND reads On,
until a clean write or an Off/Unknown reading. It has no duplicate one-shot error.
The rollback layout retains both conditions through its existing error labels.

Central decisions: `20261007-configure-harmony-semantic-colors-through-settings.md`
and `20261007-build-harmony-task-controls-with-explicit-display-ownership.md`.

See the canonical [shared control API and style guide](../components/STYLE.md).
Menus import `components` and `components/PanelStyle.js` through the consumer-local
`components -> ../components` symlink. Preserve the link and canonical sibling
directory; Quickshell rejects imports escaping its virtual configuration root.

Shared popup primitives provide palette, spacing, and host behavior. Network's
current task-based composition is independent of historical reference layouts.
Its frame has a 16px inset. Shared commands have real 12px horizontal/6px vertical
insets and at least 40px hit targets; switch targets and credential fields retain
44px. All normal text uses the system font. Audio, Battery, and Controls now use
reviewed presentation roles, as do Bluetooth and Tailscale. Generic details retain
their existing composition.

### Earlier layout-family record

Use related detailed, compact-status, and purpose-specific compositions, not one
Audio scaffold. The approved `~/Pictures/harmony-layout-study/` sheets are a
historical proposal with these accepted corrections: tighter footer padding while
retaining 40px click targets, no redundant Connected line below Wi-Fi SSID, and
Unknown instead of Last observed details after failed Network observations.
Shared `PopupNavigation` provides quiet terminal navigation with an inset divider,
leading label and trailing chevron. Local commands/disclosures stay with their
subject. Geometry belongs in `PanelStyle.js`; do not infer exact new spacing from
the sheets. Battery and Controls retain their approved layouts. DND and Keep awake
use compact title/corner alignment; the idle title is Keep awake. Session, Calendar,
Reminder and Tray preserve their semantics without invented navigation.

Decisions: `~/Developer/memory/decisions/20261006-use-related-harmony-popover-layout-families.md`
and `20261006-show-unknown-for-failed-harmony-network-observations.md`.

Command and navigation labels never use trailing ellipses, including commands
that open a picker, confirmation, or external tool. Use Pair device,
Choose network, Network settings, Bluetooth settings, and Custom. See the shared [label rule](../components/STYLE.md#labels).

Battery stays flat: status-led shared header with percentage/state subject and
estimate inline or at the title edge on a second line, then a label-above filled
power-mode selector across the 16px group gap. It shows the API value directly,
without pending/readback state. Unknown uses the question-mark BatteryIcon case.
There is no Details disclosure or invented property. Profile availability and
requests stay native; shared selector keyboard handling owns the dropdown.

Controls retains two columns, with no tray entry, divider or grid. Mode tiles
size to two content lines, icon/label then On/Off/Unknown. Pending writes do not disable mode presses; the
latest intent owns shown state. Only your own changes and failure rollback blend,
including mid-blend retargeting; observation flips jump. Keep awake stays the
native no-confirmation case, and the DND corner dot keeps confirmed state.

Tray art stays 20px in the legacy Controls grid behind `panel.studyLayout: false`
until 0.6c. The tray popover's shared
`trayArtSize` token is 16px; menu icons keep TrayItemIcon's implicit 12px size.
TrayItemIcon requests its logical image size, leaving provider DPR scaling to
Qt, with PreserveAspectFit, smooth sampling and mipmaps for the final GPU scale.

Tray slots use object identity, not the app's id. Surviving entries retain their
first-seen order and delegates; arrivals append and departures close gaps. The
pure reducer can hold empty departed slots and defer arrivals while frozen,
except the last departure always empties it. The legacy grid stays unfrozen and
still closes its child menu on inventory changes. New text helpers preserve app
text verbatim, prefer tooltipTitle over title/id, and keep attention wording once.

TrayStrip uses one right-to-left grid: 16px unfiltered art over a 24px
lit tile in each 32px cell, with 4px frame padding and at most eight columns.
The OSD-material frame paints a radius-16 squircle at every size, with an inset
1px edge and no frame shadow. Its Rectangle retains geometry/input but no paint.
Normal popup defaults are unchanged. The tile's radius-12 squircle has an opaque
osdSolid gradient, edge band and contact shadow; hover/press/menu states affect
only that paint. Keyboard focus owns the neutral ring; the attention dot stays
at the art centre plus (9, -9), above both. Missing art reserves an empty box.

Slots freeze under pointer use or an open menu; last departure always empties.
Rows beyond nine share one capped scroll region, fade and indicator. App menus
are headerless in all hosts, including the retained Controls grid. Shared tooltip
extensions add literal description/failure lines, host-column clamping and warm
grid handoff without changing ordinary tooltip defaults.
Deferred member/tooltip layout uses owned zero-delay timers, so switching modules
discards pending work with the strip rather than calling into a retired Loader context.

TrayRouting admits a loaded visible module before excluding Session, Capture and
Reminder. An already-open tray closes globally before opening guards; retained
exit paint is not open. Otherwise focused-screen selection (first fallback), bar
visibility, registration and both capture handoff/busy guards govern admission.
The host resolves its trigger through the loaded row's `trayControl` alias.
Only `toggle()` is exposed by the nested IPC handler; injected objects stay on
the routing object.

PanelPopover consumes `keyboardOpening` once per opening, including direct
module switches. Its deferred open/content-load resets coalesce behind
`contentResetPending`; close clears both flags before any early return. The
menu's reset hook receives the flag even when false, and consuming an opening
without a hook also clears it. TrayStrip replaces its prior keyboard mode on
reset, focuses the first live cell and keeps that initial tooltip quiet. Keyboard
entry draws the ring immediately; pointer reopening clears it.

TrayModuleButton occupies the leading 38px bar slot, before Launcher and 和, with
the shared 28px hit height, foreground shadow and no fill or open-state paint.
It is present only with registered apps and reads no layout key. Its name is
"Tray" and its accessible-only hint counts apps and declared attention. Click and
right-click toggle the right-aligned popover; hover does not. Last departure cancels mapping even
during exit. Controls retains its grid for this intermediate revision.
`appearance.trayGlyph` selects layers or circle (default layers) with immediate
live switching, using shared CustomIcon paths, heavy contours or font glyphs.

BarAttentionDot owns the shared bar badge paint: default glyph content, an inkBox
in wrapper coordinates and active=false by default. Its 5px attention disc is
centred on the ink box's top-right corner, over a 0.6px inverted alpha-mask halo
supersampled 4× like BatteryIcon's badges. TrayModuleButton supplies its unchanged
glyph-relative optical box: (1, 1, 14, 14) for ripple/font or (3, 3, 16, 16) for heavy.
A 4px whole-pixel paint-capture margin keeps the overhanging badge in the existing
BarIconSlot foreground shadow; mapped glyph and layout bounds remain unchanged.
Status changes jump, including while open; no glyph placement, slot bounds, hit
area or pitch changes.

- Level glyphs draw unreached parts as outlines in their own ink (0.75 inside a
  band narrower than four strokes, the set's 1.5 otherwise), never a dim fill
  (REVIEW.md rule 3b); one meaning, one glyph (rule 3a). Ripple and heavy Wi-Fi
  use 0.75 strokes; the battery keeps its 1.5 case. Volume is excluded:
  its waves appear or disappear. Ripple unknown forms reuse CustomIcon's
  `unknown` at 18 by 18, with the battery's mark scaled 0.72 about its body
  centre (11, 9). Font profiles and PopupSwitch's unknown value text stay unchanged.

ControlsButton reuses BarAttentionDot with a 23 by 14 ink box centred inside its
unchanged 23 by 18 layout envelope, and the same 4px paint-capture margin. The
dot and accessible-only missed count require a ready notification backend and
unseen > 0. ControlsMenu's Notifications entry uses the same helper on CustomIcon's
bell, whose two 24-box revision paths scale their geometry but keep a 1.5px
absolute stroke. The entry is absent when not ready; Session's position stays fixed.
The corner cluster is unchanged. Native checks remain for the symbol's clear
top-right in both fonts, halo/shadow appearance and red legibility over light,
warm wallpaper; offline bounds tests do not establish those checks.

`appearance.trayBacking` validates tile/well only, defaulting to tile. The well
paints opaque osdSolid at the frame's 4px inset with a radius-12 squircle and an
inset 1px edge. Stations keep the same 32px cells and 16px art: their 24px outline
at (4, 4) has radius 8, no rest paint except a missing-art edge, a high-chip hover
edge and chip fill while pressed. Menu-open holds hover; the neutral keyboard
ring follows the station outline. Translucent station tokens composite over the
well without Qt.tint. Live backing changes preserve cells/focus and unload tile
paint; PanelInstance binds the setting live, defaulting to tile without settings.

Bluetooth/VPN details
segments are 40px wide and share the main segment's observed-state base, foreground,
and existing 120ms state blend. Each half keeps independent pointer/keyboard feedback
and dispatch; details remains available when the main action is busy or unavailable.
Joined edges stay square inside the optional 4px outer tile corners. The 18px title retains
40px uniformly fitted 和 vector artwork. `appearance.heavy` selects Dela Gothic
One with the approved solid-cutout native family, or Mochiy Pop One with the
existing icon profile, for bar, headers, Controls and audio OSD. Both bar outlines have 14px
ink height (`PanelStyle.barHarmonyInkHeight`) centered in the retained 23×18px
envelope, preserving 38px production button pitch. Comparing actual production
rows at 18/16/14px favored 14px beside the neighboring silhouettes; Dela remains
heavier by design. Only inner paint shrinks, never layout or hit geometry.
The header stays in its 40px square; Dela fits by width. Original brush artwork is
retained as inactive legacy artwork. Other ControlsIcon designs keep their metrics.

Bluetooth uses a reviewed title with an optimistic power switch and plain
device content only when not confirmed Off. Off keeps the header, power switch,
and Bluetooth settings, without device rows or Pair. It cancels owned work and
clears prompts; On restores the overview without scanning. Unknown keeps
uncertainty explicit rather than pretending the radio is Off.
The switch stays live during controller writes and holds the latest intent;
the controller sends it after the write in flight settles, only if it differs.
Only an owned power request shows Turning on… or Turning off… in the header;
confirmed Off has no status phrase. Power failures sit under the header and name
the failed request. Rows stay Blocked with that phrase until power is confirmed.
The On overview uses plain
connected/saved device rows. Names and status remain readable while actions are
unavailable. Rows show name/status, equal-width compact Direct Connect/Disconnect,
and a floating row `⋮` for Trust/Remove trust and Forget device. Progressive verbs
and peer Blocked ink wait for the pending delay, while admission refuses peers
immediately. Trust stays in its menu until confirmation; Escape or an outside
press closes only the menu. Forget confirms inline with focused Quiet Cancel
and compact filled Forget, clear of the just-closed menu item's rectangle.
Failures take one name-column line, preserving the identity and pill positions.
Connected devices appear first; disconnected saved
devices share one Heading-style Saved devices disclosure and single-line rows
with 4px between them. Devices uses the Heading style with Quiet Pair device.
An empty current adapter shows No paired devices without a count or Saved section.
Do not repeat Saved under each name. Battery, blocked, pending, and unknown
status remains visible when relevant. Unsaved discovery entries retain inline
Pair. Pair device attaches to the devices heading and opens a navigator header
with Back and settings, no power switch. Nearby devices and a Quiet Refresh sit
above the 352px region. Searching… reserves its width and refuses another read;
no Stop command is drawn. Rows abut, use one roving list stop and a lone Pair
lane, and keep arrivals and reorders frozen under the pointer or an open prompt.
Bluetooth settings uses shared quiet terminal navigation.
This supersedes the right-aligned Pair/Advanced footer stack.
Pair device opens discovery rather than scanning on overview open;
pairing prompts and confirmations remain attached to their device. Secondary device
actions retain confirmed Forget/Trust. Bluetooth settings stays accessible in either view and
releases owned work before the existing external Bluetooth handoff.
Bluetooth's asking row uses PopupCredentialPrompt's PIN, passkey, confirm-code
and display variants. The PIN remains read-only after a response, selects after
authentication failure and answers only an explicitly authorized matching retry.
A passkey clears and departs on commit. Prompt departures keep inert space under
the pointer; validation room and the command pair are revealed within the list.
Back cancels a pending pair, with no separate pending Cancel row. Outcome copy
comes from the correlated error code, phase and codeSent flag, not backend prose.
Connected device rows put BatteryIcon after Connected on the Quiet status line,
not a percentage beside the name. Its 19.5 by 13.5 box scales the case to 9px
high, with its bottom on the text baseline; case and fill share secondary ink.
The percentage lives in the row's accessible description. BatteryIcon.fontScale
defaults to 1, preserving existing bar/font callers, and device rows opt into
0.75. Fractional artwork centering keeps that small case on the baseline.

Tailscale uses PopupHeader with status/dot and the client switch's ink on the edge.
Account is a filled selector in the main body; Exit node is a labelled filled
field beside its routing switch. Connection details uses PopupDisclosure and
holds selectable tailnet/addresses without Copy. Local network access is a
labelled switch shown only with an exit node. Preferences reveals DNS and
subnet-route switches, never the account selector. Selector lists use the existing
floating host, not nested expanding sections; checked state follows backend readback.
Opening selectors and copying remain available during unrelated operations. Setup
and authentication remain external, and the separate vpn-picker is untouched.

Harmony owns desktop services, menu state, Custom artwork and bar metrics.
Disclosure state resets when a menu opens; selection checkmarks follow service
state. Native power-profile selection is optimistic in Quickshell 0.3.1, not
independently confirmed. Bluetooth header status uses secondary text, and muted bar audio
uses dark artwork on a light background. Bar metrics remain independent of
popup tokens.

Bluetooth off/blocked and VPN off use slashes, not dimming. Unknown VPN status
remains distinct from off. Battery percentage aligns by visible glyph ink.
Ordinary bar silhouettes target 14px visible height (±1px at the tested scale),
with ink centered within 0.75px of their native artwork roots. Preserve the
approved Custom battery at its original 12px height; center it without stretching.
The Custom battery's upright terminal plug badge appears only when data is available and the
separate kernel snapshot confirms hold: an online, non-discharging external supply
and all present system batteries explicitly `Not charging`. Native external-power
state must agree, with `PendingCharge` or `FullyCharged` (UPower promotes hold near
full). This state mapping applies in both icon profiles and headers. Generic AC connection or
native full alone is not a hold signal. Custom keeps its normal outline and actual
level fill, replacing the terminal with a purpose-drawn 5×9px plug at x20–25, y4.5–13.5: solid body,
two upright prongs and a short downward cable. The reference Waybar profile keeps
its established hold glyph; other states keep its level glyphs. `PlugIcon.qml`
is retained as unused legacy artwork, with no production or fixture references.
Kernel full, discharging, charging, unknown, and failed reads
never imply hold. Native charging/discharging/unknown veto a stale kernel hold.
Charging retains the level fill and overlays the terminal with a compact angular
7.5×8.5px bolt at x18.5–26, y4.75–13.25. Only its left shoulder overlaps the
original rounded 18×12px body (x2–20, y3–15), by 1.5px.
Artwork follows the user-approved screenshot in [Android Police, May 5, 2025](https://www.androidpolice.com/android-new-battery-icon-up-close-look/),
an Android 16 Material 3 Expressive preview, not a verified Android 17 or AOSP path.
A shared 0.6px inverted alpha-mask halo removes underlying ink around either badge;
charging bolt and hold plug are mutually exclusive; the battery's charging bolt
and hold plug stay neutral; the bar's attention marks are red (rule 10).
The attention red (#F07083 by default, the palette's `attention` role) is the
bar's attention hue. It marks only something Harmony knows needs you: a live
recording, an app's declared attention on the tray module, missed notifications
on the Controls glyph and bell. The urgent workspace's
outline stays amber, the one other hue that says something needs you.
The original outline geometry stays intact outside that halo.
All states reserve the same 26px canvas. Percentage stays beside the icon.
The 26×18px slot, 38px center pitch, 6px canvas-to-label spacing, and 8px
percentage-to-dot ink gap stay fixed. Hold's terminal badge ends at x25, leaving
the measured 8px badge-to-`100%` ink gap. Its restored battery body starts at x2,
so speaker-to-battery ink gaps are 18/24/27px at full/low/zero volume.
Unknown state preserves
the battery outline with a curve-rendered vector question mark; it never switches to a glyph.
Wi-Fi retains its outer bands, with a pointed lowest wave and no detached dot.
Draw Bluetooth and VPN at their intended size rather than shrinking thin strokes
with fractional transforms. Custom eye has a transparent iris around a solid pupil.
DND uses the same crescent silhouette in both known states, with no slash.
VPN uses an outlined shield with an open interior and no connected checkmark.
VPN off and the optional slashed eye subtract a supersampled alpha halo for
1px clearance around a 1.5px slash, so all backgrounds show through.
Idle inhibition and DND retain their active inverse tiles.
The default inactive eye is a closed lid; `inactiveStyle: "slashed"` restores
the crossed-out eye artwork. Status shapes, known/unknown readings, inverse
backgrounds and foreground colors stay within fixed slots. Known On/Off and mute
states blend their inverse fill and foreground together; selected checkmarks fade.
Logical state, text, error indicators, and icon silhouettes update immediately.
Headers share the artwork at their existing size.
Header artwork exposes a separate `headerOpticalBounds` family union. Shared
`PopupHeader` aligns its right edge using the measured 13px normal hold-plug
reference, retaining title anchors (60px for reviewed titles, 52px for Session),
artwork scale and header height. Both profiles use fixed unions across service
states: low-volume waves, disconnected runes and unknown marks leave more space.
Battery's charging bolt determines its union, so its narrower normal hold plug
now has extra clearance. These are paint-only header metrics, not bar/OSD offsets.
Audio's microphone title and subtitle start 5px earlier (55px), with the logical
slot-to-text spacing and optical gap both reduced by 5px. This preserves the
family-aligned artwork's left position while giving normal microphone ink
13–14px clearance and muted ink 8–9px. Both states keep the same artwork origin;
speaker alignment is independent. Lightweight Custom input-header paint lifts
0.5 native artwork units (1.25px at its 40px fit) in both mute states. Its fixed
union center moves from 23.406px to 22.156px in the 44px header. This local optical
adjustment leaves the title/subtitle anchors and horizontal ink gaps intact;
heavy and reference-profile artwork retain their placement.
The bounds include both mute states and all connectivity states; text-only headers
retain their existing families. See the central decision
`20261006-align-header-icons-by-fixed-family-bounds.md`.
Workspace selection retains its configurable default 80ms fade and disclosure
interiors their 180ms InOutCubic height/opacity expansion. The unused legacy `TrayButton`
retains its 200ms reveal; production tray icons live in TrayStrip and the legacy
Controls grid, retained behind `panel.studyLayout: false` until 0.6c.
Bluetooth off/blocked uses a 1.5px 45° slash with about 1px of
transparent clearance cut into the rune on each side, never a background-colored mask.
Muted audio uses a centered square backdrop sized to
`Math.min(button.width, button.height)`, normally 28×28px. It stays inside the
click area without clipping or overlapping adjacent backgrounds.
Lightweight Custom microphone paint moves up 0.5px in the bar, centering normal and
muted ink at y=19 in the 38px surface alongside every speaker wave state.
Its canvas, inverse tile, hit area, and center pitch stay fixed. Header placement
uses the independent local correction above; shared microphone artwork is unchanged.
Heavy microphone artwork is already centered and does not take that correction.
OSD applies its own 0.4px Custom microphone lift before content scaling, shared by
normal and muted states; synthetic native-size ink bounds showed both 0.5px low.
Heavy charging/hold retains the approved open terminal cutout, original badges
and continuous level fill. The lower 2px rail ends at x20 instead of the study's
x18. Hold's upper rail ends at x19 for 1px clearance before the plug prong;
charging's upper rail stays at x20. All states reserve 26×18px. No background-colored
knockout or corner setting changes the artwork.
The heavy family uses filled curve-rendered paths with transparent counters,
continuous battery level and the same observation gates. Unknown/error punctuation
also becomes vector artwork. The root-owned settings binding targets Harmony's
service-free `assets/icons/IconStyle.qml`, independent of shared corner/palette
settings. Dots, text, application tray icons and ancillary artwork remain unchanged.
Unknown `?` glyphs in the lightweight family are centered without normalizing their height. Rendering tests
check ink bounds, centers and clipping; perceived weight still needs desktop review.

## Motion

Use 100ms entrance and exit fades for native popovers, with 4px of vertical
paint-only travel from/toward the bar. Children inherit the parent's direction.
Keep input geometry stationary; no bouncing; text never scales; artwork scales
only inside a silhouette morph. Use short color fades for
button pointer feedback. Opening and closing should feel responsive, not staged. Reverse interrupted transitions from
their current value. Choice dropdowns reveal down from the source button edge,
or up when bottom-constrained, over 100ms without scaling text. Their width matches
the source button, clamped to available host clearance. Other dropdowns retain
their entrance fade when opened by the pointer; opened from the keyboard they
appear on the next frame. Dropdowns close immediately to restore focus
and cancel interaction without delay.

Switching modules in an already-mapped host replays its incoming entrance without
remapping or waiting for another keyboard handshake. Network/Bluetooth task keys
drive shared `ContentEntrance` paint through `PanelPopupFrame`, suppressed during
the native entrance. Inline authentication/confirmation, Session confirmation,
Reminder confirmation/custom input, and Calendar month/agenda navigation reuse
the separate 120ms content token (OutCubic). Replacements take effect immediately and restart incoming
paint in place. Views with Back may set contentTransitionDirection to deeper or
back before updating their task key: opacity and 4px horizontal travel run over
100ms OutCubic, mirrored with layout direction. The frame translates incoming
content, including its header, without changing layout. Reduced motion settles
opacity to 1 and travel to 0. Replacements retain the existing 120ms opacity-only
paint; no outgoing content or secrets are retained. Ordinary observation updates
do not replay task motion. Disclosures retain their separate 180ms InOutCubic reversible
height/opacity behavior.

Tray submenu navigation replaces entries immediately, then fades incoming rows
over 100ms with 4px horizontal travel (right on entry, left on Back). Empty remote
submenus wait for rows before starting. Only clipped list content translates;
the viewport, header, scrollbar and input mask stay stationary. No outgoing
delegates or remote entries are retained for motion. New navigation replaces an
in-flight transition; source changes, dismissal and animation opt-out settle it.

Focus, disabled state, status readings, errors, and text changes remain immediate.
Popup keyboard focus uses the neutral 2px PopupFocusRing with a 2px gap, inset
1px for clipped/abutting lists. Existing focus fills remain independent. Switch
rings follow the track, not the full target; Wireless fields ring on activeFocus
for pointer focus too. Calendar's today border and bar urgent outlines retain
their state meanings; neither is repurposed as a focus ring.
A two-state control you flip shows your request at once and carries no waiting mark.
Commands keep confirmed state while pending, refuse repeat activation without
dimming, and show their progressive verb after `t.pendingDelay` inside its
reserved width. Priority has its own paint; Direct and Quiet stay neutral.
Compact command text uses the Quiet size (13px). Existing workspace, tray, and disclosure motion stays
independent. Native dismissal releases keyboard focus, input masks, and menu
ownership before its visual fade finishes. Components expose an animation opt-out.

`PanelStyle.js` owns the numeric motion tokens: native/dropdown/submenu 100ms,
travel 4px, incoming content 120ms, disclosure 180ms, state 120ms, hover/release
80ms, press 40ms and released-gesture settle 180ms. The protected OSD silhouette
morph remains 240ms; Voxtype keeps synchronized standalone copies for its 140ms
phase shift and dot loop (300ms each way, 120ms stagger).
These use OutCubic, except disclosures use InOutCubic and the existing configurable workspace color fade keeps
Linear easing (workspace sliding uses OutCubic). Shell and surface
`animationsEnabled` properties propagate through loaded menus and controls;
disabling motion settles in-flight values synchronously without dispatching actions.
Pointer amounts animate independently of palette colors, so live palette edits
apply immediately, including during a transition. No motion settings schema is added.

Presence and holds are separate tokens: `pendingDelay` 200ms, `tooltipDelay`
750ms and `scrollIndicatorHold` 450ms. The motion opt-out never shortens them.
`tests/test_motion_literals.py` checks top-level panel QML duration literals,
with exact file/text exceptions for the legacy tray fixture and the protected
OSD's 1200ms hold. It checks neither
easing curves nor non-motion timers.

Session and Reminder have no QML surface fade. Their host namespaces select the
compositor's fade, or `harmony-session-static` and `harmony-reminder-static` for
the process-local opt-out. Only the host is recreated, preserving the frame,
menu state and input masks. Layer-shell namespaces cannot change after connection.
[native-v0.3.1: /usr/lib/qt6/qml/Quickshell/Wayland/_WlrLayerShell/quickshell-wayland-layershell.qmltypes:58-63; src/wayland/wlr_layershell/wlr_layershell.hpp:104-108, read, not run; V2, compositor dim fade not checked live]
Capture alone retains its 100ms QML entrance after the first mapped frame and no
exit fade. All three keep stationary geometry, without popover travel or shader
capture, and request immediate unmapping on dismissal or action handoff.
Capture's 120ms handoff and mapped-surface check are action-safety timing, not
animation. Its native ElapsedTimer measures the minimum grace; an early QML
Timer wakeup rearms only the remaining duration before dispatch. QML Timer uses
the animation clock, which is not a minimum elapsed-time guarantee in the tested
offscreen vsync configuration.
[native-v0.3.1: /usr/lib/qt6/qml/Quickshell/quickshell-core.qmltypes:508-521; src/core/elapsedtimer.hpp:12-44; Qt 6.12 src/qmlmeta/types/qqmltimer.cpp:247-257,299-316 and src/quick/scenegraph/qsgcontext.cpp:154-181, read and run offscreen, C4.8-investigation/RESULTS.md; live Wayland handoff remains owner verification]
A pending entrance cannot revive a closed surface.

Calendar's pointer selection blends its chip on the 120ms state token only in
date-only mode. In events mode the chip swaps immediately and the agenda fades
on the content token; month navigation fades grid and agenda together by default.
`appearance.calendarMonthFadeTogether: false` keeps the agenda opaque during month
changes for comparison. The setting applies live and settles current motion.
Keyboard selection and autorepeat never
fade, and data arrivals never replay an entrance. Known inverse state and existing
selection marks retain their 120ms visual feedback. Partial tray checks stay
immediate. Slider pointer colors animate,
but slider values, thumb positions, readouts, text, and status artwork do not.
Functional scroll momentum remains independent; popups use one shared indicator
with a 450ms hold (`t.scrollHold`), hiding at once without a fade.
Reminder's duration picker uses the shared choice row-height token, showing
exactly its rows with no cap or peek. Its clipped ListView carries no edge fade
and reveals keyboard rows with `ListView.Contain`, without an inset.
When FloatingDropdown clamps it to its host,
PopupScrollIndicator shows while scrolling.

Capture has no mode dropdown. Its four roving peers use the OSD command tokens,
with a fixed-width main strip reserving the widest phrase in the system font.
Status and scaled PopupSwitch drafts grow upward; the main row stays anchored in
stage slot 1. Fresh opens reset audio Off; failure reopens keep both draft values.
Record reads confirmed state: live is an attention-red disc, unknown is blocked,
and a pending stop replaces the disc with static foreground dots after 200ms.
The cache changes only on commit. Handoff refusal and controller rejection reopen
with a fragment; helper stderr remains log-only. The existing monotonic 120ms
guard and mapped-window refusal are unchanged.

Reminder uses CompactPopupTitle with PopupOverflow for Clear all reminders,
PopupSelector in draft mode, and a leading Priority Set reminder paired with
trailing Quiet Show reminders. Only the create command uses delayed pending
paint and reserved “Setting…” width. Custom focuses its labelled minutes field;
validation sits below that field. Label gaps use attached spacing, peers use
related spacing, and form groups use group spacing. Clear all replaces the form
while retaining its input height; the filled verb clears the just-closed menu
item's bounds. Quiet Cancel receives focus, PopupFocusGroup lets arrows switch
the pair and Tab walk both, and Escape returns to More actions. The surface's
input mask includes both the selector and the overflow.

## Feedback and fallbacks

Native OSD is a passive pill with a corner radius of half its height, based on 300×44 logical pixels at 2× display scale,
using `PopupStyle.osdSurface` with live popup RGB darkened by `1.18`
(default `#1c1917`, no base lift) and independent 75% alpha matching
`dmenu/PickerStyle.qml`, with the launcher's 1px, 10%-opacity edge and no shadow,
or title. Use an icon and a continuous level
track without a numeric reading. Custom messages replace the track with text,
never invent a level. Confirmed media events use the same text strip with
outline play, pause, stop, next or previous artwork, never the audio mute morph.
The router confirms playback state or a changed track tuple after the action;
unreadable or unsettled metadata stays quiet. Its reading is `Artist - Title`,
either field alone, or the player name when neither is present, with whitespace
and controls collapsed and a 160 UTF-16-unit cap that never splits a character.
Text stays plain and elides
right without widening the strip. There is no passive media observer.
OSD remains pill-shaped independently of `appearance.roundedCorners`.
Confirmed audio mute collapses the strip to a 70×51.92px reference pill, with
1.3× artwork. Same-kind mute changes while visible morph reversibly over 240ms
with InOutCubic easing; the track contracts and fades while artwork moves to center.
Zero volume alone retains the strip. Fresh muted shows start immediately from the
current snapshot's retained level, as do muted kind changes while visible.
Both empty and fade the track
while contracting to the pill and enlarging the centered artwork. This is visual
interpolation only: the snapshot and mute artwork remain muted throughout.
Repeated muted readings while visible do not replay the morph. Missing levels
and the shell animation opt-out take the final shape immediately. Fresh unmuted
shows expand immediately from the pill only when the last displayed presentation
target was muted and of the same audio kind. Otherwise they use the ordinary strip;
visible same-kind unmute reverses the current morph. The persistent per-screen
view retains only the last displayed kind and mute target across hides. Hidden
snapshot updates do not overwrite that visual memory; kind changes cannot inherit
it. This is not device-state history, has no freshness timeout, and never changes
the current confirmed snapshot or artwork. Expansion restores the current level
proportionally with the morph, without a hold. Both directions use the same 240ms
InOutCubic curve, with gentle early motion rather than a pause. Animation opt-out
settles the final shape immediately.
The transparent native host reserves the largest width and height plus 24px on
every side, throughout the morph; only painted geometry changes. Both shapes
retain the same screen-relative center.
`osdBorderWidth = 1` enables its outline; `PopupStyle.osdEdge` retains live popup
edge RGB with independent `launcherEdgeOpacity = 0.10`. Surface opacity, artwork, and level-track geometry
remain unchanged. OSD's pill radius stays independent of `popupCornerScale`.
Match the actual `qs-dmenu` compositor fade: no translation, staged controls or
QML opacity animation. Hyprland's inherited `fadeLayersIn`/`fadeLayersOut` use
speed 1.79/1.39 (179/139ms), `almostLinear` (0.5, 0.5, 0.75, 1).
The QML morph starts on logical presentation, concurrently with the independent
native entrance fade. InOutCubic avoids front-loading motion while visibility is
low; it does not wait for a mapped frame or compositor fade-completion signal.
Content stays fully painted; logical close unmaps immediately so the compositor
can fade its retained image. Its global animation opt-out applies. The shell's
local opt-out selects `harmony-osd-static` with `no_anim = true`; changing that
flag recreates the passive host because namespace is immutable after connection.
The bar uses Top normally and Bottom while its screen has fullscreen content
(or fullscreen placement is not yet known), with a fixed 38px native surface,
input region, and primary reservation. This keeps remapped bars under existing
fullscreen windows on Hyprland 0.56.2. One independent Overlay hosts all feedback per screen.
The active-window fallback ignores other ordinary workspaces during workspace
switches; only the current workspace or an active special workspace can use it.
Feedback is horizontally centered, with its center at 80% of the screen's logical
height in every bar/fullscreen mode. `OsdPlacement.js` owns the `centerY = 0.8`
token; placement clamps to an 8px edge inset, reduced when the screen is too small.
Never reveal a bar
for feedback. OSD hosts have no input, keyboard focus, grab or reservation and
unmap on logical close. One selected screen owns the live view; the compositor
owns any outgoing image, not a second QML view. Ordinary application-background
blur uses `ignore_alpha = 0`, without the superseded OSD-only xray trial.
Feedback never promotes the bar.
Audio displays show only what the server reports for an admitted external write:
the node's live volume while the ticket is pending, then the ticketed wpctl
readback as the final level. The native setter is never a source because it is
optimistic. Passive changes with no ticket stay quiet.

`components/PanelStyle.js` owns manual `osdSizeScale = 1.0`, reference display
scale `osdReferenceScale = 2.0` and `osdMaxSizeBoost = 1.25`. Each native host
multiplies manual sizing by `clamp(sqrt(referenceScale / devicePixelRatio), 1, maxSizeBoost)`
using its reactive `QsWindow.devicePixelRatio`. This is an intentional size
preference, not a Qt DPR correction. Lower display scales enlarge the strip by
at most 25%; 2× and higher retain the baseline. Set the maximum to 1 for fixed
logical sizing. Unknown/invalid DPR uses boost 1; missing screens remain unmapped.
The combined multiplier uniformly scales the 300×44 strip, 24.2px icons,
232.35×4.4px track, 13.2px padding/gaps and system-font primary message text.
Screenless views default to baseline sizing. No monitor names or dimensions enter sizing.
Text pixel sizes round to integers without a post-render transform. Native
dimensions and the presentation clip round up together, with fractional paint centered
inside that viewport. Historical `osdScale = 1.1`
height/content shaping remains independent, as do the fixed 38px bar host,
reservation and input region.

Busy state gates operations, not the whole interface. Navigation, Back, Details,
copying existing data, and local draft edits remain available during unrelated
work. Keep serialization and fresh-state guards on mutations. Entering a discovery
list must not depend on being able to start another scan; gate Refresh separately.

Returning from a submenu or collapsing content must preserve input modality.
Mouse navigation restores focus without keyboard-focus highlighting; Escape and
keyboard navigation retain a visible focus target. Never manufacture a Tab focus
reason for a pointer-driven return. Hover styling remains tied to pointer position.

Network's power switch binds controller-owned latest intent and stays live while
known. Requested power does not unlock dependent content. Its picker dispatches
choices during scans, and a second choice supersedes the first wait. Path-only
row identity survives becoming saved; a request, prompt or outcome holds its row
and position. The Wi-Fi field keeps a submitted draft read-only, selects it on
failure, and answers only the matching passphrase request of an explicit retry.
No credential enters a connect request. The picker uses PopupListRow options and
PopupCredentialPrompt, with Back in the navigator header and Refresh on the list
heading. Rows alone scroll within the shared 352 cap, with edge fades and a
shared indicator. Saved rows' floating menus open inline Forget confirmations;
Cancel takes focus and Forget blocks its peers while pending. Confirmed joins
return to the overview with Back's travel; Forget stays in the picker. Pointer
and open-layer freezes preserve positions and departed prompt space, while focus
follows path identity through reorders. NetworkIcon's default 0.75 outline input
is unchanged outside the picker, which compensates for its 0.943 glyph scale.
The overview offers compact Direct Disconnect beside the SSID,
reserving its widest label even while hidden. It settles by request and lease,
maps failure codes below the SSID, and guards confirmed regrouping against the
second pointer click. Initial focus never lands on Disconnect.

The Network identity header reads only the link monitor, without a count.
Wi-Fi comes first, with Heading typography and phase beside its switch, the track
ink on the content edge. Physical-link readings follow a divider. Unknown is
scoped by source: a restarting controller keeps monitor details; a mismatched
SSID uses the controller's subject and Details unknown. Unavailable controls
hide steadily across retries and leave Open Network settings. With native
controls disabled, that handoff remains without a failure line or Disconnect
lane. Handoff failures map the runner's start/exit kind below the header.

### Historical Network/Audio presentation record (superseded)

This older composition and paint description is retained for provenance only.
Use `DESIGN_LANGUAGE.md` for current headers, overflow, selection and corner roles.

Network opens a details-first overview with plain groups on one surface. Ethernet
attaches its Primary badge to the heading and exposes selectable IPv4
and negotiated link speed. Wi-Fi pairs its heading with targeted power, then shows
SSID in regular weight below semibold section headings, all at the existing primary text size, without a redundant Connected
line, above selectable IPv4, signal, frequency, and separate Tx/Rx link rates.
Both sections omit the Interface property; adapter identity remains in the picker
caption and targeting. Property labels stay secondary and values foreground at the
shared secondary text size. No nested cards or diagnostic disclosure.
Primary labels describe physical defaults, including family-specific labels when
IPv4 and IPv6 differ. They never claim verified Internet connectivity.
The first Wi-Fi inventory entry supplies details, power, and picker scope. Its
identity survives telemetry reorder while present; removal cancels owned work and
falls back to the first remaining adapter without scanning. Multi-adapter UI is
deferred, with no selector or global radio abstraction. Opening the overview and
observation updates never scan. Choose network replaces the overview and starts
discovery; Back cancels owned work and returns to details. Refresh only rescans in
the picker. Current and available entries appear once, transparent at rest with
local hover/focus, inline progress, errors, and credentials. Choose network is a
local quiet command with a 40px minimum target; Network settings is quiet terminal navigation.
Passwords attach beneath their initiating entry using request, lease, adapter, and
target identity. Reordering does not move credentials to another network; target
replacement cancels the prompt. Network settings clears secrets and releases owned work
before opening Impala. Saved-profile management, Forget, manual/hidden enrollment,
and a future Harmony settings tool stay outside this popover.
Power uses a standalone 32×18px switch in a 44px hit target, without visible
On/Off text or a resting button box. Both states keep the same light thumb; its
position and a stronger neutral track fill distinguish on from off. The heading
supplies visible scope and accessibility retains the full
adapter name and state. Unknown replaces the switch with `?`, never an off thumb.
Only keyboard focus fills the surrounding hit target.
Available networks join on explicit activation, including provisioned enterprise
profiles. New enterprise enrollment stays external. Keyboard focus uses neutral fill.
Command text and icons center together horizontally and vertically, including
wrapped labels. Device selectors retain leading text and trailing chevrons.
Network rows with secondary text keep leading alignment; their combined text
block centers vertically. Back retains leading alignment as a navigation cue.
Missing values say Unknown or No IPv4, never imply loss of Internet connectivity.
Off/disconnected targets suppress old connection details. Failed relevant reads
show Unknown, suppressing stale SSID and metrics rather than presenting current or
Last observed details. Unknown is not Off or Disconnected; successful readback
restores details without scanning or implying a new connection.
Harmony's root binds `appearance.roundedCorners` from the settings snapshot to
service-free `PopupStyle.roundedCorners`. Its live `cornerScale` gates the existing
`Style.popupCornerScale` (8px frame, 4px inner corners). The boolean defaults to
true; the local settings file selects true. OSD and launcher rounding are independent.
Switch/slider tracks, thumbs, and focus geometry use the independent square
`PopupStyle.continuousCornerScale` role, unaffected by container rounding.
Quiet hover/press brightens text and icons without a background; keyboard
focus adds a faint 3% foreground fill and bright text. Filled controls retain
their stronger focus treatment. Experimental blur is opt-in and
independent of radius. Icon contours and semantic
status/event dots are artwork, not corner-style targets. Existing square surfaces
stay square in either mode. Tray menus share only the
8px outer frame, including the legacy Controls dropdown, which follows its corner scale.
Legacy Controls tray icon tiles use the same 4px inner corners and live corner scale as
the other legacy tiles; 0 restores square corners. The modern tray lives only in
the bar module's compact OSD-material popover. Application menu rows keep
their existing geometry. Bar geometry and OSD sizing do not
consume these role tokens. Commands use `popupCommandHeight = 40` and
`popupCommandVerticalInset = 6`. Network and Audio use the relationship tokens
`spaceAttached`, `spaceRelated`, `spaceGroup` and `spaceDivided` for composition.
`popupTaskSpacing = 24` remains the notification list's source-group gap;
`popupSectionSpacing = 12` remains in WirelessControls and Tailscale.
Network's header scales its existing artwork 2.5× in a 48×44px slot, with the
fixed family union aligned optically beside the two-line title. Bar artwork stays
unchanged. The narrower task scope draws on GNOME's
[quick connection picker](https://help.gnome.org/gnome-help/quick-settings.html)
and the Windows Wi-Fi quick-setting flow. KDE deliberately exposes richer connection
inspection; minimal scope is Harmony's choice, not a universal desktop rule.
Spacing and measurements remain Harmony-specific. Network settings uses Impala rather than
adding a native settings surface in this pass.
Audio uses one flat surface: header with Mixer in its overflow, a request-mode
PopupSelector labelled "Output device" or "Input device", then the mute/volume
row. The label is attached at 4px; the row starts a new group at 16px.
Applications and Dictation use PopupDisclosure. Applications reveals unboxed
stream controls. Dictation is last, with label-above request fields in two groups,
Model/Language and Input/Output. Readings keep field geometry; pending values stay
held until confirmation. Restart peers refuse immediately, dim after the shared
pending delay, and remain focusable with the reason as accessible description.
One settings-only line sits outside the expanding body, visible while collapsed.
Presence is latched at opening; lost settings read Unknown in place, and lost worker
state keeps the disclosure with an unavailable line. Mute is named "Mute" with its pressed state and leading ink
on the content edge. It has no repeated input/output subheading or inner card.
With no devices the header says "Unavailable" once and dependent controls hide;
with devices but no usable default only the field says "None" or "Unknown".
Device, mute, stream and Mixer failures each sit beside their own subject and
clear only on their own next request; Mixer failure appears under the header
on the next opening. The bar retains its aggregate accessible error.
Microphone input level reserves no extra row height: its 2px line sits at y25
inside the 32px row, 2px below the thumb, sharing the track's x range. It draws
Quiet ink only after a known peak vector and jumps on each reading. The output
popup has no meter, and mute/unavailable/unknown hides it without moving controls.
Rounded sliders use the same 18×14px light pill thumb
and live neutral track colors as switches, with a 4px track and filled neutral
keyboard focus. Audio's main track and thumb blend to disabled ink on a mute
press, or when the existing OSD readback marks the key flip before observation;
other flips jump. The mute button's paint stays unchanged and its glyph swaps
immediately. Application thumbs keep their existing light ink. Native mute has
no confirmation, queue or deadline: popup and bar show the setter's echo, and
only a setter that leaves the value unchanged produces a failure line.
Disabled controls dim.
The selector's field retains the confirmed value while pending; its caret becomes
static dots after the pending delay. Its list's checkmark follows readback,
independently of hover and keyboard navigation, and choosing returns focus to
the field. Shared keys do not wrap and Space chooses on release.
System fonts also cover volume percentages. Each percentage sits in a column as
wide as "100%" and starts where its slider ends, so the slider's end stays put
as the value changes. This composition applies the same related-content
grouping principles, not a literal GNOME/KDE layout. Shared components encode
roles, not a requirement to add a card to every panel.
Calendar keeps its header, six-week grid, five-day agenda and footer composition,
with a navigator PopupHeader and Quiet PopupCommand footer. Events mode reserves
712px including the frame; the agenda yields height to wrapped status and keeps
the footer stationary. The header measures the widest rendered localized month
title, not the longest string, to keep wrapping stable across all twelve months.
Grid chips inset 4px, use radius 4 times corner scale, and keep today's outline as
an inner ring under selection. Agenda headings have no fill or inset; titles are
single-line Content and time lines are Quiet Dank Mono `hh:mm AP`, with a tooltip
for a cut title or time. Condition lines reserve at most two rows inside the region,
failures first. Sign-in precedes Offline in the header, and neither repeats on
day headings. Unknown keeps headings, claims no empty days and delays its first
heading's static waiting mark by 200ms. Refreshes sync by day and event identity,
preserving scroll and current row, and wait under the pointer's 16px freeze margin
unless they answer navigation. Handoff closing and account commands remain
pending C4.16b. Session retains its existing composition.
See the shared guide for reusable APIs and remaining legacy surfaces.

### Current feedback policy

The UI presents useful state, not a backend health report. This policy takes
precedence over older descriptions of generic error banners.

- Routine refreshes are quiet: no loading prose, dimming, or layout shifts.
  Retain last-known presentation where safe, without treating it as fresh state
  or allowing actions that require fresh data. Network observation failures are an
  explicit exception: show Unknown and suppress affected retained details.
- Hide unavailable optional features, such as an empty power-profile selector.
  Use a neutral placeholder for missing details. An existing unknown-state icon
  or placeholder does not need a second explanatory error banner.
- Failed explicit actions may need concise feedback beside the initiating
  control. Say what could not be done, or what the user can do next. Keep raw
  stderr, exit statuses, paths, and instructions to inspect logs out of the UI.
- Do not duplicate child-popover feedback in Control Center. Keep authentication,
  validation, and recovery prompts local to the affected action.
- Do not conceal meaningful uncertainty: unknown recording, lock, connectivity,
  or inhibition state must not look like confirmed success. Long-running explicit
  actions may show progress when it explains why interaction is blocked.
- Log failures with diagnostic context even when the UI uses a quiet fallback.

Decision: `~/Developer/memory/decisions/20260930-harmony-quiet-ui-fallbacks.md`.

Native power profiles are an accepted API-limited exception: Quickshell 0.3.1 has
no availability or write-result property. Do not add fake freshness/error states
or another observer to simulate guarantees it does not expose. See the native
power-profile decision and limitations in `README.md`.

## Session composition

Session is headerless and opaque, with 20px margins and a 320px column. Its
SessionActionRow wraps the ordinary Direct PopupCommand, retaining an opaque
neutral fill independently of shared button opacity. All five commands use
40px targets, 8px peer gaps, leading-aligned labels at x 36 and shared CustomIcon
outlines at inset 12. The full-width divider takes 16px on either side. Hover
and press brighten; keyboard focus uses PopupFocusRing, not an edge substitute.

The centred rest card is 297px tall. Its top edge stays fixed through a
confirmation or failure. The input region includes the current card, retained
rest card during confirmation, and text menu. The question wraps at 18px bold;
8px below it Cancel and the verb share equal neutral-filled 40px targets. Cancel
takes focus first, Escape restores the trigger, and there is no consequence
line. Clearance uses snapshots of all three triggers in scene coordinates; a
layout that overlaps them guards gestures for the platform double-click
interval, including across delayed scroll clamping and focus reveal.

PopupFocusGroup owns the rest column's wrapping Up/Down and Tab navigation.
Blocked commands remain enabled for focus but refuse activation. The pending
command keeps full paint, changes its label after `pendingDelay`, and dims its
peers only when that reason appears. Failure lines grow downward and clear on
dismissal and opening. A learned unsupported Sleep is omitted only on subsequent
openings, leaving a 249px rest card; inhibitor blocks never change presence.
Reason codes map through pure Session.js copy. Closed-surface and confirmed
failures become persistent news, never a reopened surface.

## Notification menu routing (Phase 0)

`harmony-menu notifications dismiss|dismiss-all|invoke|restore|history` and
`harmony-menu dnd toggle` always use native IPC; the HOME `notification-service`
marker chooses the separate service rather than the in-process owner. Arguments are validated
before user extensions; valid routes retain normal extension sourcing. Native
calls require `true` and exit 0, never retry or fall back, and fail with exit 2.
Both command routes use a 2s foreground timeout and 1s kill deadline. There is no
Mako fallback. These wrappers do not rewire bindings or synchronize DND sound.

## Live notification cards

The opt-in `notification-service` mode moves these hosts, their registry, history
and native controller together into `harmony-notifications`. The panel has only
an IPC status observer and history request; it neither hosts the cards nor handles
notification IPC in that mode. Service restart loses session memory; restarting
the panel does not change notification presentation or its hold budgets. Shell
placement/popup/capture facts cross through a leased scalar context. Capture
dispatch requires acknowledgment of the current suppression context.

NotificationCard is service-free paint and pointer handling. BandRegistry owns
the screen-local slots, freeze, admission and snapshot exits;
only the selected primary-panel host publishes drawn IDs and clock gates. It
preserves delegates across backend clock publications and observable updates.
The backend keeps notification/action authority; handlers resolve the current
entry by key at activation, never use an exit snapshot as authority.

The screen-sized host uses its implicit viewport for column placement and
admission, not its transient native backing size. Creating a zero-size backer
must not evict the cards whose admission makes that host visible.
The fine OSD frame is outside the card's tight content clip, so fractional-scale
antialiasing has transparent clearance without letting frozen content overflow.
Native hosts supply DPR and the resting card origin. `NotificationFrame` matches
the normal OSD's within-buffer pixel phase with at most half a device pixel of
paint translation, without changing the border color/opacity or card dimensions.
Paint and input move together; slide/swipe travel is not quantized, history holds
the correction during scroll, and detached exits retain their captured offset.
History's padded edge-fade texture has integral device-pixel bounds so it does
not resample the corrected edge a second time. Other popup frames are unchanged.
Notification layers match OSD alpha-aware blur (`ignore_alpha = 0`), while
`no_anim = true` leaves entry/exit motion owned by QML.
Live cards and history use an extra 12px right/top inset, separate from ordinary
window/popover edges (24px gaps by default, after the bar reservation vertically).

Each new notification, including a new member of a coalesced card, selects the
focused screen for the whole live stack. Drawn IDs do not veto that selection:
the old screen can publish them before the target registry processes an arrival.
Clock publications, member removal and focus changes alone do not move the stack.

At s=1 the column is 300 wide, cards have radius 22 and a 44-high first band.
Artwork uses a 20px box centred in the original 24.2px lane at x13.2, with its
centre aligned to the summary/dismiss header band, even when body content makes
the card taller. Wide images paint at the box's vertical centre. Glyph and vector
fallbacks use the same smaller envelope, including in history's empty state.
Reading edges remain x50.6 and right inset 17.05. Summary
uses the popup Content size (15px); body and count use Quiet (13px) in secondary
ink, and actions use the same Quiet size. Message text and actions use Qt's
application-default font, not the legacy shared font-family override.
These text sizes do not follow the
card's geometry boost; action targets derive their natural width from the label.
Blank or whitespace-only action labels create no button, row height or overflow
slot; default-click authority still comes from the original notification actions.
Quiet action feedback is a pill within the target, with equal horizontal text
padding and individually measured widths. The row overhangs by that padding
so its first label still meets the reading edge without an off-centre highlight.
The dismiss glyph is 16px within a 24px target and hover circle, neither boosted.
It is centred on the summary line, with its ink ending at the reading edge and
its original trailing lane still reserved. Critical
and timeout-zero cards show it at rest; timed cards show it under the freeze.
Body, rounded preview (at most 88 tall), jumping 4.4-high track and Quiet actions
share the reading edge. There is no app-name, timestamp or urgency paint.

Body text is capped at two lines until explicitly expanded. A truncated body
gets a 24px caret target at the reading edge, vertically centred on its second
preview line. It reserves 30px of body width, not a new row; its position is fixed
in both states. The full-width two-line measurement decides eligibility, so
reserving the caret cannot make an otherwise complete preview truncate itself.
Click/keyboard activation toggles the full body without invoking or dismissing
the notification. Hover does not expand it, and there is no full-message tooltip.
The same policy applies to live/history cards and read-only presentations.
Disclosure uses `m.disclosure` (180ms InOutCubic) for one shared reveal amount:
viewport height, extra-line opacity and caret rotation follow it. The first two
lines and header stay opaque. Collapse keeps the full text alive until the fade
finishes. Reversals retain their current amount; animation opt-out snaps, and exit
snapshots pin the current amount/height rather than completing the disclosure.
Live cards cap expanded body height to the host's remaining screen space and use
wheel/touchpad scrolling for overflow; mouse dragging remains a card swipe, not
body scrolling. History leaves the body unbounded inside its existing list view.

Owner exception, October 16, 2026: pointer freeze covers drawn notification
cards only, not gaps or an outside margin, while presses and open menus retain
their holds. It keeps card positions and allocated heights fixed, defers arrivals
and leaves inert gaps until the holds end. The input mask still contains cards
and gaps. Other lists keep their existing freeze rules.
Explicit caret expansion/collapse is an exception: its card resizes, following
cards and hit regions reflow, but arrivals and ordering remain held.
The hold lasts through animation, with hit regions/footer following every frame.
Pixel-phase alignment resumes after reflow stops rather than quantizing motion.

Arrival slides from the right edge at full opacity on m.newsEnter (200ms,
OutCubic). Timeout and default manual-dismiss snapshots slide right on m.newsExit
(200ms) from their captured position, without a fade. The live
`appearance.notificationDismissAnimation` setting can select the old m.enter
fade for manual dismissals; policy holds retain their fade. Exit cause and
mode are captured before removing the live slot, including transient entries.
A burst shares one entrance.
Input regions follow the sliding cards, including any simultaneous swipe offset.
Rerouted incumbents and restored/reloaded cards do not replay the slide. Layout,
progress and replacements jump. PointerMotion owns summary hover/press amounts
only when a default action exists; palette changes and animation opt-out do not
animate colors. A drag tracks 1:1, projects offset + 0.4s of velocity capped at
2500px/s, and commits rightward at half width. Cancellation returns on m.settle.
Capture hides the whole host, including exit paint, from selection until the
helper exits. Panel popups cover live cards without removing paint or input,
pausing holds or blocking arrivals. Their Overlay hosts sit above the news host's
Top layer while open; news returns to Overlay when they close. The host's layer
rule disables compositor motion, so card fades have
one owner; the cards themselves have no opacity layer.

## Summoned notification list

The list reuses NotificationCard anatomy. Its default-preserving hooks are
`trailingLaneWidth`, `trailingComponent` and `showDismiss`, with read-only action,
overflow and dismiss-control aliases for the list's keyboard policy.
`disclosureOnClick` defaults off; history opts into its separate
`disclosureRequested` signal for collapsed source bodies, without intercepting
explicit action or dismiss signals. Live cards
retain their original lane and dismiss rules. The list substitutes absolute time
at rest in the message's application-default font at unboosted 13px, including
the reserved time-lane measurements, and crossfades to the dismiss target on
hover; explicit keyboard navigation swaps it immediately. Startup focus alone
keeps the timestamp. Inactive windows drop hover/dismiss feedback and pointer
layout holds, including while an external screenshot tool owns focus.
The opening freezes the date reference and missed-mark identities.
Readonly entries have neither action authority nor a retained progress reading.

Sources use the sender's desktop-entry identity (without `.desktop`), falling
back to its application name. Display labels prefer the installed desktop entry's
name, looking up both desktop-entry and application-name IDs. Without metadata,
human sender names stay intact; recognizable reverse-DNS IDs shorten to their
final component (for example `com.slack.Slack` becomes `Slack`). The same label
appears in clear confirmation; grouping and clear scope retain the original
identity. Source headings show a disclosure, name, count
and scoped Clear. Groups sort by their newest entry; cards within each sort
newest first. Each opening starts collapsed, showing its newest card and up to
two stacked outlines. Expanding moves the older cards down from beneath the
fixed newest card; collapsing brings them back up underneath. Card position,
stack height and following groups move together over m.disclosure (180ms
InOutCubic), without fading cards. Reversals start at current progress; animation
opt-out snaps. Moving older cards cannot take input; collapsed cards are excluded
from input, pointer focus and keyboard navigation. Source headers remain available
for reversals, and arrivals wait for disclosure motion before regrouping.
Left/Right collapse/expand the focused source; Tab includes its disclosure and
Clear commands. Source Clear uses the existing confirmation surface and dismisses
only entries with that source identity, including live entries and same-source
arrivals before confirmation. Cancel returns to the source command if it survives.
`appearance.notificationGrouping: false` restores the flat list without changing
the notification backend, expiry retention, or live popup layout.
The source disclosure's target/hover is content-sized, capped before Clear.
Collapsed layers use opaque OSD material, 10·s steps and a 24% foreground edge
so the second layer does not disappear through translucent overlaps. Clicking
the collapsed card or exposed layers expands the source; explicit actions,
dismissal and swipes retain their original behavior. Enter on a collapsed card
expands the source instead of invoking its default action.

Clear all is a content-sized, right-aligned floating Quiet command with unboosted
13px text, 16px horizontal/4px vertical padding and the compact 32px minimum
target (not display-boosted), without a full-width stadium backing. Hover/press
fills its whole pill inside the unchanged fine border. The confirmation and empty
state use the card component with bell artwork. The empty pill fits its artwork,
label and normal card insets, centres in the history column, and caps at the
available width. Its input bounds follow that compact pill, not the empty column.
Confirmation uses compact Quiet
Cancel and Direct Clear commands (32px targets, 28px pill paint, 13px text), each
sized to its own label rather than equalized across tiers, with feedback contained
inside its target. The row follows the actual question/body
by 4·s, with 8·s below it, not a reserved empty consequence row. Confirmation keeps
the old entries/footer input region and checks actual verb/trigger rectangles for
clearance, shifting the row left before falling back below the old trigger.
Cancel takes focus first. Its content replacement uses m.content, and list entrances
share m.enter except for previously drawn live cards, which stay fully painted.
The scroll layer alone fades by 16·s. The sibling indicator and the three
non-scrolling forms never inherit that alpha ramp. Closing has no retained paint.

Keyboard gesture menus return to their originating entry after popup restoration
and thaw/model reconciliation. One owned zero-delay timer carries the entry
identity and navigation revision. Later input, a removed entry, unrelated focus,
confirmation and close/reopen invalidate it; close also stops pending thaw.
Ordinary model updates retain focus on surviving cards and action controls.
Pointer presses are observed passively above the list's child controls so a
button accepting the event cannot leave keyboard modality behind. A press clears
keyboard feedback and the focused control's native focus reason without moving
the keyboard navigation anchor or activating it. Keyboard-only dismiss targets
remain painted through release dispatch, with arrivals held during the press;
one owned zero-delay timer releases that target afterward and stops on close.
Keyboard navigation restores keyboard feedback normally. This is local to history.

## Stable bar envelopes

Status circles use 5px diameter and 2px aligned edge gaps in a 12×12px paint grid
with 1px padding inside the original fixed 14×14px canvas, retaining its center.
One is centered; two form a vertical pair; three form an upward triangle
with recording above DND and Keep awake. The geometry helper supports four in a
2×2 square, without adding a fourth service. Circles remain round in both corner
and icon-weight modes. Confirmed states have opaque fills; unknown after a
confirmed recording draws a transparent centre with a 1.5px attention border
inside the same 5px footprint. Each uses the same shadow-only copy as bar
icons and clock, behind its unlayered paint. Antialiased edges still blend
with their background. The canvas occupies existing right padding, nominally 7px
from the default screen edge, preserving the original center at screen width minus
14px. The single-dot fill ends 11.5px from that edge; the three-dot fill ends 8px away.
The historical 4px stripe reservation still determines module and workspace
positions. Historical dot clearance measurements below describe that older stripe;
the current three-dot cluster has 4px from `100%` ink and 8px to the screen edge.
Collision handling can shift the canvas right: hiding the battery or placing
Controls or microphone last puts its center 12px from the edge in the fixture.
The battery-error fixture retains the 14px center inset. The 2px minimum canvas
margin permits a 9px center inset if trailing content requires it.
The recording target still begins 2px after actual percentage ink and spans 38px
vertically through the right edge. Passive circles have no separate input handlers.
The unknown ring's name is "Recording status unknown", with "Opens Capture" as
its description. Activation requests Screenshot on the bar's own screen through
the existing capture admission gate; busy or launch-pending requests do not open.
Confirmed recording still stops, while confirmed idle or an absent controller
does nothing. Activation keys use ModuleButton's autorepeat refusal.

Current trial places the 和 Controls button first in the right-aligned system
icon group, before network, with **38px fixed center-to-center pitch** from
`PanelStyle.barIconCenterPitch` (the previous 22px gap plus typical 16px ink).
`PanelInstance` opts only its right-hand modules into `BarIconSlot.centerPitch`.
Ordinary buttons are 38px wide. Centers use the fixed maximum-state optical
silhouette, not current-state ink. Battery uses the center of its 26px artwork
canvas explicitly, with percentage attached after it; its 78px group is not centered
as a whole. The longest `100%` label remains reserved. If battery is reordered
before another module, its attached text adds 40px to that next center interval.
The speaker body and mute backgrounds never move with volume; mute tiles stay 28px.
The clock remains independently screen-centered and hides on collisions;
Controls stays available. Controls owns
the application tray: a seven-column grid at normal content width, 40px-high targets,
20px images, 8px gaps, and no hover tooltips. A quiet 1px divider, inset 12px,
has 12px of space above and below. Empty grids and their dividers take no space. Application
menus use the existing item-only dropdown and native mask hooks, preserving the
Control Center surface. Workspace geometry is independent.

### Center-pitch trial measurements and rollback

Historical standalone-plug measurements before the terminal-badge revision,
Custom/Ethernet/hold/100%, DPR 1:

| Measurement | Previous optical 22px | Center-pitch trial |
| --- | ---: | ---: |
| Controls → network anchor pitch | 38.5 | 38 |
| Network → microphone anchor pitch | 37.5 | 38 |
| Microphone → speaker anchor pitch | 38 | 38 |
| Speaker → battery artwork anchor pitch | 42 | 38 |
| Speaker → plug ink gap, full / low / zero | 23 / 29 / 32 | 19 / 25 / 28 |
| Plug → `100%` ink gap | 10 | 10 |
| `100%` → status dot ink gap | 8 | 8 |
| Status dot → screen edge | 12 | 12 |

At 800px width, stable centers are 576, 614, 652, 690, 728px. Actual full-state
raster ink centers are 576.5, 614.5, 652, 690, 728px. Low/zero speaker ink centers
shift as waves disappear; its stable anchor does not. The row shrinks 4px
(234 → 230px). Perceived balance still requires desktop review.

Rollback: set `PanelInstance`'s `systemButtons.centerPitch` to `0`. The existing
`BarIconSlot` optical-padding path and `PanelStyle.barIconGap = 22` are retained;
the production fixture verifies 45/39/36/40/81px widths and 22px optical
gaps. Controls now reserves 23px for either outline, so its rollback width is 45px
instead of the former glyph's 38px. No percentage-gap reversal is needed. Other slot consumers
default to this original mode. The older 26px history below is archival.

### Previous optical-edge layout (rollback reference)

At the previous 22px gap, offscreen production-row raster measurements give
speaker-to-hold-plug gaps of 23px at full volume, 29px at 20%, and 32px at zero.
The fixed speaker optical reservation spans x3–21; the third wave reaches x20.625
(x20 with a 1.25px stroke). Its remaining 0.375px is raster allowance, not a spare
wave slot. The plug starts at x3 inside the battery envelope starting at x2.
Most extra low-volume whitespace is the absent second/third waves, not excess
padding. Keep this maximum-state reservation: tightening to current ink would move
the row as volume changes. Reducing these gaps materially requires a separate
artwork or spacing choice.

`ModuleButton` and service-free `AudioButtonView` use shared `BarIconSlot`.
Each content view declares read-only `layoutBounds` in native coordinates and may
declare smaller, fixed `opticalBounds` for its largest known-state silhouette.
The slot preserves the entire canvas reservation and compensates unused side
bearings in its padding, leaving 13px outside each optical bound. Both rectangles
are exposed in module coordinates. The root Row has zero spacing,
28px-high hit areas, and a 36px-high bar. No caller adjusts individual neighbors.

Envelopes retain the existing largest-state reservations, so state changes never
change module widths. Network reserves 18×16px
(Wi-Fi bands plus native glyphs); Bluetooth and VPN reserve 16×16px (native
glyphs plus vector/slash extents). These are bounded native glyph allowances,
not dynamically measured current-state ink or a uniform arbitrary cell.
Audio reserves a 16×16px microphone canvas (including its largest muted state)
and a 22×22px output canvas (including maximum waves).
The inverse background is separate from these icon bounds and may extend into
button padding. Audio button widths are 40px and 44px; the 28px inverse square
does not size either module. Battery reserves the Custom artwork's
left edge through the maximum `100%` text extent, including a fixed 4px internal
gap instead of a font-dependent space; label width and group width never follow
the current percentage.

The invariant is exactly **26px between fixed optical bounds**, set by shared
`PanelStyle.barIconGap`. This target retains the comfortable end of the previous
22–26px typical raster gaps, enlarging smaller gaps rather than compacting the row.
Optical widths are 15px tray, 16px controls, 17px network, 14px microphone,
18px speaker, and 14px Bluetooth/VPN. These are fixed across both profiles and
all states, including maximum waves and microphone mute. They do not replace
the larger canvas reservations above. Components without optical bounds use
their full envelope; third-party tray images keep their 12px canvas.

Narrower Ethernet, unmuted microphone, low-volume speaker and native/unknown
glyphs leave more whitespace. Equal current-state ink gaps would require moving
artwork or neighbors on state changes. Inverse backgrounds remain separate.
The right corner retains its 12px minimum screen inset and reserves at least
8px from trailing ink, including a possible 28px inverse tile if the battery is
hidden or modules are reordered. This clearance remains when all dots are hidden.

### Offline production-row measurements

`python3 -B -m unittest discover -s tests -p test_bar_spacing.py -v` extracts the
production Row, loader positioning and corner indicator into an offscreen host,
with synthetic services. No native panel backend or live service is used.
Custom profile, Ethernet, unmuted audio at full volume, confirmed hold and `100%`.
Qt 6.11.2, OpenGL RHI, DPR 1, Dank Mono, pixels with any RGB channel >32 on black:

| Gap (pixels) | Before | After |
| --- | ---: | ---: |
| Collapsed tray → controls | 22 | 26 |
| Controls → Ethernet | 23 | 28 |
| Ethernet → unmuted microphone | 25 | 29 |
| Microphone → full-volume speaker | 26 | 28 |
| Speaker → hold plug | 22 | 27 |
| Plug → `100%` | 11 | 8 |
| `100%` → status dot | 3 | 8 |
| Status dot → screen edge | 12 | 12 |

Module widths: 36/38/38/36/42/81 → 41/42/43/40/44/83px. The row grows 22px;
its right edge moves left 3px for corner clearance. Maximum canvas reservations
remain 16/18/18/16/22px; only the battery group shrinks internally by 4px after
rounding. Tests cover both profiles, volume/mute/connectivity/unknown states,
hidden/reordered modules, tray expansion, and trailing inverse tiles. Screenshots
are temporary test artifacts; compositor appearance still needs desktop review.
With the body fixed, speaker-to-plug whitespace increases to 33px at 20% volume
and 36px at zero; removing unused waves does not move either module.

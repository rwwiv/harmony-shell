# Shared panel controls

## Design authority

[Harmony design language](../harmony-panel/DESIGN_LANGUAGE.md) is the canonical
approved design guide. This document describes reusable APIs and explicitly
separates legacy defaults and superseded composition history. An available API
does not approve a new panel composition; networking studies remain proposals.

Service-free Qt Quick controls. Each Quickshell consumer needs a local directory
symlink, such as `harmony-panel/components -> ../components`. Keep the canonical
sources in the sibling directory and preserve both paths when packaging.
Import through the link within the consumer's configuration root. This generic
disclosure example is not the approved Battery composition (Battery has no Details):

```qml
import "components" as Shared
import "components/PanelStyle.js" as Style

Shared.PopupActionRow {
    id: detailsButton
    text: "Details"
    compact: true
    expanded: model.detailsExpanded
    disclosure: true
    onClicked: model.detailsExpanded = !model.detailsExpanded
}
Shared.ExpandingSection {
    width: parent.width
    expanded: model.detailsExpanded
    focusTarget: detailsButton
    Shared.PropertyList { width: parent.width; rows: model.details }
}
```

No global module installation, Quickshell imports, service objects, or commands
are required. Services and icon profiles belong to the consumer.
Quickshell's virtual configuration root rejects escaping `../components` imports,
even when that directory exists physically. Native Qt Quick Test uses physical
paths, so standalone tests can still use relative imports outside their test root.

## Labels

Keep command and navigation labels short and literal, without trailing ellipses
(`…` or `...`): Pair device, Network settings, Bluetooth settings, Choose network, Custom. Opening a picker,
confirmation, or external tool does not change this rule. Preserve confirmation
and ownership safeguards independently of wording. The `⋮` overflow icon is not
a label suffix, and input placeholders retain their own wording. Progressive
verbs (Scanning…, Pairing…) and the waiting mark are state, not labels, so this
rule does not apply to them ([design language](../harmony-panel/DESIGN_LANGUAGE.md)
rule 7 and M11).

## API

`PanelPopupFrame.outsideInnerLayers` exposes an open text menu, overflow or
selector as `{item, dismiss}` records, innermost first. Native hosts pair those
with their own window/region adapter. Dismissal uses the menu's existing close
and focus-return path, not a synthesized Escape or a parent-surface close.

`PanelStyle.js` exposes text jobs: `identitySize` 18, `contentSize` 15,
`quietSize` 13 and `groupHeadingSize` 13. `groupHeadingWeight` is 600;
`contentWeight` and `quietWeight` are 400 (Qt 6 numeric weights). Identity,
Heading and Content use `PopupStyle.foreground`; Quiet uses
`PopupStyle.secondary`. Legacy `headingSize` retains its popup-header meaning.
Heading, Content and Quiet differ pairwise in at least two of size, weight and
ink. Consumers adopt these jobs in their own migration commits.

Spacing relationships are `spaceAttached` 4, `spaceRelated` 8, `spaceGroup` 16
and `spaceDivided` 16 on each side of a divider. Unused legacy spacing and
session command-height aliases are removed; Session uses `popupCommandHeight`.
Existing consumer geometry stays unchanged.

First-build feedback uses `CompactPopupTitle` for quieter desktop identity headers
and `PopupOverflow` for existing external settings fallbacks. Essential controls
remain in the body. Accent emphasis defaults on but can be explicitly disabled.
Desktop rounded sliders keep the complete thumb within the track endpoints;
switch track/thumb paint is rounded independently of the 44px hit target.

`CompactPopupTitle` retains the title/header API with native artwork at a shared
2× scale in a 52px column, a 32px row, a 12px column-to-title gap and regular
18px title text. Header
text uses a fixed cap-height reference for vertical centering; mixed-height
trailing targets share a vertical center. `PopupOverflow` is a flat 32px `⋮`
target with `actions: [{text, action, enabled?, description?, objectName?}]`,
`popupHost`, `dropdownSurface`, `menuContent`, `closeDropdown()` and
`handleEscape()`. Its popup closes before invoking a handoff. Callers include its
surface in their host input mask and retain their own cancellation/lease cleanup.
Escape restores trigger focus without dispatching an action.

`PopupHeader.backControl` exposes the navigator's Back control for caller-owned
focus restoration; it is null outside a navigator header.
Headers add no horizontal padding inside the panel's content inset. Fixed-family
icon ink starts at the body's leading edge, with the optical gap measured from
ink to title, not from the transparent artwork canvas. Header trailing controls
overhang by their ink inset so visible ink meets the content edge. Unmigrated
inventory carets retain their 32px action lane; centered text/icon command groups
retain their independent layout.

`PopupCommand.leadingComponent` places optional artwork before the label;
`iconSpacing` defaults to 8px and controls its label gap. Centered commands
center the whole group, including both leading and trailing slots.

Flat `PopupCommand`, flat `PopupDetailCommand` and non-tonal
`PopupActionRow` have zero leading content padding. Filled roles and dropdown
choice rows retain their own internal padding. `PopupOverflow` supplies its
dropdown's 16px content inset at the surface, not by indenting each command.
`PanelPopupFrame` keeps equal content margins while allowing feedback on both sides
and scrollbar paint into the margin, clipped 2px inside the surface. Bluetooth
inventory keeps full content-width rows even when its scrollbar appears.
Quiet feedback reserves 12px around content independently of label padding.
Notification actions opt into balanced 12px padding and pill paint within their
targets; their row overhang preserves the first label's content-edge alignment.
The shared flat-command defaults remain unchanged.
`PanelStyle.js` owns `popupQuietFeedbackOutset = 12`,
`popupFeedbackClearance = 2` and `popupMenuIdentityLaneWidth = 24`.
Menus opting into `frameFeedbackGutter` retain a 16px content column inside wider
native ancestor bounds, so a padded command target extending into the margin
receives real pointer events. The frame supplies that geometry; viewport clipping
still bounds paint and input during scrolling. Tailscale's flat details disclosure
uses this role without proxying activation or moving its label.

### Reviewed popup roles

Network, Audio, Battery, Bluetooth, and Tailscale now use these service-free roles. New panel passes should reuse
them rather than copying Network's wrappers. Their composition stays panel-specific;
existing dense rows and unmigrated popovers keep their current APIs below.
Use related detailed, compact-status, and purpose-specific families, not a universal
Audio scaffold. Local actions stay with their subject; existing external handoffs
use top-right overflow in the approved desktop panels. `PopupNavigation` remains
available for independently approved navigation, not replacement settings footers.
Overflow menu commands retain 40px targets. Battery has no Details disclosure;
Session, Calendar and application-owned Tray keep their semantics without invented navigation.

| Role | API and behavior |
| --- | --- |
| `PopupNavigation` | Extends `PopupCommand`, preserving normal Button API (`text`, `clicked()`, `enabled`, `font`), `label`, `cornerScale`, and `animationsEnabled`. `separator: bool` defaults to `true`. Quiet terminal navigation with a tight inset divider, leading label, trailing chevron, and a 40px minimum hit target. Callers own handoff and cleanup. |
| `PopupCommand` | Button API, `secondaryText`, `horizontalAlignment`, `label`, `textColor`, `trailingComponent`, `disclosure`/`expanded`, `cornerScale`, `animationsEnabled`. Tiers `priority`, `direct`, `quiet`, defaulting to quiet when flat and direct otherwise; explicit tier owns paint and padding. Priority uses its own palette roles. Centered commands center the entire text/icon group with an 8px gap, not the label alone. Leading-aligned selectors and secondary-text rows keep an edge-aligned trailing item. Content centers vertically and grows for wrapping. Filled commands keep neutral keyboard focus at least 80% opaque; quiet commands brighten foreground on hover/press and add a faint 3% foreground keyboard fill. `pending` refuses pointer and activation keys without disabling or dimming, retaining resting paint; `inFlight` defaults to pending. After the pending delay, `pendingText` replaces the label inside its reserved width. Accessible description carries the verb or Pending from the press frame. Pointer colors use `PointerMotion`. |
| `PopupDetailCommand` | Extends `PopupCommand` for compact local actions. Quiet-sized 13px label with 10px horizontal padding, 32px minimum target and 28px paint, 14px pill corners gated by `roundedCorners`. Shares tiers, pending refusal and progressive-label reservation. Long labels grow the target rather than clipping. |

Command refusal covers presses beginning while pending; held gestures finish
normally, and only releases whose presses were refused are swallowed.
`refusesWhilePending` defaults to true and gates pointer/key refusal and pointer
feedback suppression. PopupSwitch sets it false: pending retains its own-change
travel latch, without blocking a second intent or adding Pending accessibility
text. Its thumb and track travel over 120ms OutCubic for an own press and failure
return; observations, unknown, disabled and reduced-motion changes jump. A caller
supplies the shown value and pending, never a self-toggle. The latch clears one
frame after pending settles; confirmed-only callers still jump on later readback.
| `PopupSection` | Control with caller-supplied `contentItem`. Owns one inset and a live surface tint independent of list opacity. Never owns services or actions. |
| `PopupSwitch` | `value` is caller-supplied `true`, `false`, or `null`, intent while pending, observed otherwise; `clicked()` only requests a change. Same thumb color/shape in both known states. Unknown shows `?`, disabled by default. Callers supply `Accessible.name` and operation gating. No On/Off text or resting hit-area fill. |
| `PopupTitle` | `PopupHeader` API with bounded content width and legacy title defaults. Approved desktop identity uses `CompactPopupTitle`. Native artwork stays in its own coordinate system. Consumers can adjust `iconSize` for artwork with different native padding. |
| `PopupTabBar` / `PopupTab` | Native TabBar/TabButton APIs for peer views. Tabs add `secondaryText`, `label`, `cornerScale`, and `animationsEnabled`. A neutral underline marks selection; only pointer interaction or keyboard focus fills the hit area. Plain labels/status center together. The caller owns stable identity, selection, overflow composition, and all domain effects. |

Shared geometry lives in `PanelStyle.js`, not each wrapper:

Consumers may bind `PopupStyle.roundedCorners` (default `true`) from their own
settings root. Its reactive `cornerScale` gates 8px outer surfaces. Approved
desktop larger controls use 6px corners and detail actions use pill paint;
legacy controls retain their 4px default. Harmony binds `appearance.roundedCorners`;
false squares gated containers without changing dimensions or input geometry.
Desktop switch/slider paint is rounded, independently of 44px switch targets.
The square `continuousCornerScale` and other slider appearances remain legacy
roles, not the desktop paint specification. Explicit `cornerScale` overrides remain available.
OSD and dmenu's `PickerStyle` retain independent silhouettes. Semantic dots and
icon/artwork contours are excluded. Quiet highlights
have crisp edges by default; optional blur is independent of corner radius.

- `popupCommandHeight = 40`, `popupCommandInset = 12`, `popupCommandVerticalInset = 6`.
- Compact details: `popupDetailTargetHeight = 32`, `popupDetailPaintHeight = 28`,
  `popupDetailRadius = 14`, `popupDetailInset = 10`, `popupDetailTextSize = 14`.
  `PopupCommand.minimumTargetHeight`, `paintVerticalInset` (-1 means automatic),
  and `paintRadius` provide opt-in geometry without changing ordinary commands.
- Capture uses `osdCommandSize = popupDetailTargetHeight * osdScale` (35.2),
  `osdCommandInset = (osdHeight - osdCommandSize) / 2` (4.4), and
  `osdCommandGlyphSize = 22 * osdScale` (24.2), all multiplied by its size boost.
  These opt-in tokens do not change tray, launcher or regular OSD geometry.
- Approved purpose-specific desktop roles: `popupPrimaryRadius = 6`,
  `popupDisclosureSpacing = 12`, `popupDeviceHeight = 44`,
  `sessionOuterInset = 20`; Session commands use `popupCommandHeight = 40`.
  These are opt-in; `popupInnerRadius = 4` remains the ordinary control default.
- `popupSectionInset = 12`, `popupSectionSpacing = 12`, `popupGroupSpacing = 16`.
  WirelessControls and Tailscale still use `popupSectionSpacing`.
- `popupTaskSpacing = 24` separates notification source groups. Network and Audio
  use the relationship spacing tokens above instead.
- `popupTabMinWidth = 96`, `popupTabIndicatorHeight = 2`. Use a single-row selector
  fallback when peers cannot fit, rather than wrapping or squeezing their labels.
- `popupCornerScale = 1`, `popupOuterRadius = 8`, `popupInnerRadius = 4`.
- Compact desktop header: regular wrapping 18px text, native artwork at 2× in a 52px column,
  32px row, no extra horizontal inset; fixed-family ink aligns to the body edge.
  Normal frame margins are equal 16px; Session uses equal 20px. A 32px trailing
  lane aligns overflow dots and leading-aligned carets. Bluetooth uses 16px from
  header to Devices/Pair summary, then an inset divider below that summary.
- Legacy `PopupTitle` defaults only: `popupTitleSize = 18`, artwork fit 50 within a 48×44 slot, 12px logical slot-to-text
  gap, 2px subtitle gap. `popupHeaderOpticalGap = 13` aligns fixed artwork family
  right edges to the existing text anchor. This is the measured normal battery
  hold-plug reference at native 1×, not the wider charging bolt.
- `popupSwitchTarget = 44`, shared `popupThumbWidth = 18` / `popupThumbHeight = 14`,
  `popupSliderTrackHeight = 4`. Thumbs retain horizontal 18×14px proportions;
  switch tracks remain 32×18px, with independent continuous-control corners.
- `popupTrackOffTint = 0.12`, `popupTrackOnTint = 0.30` feed
  `PopupStyle.controlTrackColor` for switches and rounded sliders.

Live colors remain in `PopupStyle`; geometry edits use the normal QML reload.
Harmony supplies validated, watched `appearance.popup` settings. Invalid input
retains the last valid snapshot and logs diagnostics; domain wrappers never add
literal colors or another theme parser. Stronger primary/secondary text and
resting fills are semantic defaults, not panel-specific overrides. Button hover
uses muted configured-accent tint; quiet text-only controls retain foreground
feedback. Overflow hover is circular without an extra cursor change.
`foreground`, `secondary`, `disabledText`, and `error` consume `palette.text`.
Quiet foreground/focus helpers derive from the live foreground. `accentEnabled`,
`activeBackground`, `activeForeground`, `modeBackground(active)` and
`modeForeground(active)` consume `palette.accent`; disabled accent defaults to
neutral inverse emphasis, not the inactive button fill. Neutral inverse ink derives
from the opaque surface RGB with its existing base lift removed. Accent defaults
to enabled; no shared control infers observed state from requests.
These tokens do not change bar/OSD metrics or unmigrated rows. Domain wrappers
retain labels and request wiring only. The host, controller, lease, confirmation,
and observed-state contracts are separate from these styling roles.
Disclosures report expanded state accessibly and through their chevron, not a
keyboard-focus fill. Pointer presses clear stale keyboard styling even when the
button already has focus, without adding a second action handler.

Peer-view navigation follows [Fluent's tablist guidance](https://fluent2.microsoft.design/components/web/react/core/tablist/usage)
and [GNOME's view switcher pattern](https://developer.gnome.org/hig/patterns/nav/view-switchers.html).
Tabs change the visible view, not connection state. Status remains visible across
tabs because full details cannot be compared simultaneously. The neutral underline,
two-line status, minimum width, and spacing values are Harmony choices, not HIG requirements.

`PopupCommand.flat: true` and non-tonal `PopupActionRow` use transparent resting
and disabled fills. Hover and press brighten the live foreground text/icons,
with no pointer background. Colors lighten the configured
foreground proportionally. Trailing artwork binds to the control's `textColor`.
Their keyboard background
alone is inset 6px horizontally and 4px vertically, capped to retain 2px around
content so wrapped labels and compact/icon controls stay enclosed. Rows also use
spare vertical space in minimum-height targets before reducing the paint inset.
Content padding, font, layout, and click targets remain unchanged. Keyboard focus
uses the same inset footprint with a faint 3% foreground fill and bright text;
checked commands retain their existing color. Navigation also excludes its divider
space. Filled controls retain their original bounds and palette. Expansion alone
does not paint the keyboard-focus fill.

Quiet keyboard-focus backgrounds use `QuietHighlight` with a flat,
crisp-edged fill by default, allocating no effect layer. `popupQuietFocusOpacity`
is 0.03, subtler than the former 5% hover fill. Keyboard feedback is immediate.
`PanelStyle.js` owns `popupQuietBlurEnabled = false`, `popupQuietBlurStrength = 1`
and `popupQuietBlurMax = 2`. The background-only `QtQuick.Effects.MultiEffect`
remains an experimental opt-in: set enabled to true to restore soft edges.
Strength is clamped to 0–1; maximum is capped to the existing paint inset so
automatic effect padding stays inside the original target and below navigation
divider space without clipping. Text, icons, filled controls and checked commands
stay crisp. When opted in, only keyboard focus allocates a layer; pointer takeover
removes it immediately, avoiding idle offscreen textures.
These source tokens use normal QML reload, not runtime settings JSON.

### Choice dropdown presentation

Audio devices, Battery power profiles, and other `PopupSelector` consumers share
these service-free types. The selector owns the closed field. Change dropdown presentation here,
not in each domain wrapper:

- `ChoiceDropdown`: `FloatingDropdown` API plus `cornerScale`, defaulting to the
  live shared setting. Owns `PopupSurface` background, 8px scaled corners and 8px
   vertical padding. Supply `list: PopupChoiceList { ... }`. Width matches the source
   button, clamped to host shadow clearance. A 100ms clipped reveal grows down from
   the source edge, or up when bottom-constrained, without scaling text. `surface`
   exposes the revealed frame for native input masks. Close releases focus immediately;
   animation opt-out settles synchronously. Other FloatingDropdown menus keep their fade.
- `PopupChoiceList`: ListView API (`model`, `delegate`, `currentIndex`, scrolling).
  `choiceCount` defaults to `count`; bind the owning inventory count for immediate
  geometry or when a ComboBox detaches its delegate model while closed. Owns clipping,
  stop-at-bounds, the sibling scroll indicator and the viewport cap: exactly its rows up
  to three, else three and a half (126px), so half of the next row peeks. A select draws
  no edge fade (design language rule 16), and a focused row is revealed with
  `ListView.Contain` and no inset. `keyboardMode`
  defaults false and clears on actual pointer motion, not stationary hit-testing.
  The caller sets it on keyboard navigation and opening. No activation handler or
  model adaptation is installed.
- `PopupEdgeFade`: nonvisual child of a Flickable with required `view`, `fadeSize`
  (16) and `enabled` (true). Its overflow and edge flags include origin and margins.
  `active` allocates a layer only for overflow under a non-software renderer;
  layer toggles are deferred until geometry notifications finish, avoiding
  deletion of an ancestor's texture listener during a child resize.
  `effectTarget` defaults to `view`; a padded ancestor can own that layer while
  `view` continues to supply scroll geometry (notification history uses this).
  `revealInset` is the active ramp size, otherwise zero. Nested clips fade
  independently. The frame keeps keyboard focus clear of its ramp, clamped at
  scroll ends. `ListEdgeFade` supplies the shared mask; the launcher retains 20.
  Indicators sit outside the faded layer, parented to the region's parent.
  Every existing panel scroll region adopts it except selects: `PopupChoiceList` peeks
  instead, and Tailscale's private selector lists draw no ramp until C4.3b moves them to
  `PopupSelector`. Bluetooth's indicator now shares the 450ms activity hold rather than
  staying always on.
  Column-hosted Bluetooth and tray viewports use plain Item wrappers sized from
  their viewports, so anchored sibling indicators do not enter Column layout.
- `PopupChoiceRow`: `PopupActionRow` API plus live `cornerScale`. A 36px grouped,
  non-focusable AbstractButton with elided plain text, full accessible name and a
    persistent configured selected tint and a right-side checkmark.
   Bind `selectionMarked` to the selected/observed value and `keyboardHighlighted`
    to the independent navigation target. Hover uses muted configured-accent fill
    (neutral when accent is disabled); keyboard focus retains an independent cue,
    including a foreground edge on the selected row, without changing selection.
   Checkable/checked accessibility remains intact. Supply width, label and optional accessible
  context; domain wrappers handle `clicked()`. ComboBox instead connects its native
  delegateModel, with no extra click handler.

`PanelStyle.popupChoiceRowHeight` (36) and `popupChoiceVisibleRows` (3.5) own the
geometry: up to three rows a list is exactly its rows, and past three it is 126px,
so half of the next row shows.
The components never access services, turn requests into selected state, dispatch
commands, or replace a caller's keyboard/focus policy. All three consumers share
selected fill and directional reveal; closed controls keep their existing geometry.

### Existing shared primitives

- `PopupFocusRing`: transparent Rectangle with `targetRadius`, `inset` (false)
  and `active` (parent's visualFocus by default). Outset geometry adds 4px on
  each side, leaving a 2px gap before the 2px neutral ring. Radius is target + 4;
  circles remain circles. Inset rings shrink by 1px per side, with radius floored
  at zero. Commands ring their paint; `ringInset` selects clipped menu geometry.
  Icon buttons inherit the circular command ring. Switches ring only their track;
  choice rows use inset rings. Calendar chips, rows and headings use outset rings
  in reserved feedback room, with the agenda clipped vertically by a padded host.
  Sliders retain
  their sliderFocus fill object independently. Wireless fields explicitly use
  activeFocus, so their ring also appears after pointer focus. Focus fills stay;
  this component replaces only legacy focus borders, not selection or urgent
  state outlines. No layout, activation or pointer ownership changes.

- `ContentEntrance.direction`: replace (default), deeper or back, sampled once
  on restart. Replace remains a 120ms opacity-only entrance. Depth transitions
  use 100ms OutCubic and offsetX of +4 or -4, mirrored with LayoutMirroring,
  settling at 0. PanelPopupFrame reads menu.contentTransitionDirection before
  its contentTransitionKey and applies offsetX to its incoming content Loader.
  Reduced motion settles immediately. Consumers set direction in their later
  view migrations; observations do not restart it.

- `PopupScrollIndicator`: attach as ScrollBar.vertical with required Flickable
  `view`; parent is view.parent, outside a future content fade. Caller owns x, y
  and height. Shared 8px width, 2px padding, 4px thumb, minimumSize 0.1. ContentY
  writes, hover and presses show full ink immediately while content overflows;
  450ms after last activity hides it immediately. No fade or motion opt-out hold
  shortening. Pressed thumb is foreground, otherwise secondary.

- `PopupFocusGroup`: attach to ordered `members` (Items), `axis` vertical,
  horizontal or grid, `columns`, `wrap` (false), and `onlyStop` (false). One peer
  at `currentIndex` is in the Tab chain by default; `tabWalk: true` keeps every
  peer in the Tab chain for view-replacement confirmations. `currentMember`
  exposes the current peer. Arrows and
  Home/End move focus without activation, passing keyboard focus reasons.
  Horizontal/grid directions honor effective LayoutMirroring and opt-in
  `layoutDirection` (LeftToRight by default); `navigationKey()` reports accepted
  navigation so a caller can leave quiet-focus mode. Grids never wrap
  and missing cells do nothing; two-member lists use every arrow. onlyStop walks
  peers with Tab/Shift+Tab instead of leaving. Invisible/disabled peers are
  skipped; callers keep Blocked peers enabled when they should remain focusable.
  `focusMember(index, reason)` preserves caller modality. Member key forwarding
  and Tab policy are restored when detached; existing forwarding is retained.

UtilityIcon, CustomIcon, GlyphIcon and AudioIcons.js are self-contained shared
primitives; panel names are compatibility wrappers. Shared QML/JS imports stay
inside components so panel and launcher symlinked URLs work equally. Utility
left/right use the shared round-cap outline paths or the selected font profile.
CustomIcon also owns the tray's layers and ring paths in the 16px box, at 1.5px
stroke. AudioIcons.utility maps layers/circle for all font profiles, with Font
Awesome borrowing Material Design's layers glyph from the same Nerd Font.
CustomIcon's `bell` uses the two i-bell paths from revisions.html in a 24px box;
geometry scales to the smaller requested dimension while its stroke stays 1.5px
absolute. Existing kinds retain their box and stroke-scaling contracts.

- `PopupHeader`: Control API (including inherited `font`), `title`, `subtitle`,
  `titleMonospace` (default false), optional `iconComponent`, read-only `loadedIcon`,
  and `titleLabel`/`subtitleLabel` aliases for accessibility and identification.
   By default an icon uses a 48px slot and uniform scaling into a 40px square, preserving
  its implicit aspect ratio with 4px breathing room on each side. Text starts after the slot
   plus a 4px gap. Titles wrap at word boundaries without clipping or a line limit.
   `status` aliases `subtitle`: it fits inline with `subtitleSpacing` 8 only when
   `titleFitText` (the title by default) plus the gap and status fit before the
   trailing cluster. Otherwise it wraps at the title-text edge on a second line.
   `navigation` is empty, back or sequence; signals are `backRequested`,
    `previousRequested`, `nextRequested`. Navigation names and descriptions come
    from the caller; `navigationAnimationsEnabled` (default true) propagates to both buttons.
    Their properties are `backName`, `previousName`, `nextName`, `previousDescription` and
   `nextDescription`; Back's tooltip stays Back. The title edge is 27 for Back,
   59 for previous/next, and the first glyph's ink meets the leading edge.
   `stateControlComponent` then `overflowComponent` form the trailing cluster,
   with 8px between targets. Its last control overhangs by `inkInsetEnd` so ink
   meets the content edge. `loadedStateControl`, `loadedOverflow` and
   `loadedTrailing` expose the loaded controls; `loadedTrailing` is the last
   present member. Legacy `trailingComponent` stays for Audio, Network and
   Bluetooth headers, preceding the named slots when combined with them.
   Header height accommodates text, artwork and control targets. Padding is zero.
   `iconSize`, `iconSlotSize`, `iconSlotHeight`, `iconTextSpacing`, and
     `subtitleSpacing` are configurable.
   Icons may expose `headerOpticalBounds`, a fixed native-coordinate family union,
   to opt into shared optical placement. `iconOpticalBounds` and `iconOpticalGap`
   allow explicit overrides. `iconScale` defaults to the legacy `iconSize` fit;
   `CompactPopupTitle` selects the shared integer scale and `fixedIconColumn`
   for a stable title edge and vertically centered optical union.
   The shared paint translation preserves aspect ratio, title
   anchors, slot dimensions, header height, and wrapping; it clamps the union's
   left edge at zero. Native transparent canvas may exceed the slot. Profiles can
   change the union, service states cannot. Smaller states retain extra whitespace;
   title glyph bearings add roughly one pixel to the logical gap. Icons without
   these bounds retain centered-canvas placement. Bar bounds are independent.
- `PopupActionRow`: Basic.Button API including `clicked()`, `text`, and `font`;
  `disclosure`, consumer-owned `expanded`, `compact` and `grouped` (default false), optional `trailingComponent`, `label` alias, read-only
   `textColor`, and `fillOpacity` (defaults to the live button opacity, 1 without
   an override). Disclosure exposes accessible checked state but never toggles its
  own state. Consumers handle `clicked()` and supply profile-specific artwork.
   `keyboardHighlighted` (default false) lets a list owning keyboard focus supply
   the same focus cue without focusing its rows. Full-width placement belongs to
   the caller. The label is left-aligned and wraps.
  Its Control font is the effective UI font, including parent overrides. Enter,
  Return, and Space activate once; pointer presses clear an existing keyboard cue
  without adding a second activation path.
- `PopupActionRow.compact`: content-sized disclosure placement (leave width unset),
  24px minimum natural height, 13px text, 4px vertical and 12px horizontal padding.
   Transparent at rest by default, including disabled state; hover/press brighten
   text and keyboard focus adds the faint inset fill, without an edge. Trailing artwork follows text with
  an 8px gap. Accessible name defaults to text and can be overridden.
- `PopupActionRow.tonal`: resting and disabled command fills, independently of
  density. Defaults to `!grouped && !compact`, preserving existing callers.
  Compact commands can opt in with `tonal: true`; compact/grouped edges remain
  absent. Compact tonal commands use the nested-command tone: 8% white mixed into
  the live enabled-state colors before applying opacity, separating commands from
  a card using the normal button tint. Disabled colors remain unlifted.
   `fillOpacity` controls tonal fills, whose keyboard-focus minimum stays 80%.
   Quiet controls use foreground pointer motion and the shared 3% focus token.
  This property does not change size, selection, or disclosure state.
- `PopupIconButton`: quiet circular 32px target with `kind` (ellipsis, previous,
  next), overridable `glyph`, literal `name` and optional `description`. Its
  PopupTooltip shares the accessible name; `tooltipHost` overrides the overlay
  and `tooltipSuppressed` hides it while a menu is open. `inkInsetEnd` and
  `inkInsetStart` expose glyph-to-target clearance (ellipsis 14, chevrons 13).
  Optional `iconComponent` replaces the text glyph; `iconInkInsetEnd` supplies
  its internal ink clearance, added to the centered artwork's target clearance.
  Defaults preserve text-glyph behavior. `glyphItem` exposes the active artwork.
  PopupSwitch exposes 6 for its track. Clusters offset targets by these insets
  to align visible ink, not target bounds, with the content edge.
- `PopupOverflow`: PopupIconButton with header/row `variant`, `actions` and
  `popupHost`. Description defaults to Panel settings and external controls.
  Keyboard activation shows its list without a fade; pointer activation retains
  the 100ms entrance. The first enabled action takes focus; closing restores
  focus immediately. The button's tooltip stays hidden while the list is open.
  Action fields `text`, `enabled`, `pending`, `pendingText`, `blocked`,
  `refusesPresses` and `description` may be callbacks for live request state
  without replacing the menu model. `pending` and `refusesPresses` refuse
  activation immediately; `blocked` changes label ink. Optional `keepOpen`
  leaves the menu open after dispatch; default actions still close first.
  The action callback receives its command item for confirmation clearance.
- `PopupSelector`: filled 40px field with Quiet `label` above at attached spacing.
  `model` is an array of strings or objects named by `textRole` (label). Exposes
  `currentIndex`, `displayText`, `field`, `choiceList`, `dropdown`,
  `dropdownSurface`, and `chosen(index)`. `commit: "draft"` updates currentIndex;
  `"request"` emits chosen without changing confirmed selection. The highlight
  is independent. `pending` refuses presses at full paint and reports
  `pendingDescription` (the verb or Pending) from the press frame; `inFlight`
  defaults to pending, and the delayed dots occupy the reserved caret slot.
  Override pendingDescription with empty text when accessibleName already
  carries the pending verb. Callers own failures and readback.
  `refusesWhilePending` (true) can be false for a controller that queues latest
  selector intent; pending paint/description/mark remain independent of admission.
  `identityRole` (empty) opts into retaining keyboard targets by a stable model
  key through resets/reordering. Disappearance clears the target; restoring that
  key does not re-arm it until fresh navigation. Empty role keeps index behavior.
  `optionEnabledRole` (empty) admits all rows by default; when configured, only
  rows whose role is exactly true can activate by pointer, keyboard or choose().
  `blocked` (false) refuses from its first frame, keeps the field enabled and
  focusable, and dims value/caret ink after the pending delay; `blockedReason`
  supplies its accessible description immediately.
  `blockedPaintDelayed` (true) can be false when the controller's progressive
  reason appears from the press and its dependent content must dim immediately.
  `ready` (true) can refuse Unknown readings without disabled paint.
  `reading` (false) hides the caret and
  reports static text while preserving field/label geometry. All three forms
  refuse pointer and keyboard selection and close any open choice list.
  A refused Space press stays refused after state recovery, and refusal cancels
  an already armed Space activation; a later fresh press behaves normally.
  Down/Return/Enter open on fresh press; Space opens on Button release. In the
  list, arrows and Tab move without wrapping, Home/End reach the ends, Return
  commits on fresh press, and Space commits on release only after the list saw
  its fresh press. Escape and a choice return focus to the field with modality
  kept. `popupHost`, `cornerScale`, `animationsEnabled`, `iconProfile` and
  `iconFontFamily` follow the existing shared-control contracts.
- `PopupDisclosure`: quiet noun trigger on PopupActionRow, with controlled
  `expanded`, `heading` (false), `cornerScale`, `iconProfile` and
  `iconFontFamily`. The label starts at the content edge; paint extends
  `popupQuietPaintInsetX` into each margin. Content text becomes Heading size
  and weight when `heading` is true. The existing UtilityIcon swaps up/down
  immediately, never rotates, and follows the trigger's ink. Accessible checked
  state follows `expanded`. Pair with ExpandingSection's `focusTarget`; callers
  own the noun and the expansion request.
- `PopupTooltip`: item-only Popup with required `target`, `text`, `host` (the
  overlay), `anchorItem` (target), `clampItem` (host), and `placement` (above or
  below). Centres on its anchor with `tooltipGap` 6, flips at the host's shadow
  clearance, and clamps to the column. Quiet foreground text wraps at a maximum
  280px surface width, with 4px vertical and 8px horizontal padding and 4px
  corners. Controls with text need `textElided` to qualify. `hovered`, `pressed`
  and `keyboardFocus` default to the target's control state; custom targets bind
  them explicitly. Hover waits `tooltipDelay`, then fades on `m.hover`; key focus
  shows immediately. Press, leave, blur and `suppressed` hide without an exit.
  Set `quietFocus` before forced focus; focus loss clears it. Hover still works
  under quiet focus. `animationsEnabled` changes only paint, never timing.
  Optional `descriptionPlainText` and `failurePlainText` add wrapped literal lines,
  with the failure in error ink. `warm` skips a new hover delay/fade within the
  caller's grid; the owner resets it on grid leave. `immediate` exposes a current
  cell failure without delay, still respecting press/suppression/availability.
  Both default false; ordinary tooltip behavior remains unchanged.
- `PopupCredentialPrompt`: standalone inline credential form, not a controller.
  `variant` is `passphrase` (default), `pin`, `passkey`, `confirm-code` or
  `display`. Callers bind `lease`, `requestId`, `target`, `promptId`,
  `contextCurrent` and `controllerReady`; identity changes/loss withdraw and
  clear the field. `code` and `displayText` supply device copy. `open()` starts
  fresh; `failed(message)` selects a keeping draft without stealing outside
  focus; `success()`, `back()`, `closed()` and `withdraw()` clear it.
  `responseRequested(value, retry)` is the only draft output; it never logs.
  Passphrase/PIN stay read-only after submission; passkey leaves immediately.
  `responseWithdrawable` defaults off for Wi-Fi and on for BlueZ. `cancel()`
  emits `cancelled`; `dismissed(reason)` reports departures. `returnFocus`
  supplies the requesting row. `pointerInFreezeZone` retains an inert departure
  gap until false, including any drawn validation line. The list owns that
  zone, reveals `revealRequested(bottom)`, and appends `validationRoom` after
  its last row to avoid moving the caret when a validation line appears.
  `active` controls presentation, `animationsEnabled` controls the content fade.
  `field`, `cancelCommand`, `commitCommand`, `focusGroup`, `entrance` expose
  owned controls for integration. Commit validates and sends once per fresh
  press; arrows navigate Cancel/verb, Tab enters on the verb. The enum owns
  draft lifetime. No consumers adopt the prompt in this entry.
- `PopupListRow`: named `option` (default) and `action` variants. `text`,
  `statusText`, `errorText` and `readingText` are caller-owned words;
  `readingComponent` is the option's 16px glyph slot, and `nameTrailingComponent`
  is inline annotation. Option rows reserve the 32px menu lane on every row,
  outdent feedback/hit paint 6px, inset their focus ring and expose `current` as
  checked without a mark. `actions` uses PopupOverflow's entries. The menu target
  never chooses the option; Menu, Shift+F10 and right-click return focus to the
  row with modality kept. `pending`/`inFlight` retain full paint and refuse
  activation; the status takes `pendingText` after `pendingDelay`. `inert`
  options stay focusable and refuse activation; `blocked` also supplies
  `blockedReason`. The reading word is announced only if the line omits it.
  Action lanes are named `menu` (default, reserves the menu slot), `command`
  (one command at the content edge) or `none`; there are no layout booleans.
  `commandText`, `commandPendingText` and the column's `commandWidth` feed the
  compact command. A lone row runs that command from Enter/Space; the pill is
  not a separate stop. Feedback grows down without moving the name or lane;
  `statusText` present at creation supplies the rest two-line form.
  `statusSource: "observation"` opts into the current status's rest form for
  changing source readings; the default `"initial"` keeps feedback geometry.
  `command`, `menu`, `nameArea`, `nameLabel`, `statusLabel`, `errorLabel`, `tooltip` and `readingItem`
  expose the owned controls/slots. `activated()` never mutates confirmed state.
  `popupHost`, `cornerScale` and `animationsEnabled` follow shared contracts.
  Unknown variants warn and draw nothing. Regions use `popupListMaximumHeight`
  (352px); the row does not create or own a scrolling region.
- `PopupPending`: nonvisual request timing with `pending` (false), `inFlight`
  (bound to `pending` by default), and read-only `marked`. The mark appears after
  `pendingDelay` from dispatch, never while queued, and clears on settlement.
  `animationsEnabled` does not affect this functional delay. Callers own input
  refusal and accessible pending text from the press frame.
- `PopupWaitingMark`: three static equal circles in the required `color`, centred
  on both axes. `dotSize` and `gap` default to `waitingDotSize` and
  `waitingDotGap` (2.4 each). The owner supplies its slot and visibility.
- `ExpandingSection`: persistent default child content in a Column, `expanded`
  (false), `animationsEnabled` (true), `focusTarget`, and `spacing` (0).
  Read-only `contentHeight` and `animating` expose measurement and settled state.
    Interior opacity and allocated height animate together for 180ms InOutCubic, reversing
   from their current values. Expanded content-height changes follow the same
   behavior. Disabling animations settles both values immediately.
  No initial collapsed flash; content is disabled immediately on collapse and
  hidden at zero height. Focus inside returns to `focusTarget`; outside focus stays
  put. Supply a visible, enabled trigger or menu root. Content is never unloaded.
  Set width explicitly; children own their padding and scroll caps. The section
  adds no inset. The visual frame follows this height; native hosts stay fixed.
- `PropertyRow`: Control API plus string `label`/`value`, `monospace` (false),
  `labelColumnWidth` (min of 92px and 35% available width), and `stacked` (available width below 240px).
  Standalone rows have 12px horizontal padding.
  Callers supply missing-value words, such as "Unknown" or "None"; empty values
  stay empty. Metadata is always plain text and wraps without ellipsis. Labels
  use Quiet secondary ink; values use Content foreground ink and align right.
  Both are selectable, support the text context menu and are never Tab stops.
  `labelItem` and `valueItem` expose the text controls for consumer names and wrapping.
  Network omits an Interface row; its SSID is unlabelled selectable Content text,
  also without a Tab stop. Battery's compact composition has no details rows.
- `SelectableLabel`: read-only Basic.TextArea with label-like zero padding and no
  background. Clears Basic's extra left inset so text starts at the item's edge;
  alignment tests check the text origin, not just item bounds.
  Plain text, mouse/keyboard selection, native copy shortcuts, inherited
  Control font. Pointer focus enables copying without adding every datum to the Tab
  chain. Used by headers, properties, paragraphs, warnings, and errors.
- `FloatingDropdown`: item-only Basic.Popup with `trigger`, optional `host` bounds
  (window overlay by default), and read-only visible `surface` for input masks.
  Supply `contentItem` with an implicit height. It aligns to its trigger, flips
  above when below has insufficient room, and bounds its size to the host. Outside
  press excludes the trigger so it can toggle without reopening; Escape closes the
  dropdown and focus returns to the trigger. The consumer handles selection and
  its keyboard model. No extra native window or compositor focus grab.
- `PropertyList`: Control API plus `rows: [{label, value, monospace?}]`,
  `labelColumnWidth` (same default as PropertyRow), and `stackThreshold` (240px).
  Supplies the same label-column width to every row, with attached (4px) spacing.
  The list owns 12px horizontal padding; nested rows have zero additional padding.
  Missing/null label and value fields become empty strings; an empty list is 0px high.
- `PopupListSurface`: square, borderless Control background using `listFill`, with
  8px vertical padding. Supply a `contentItem` with an implicit height. Rows own
  their 12px horizontal text inset; `PropertyList` supplies it for property rows.
  Selector rows use `grouped: true` to stay transparent at rest inside this surface.
   Scroll caps apply to the viewport; the surface adds 16px outside it.
   `framed: false` removes its background and vertical inset when an enclosing
   `PopupSection` already supplies them.
- `BarIconSlot`: `contentComponent` input, read-only `loadedContent`,
  optional `shadowEnabled` (false), `centerPitch` (0),
  `contentBounds` / `contentOpticalBounds` (native coordinates), and
  `layoutBounds` / `opticalBounds` (slot coordinates).
  Content must declare a read-only `rect layoutBounds`: its fixed largest-state
  icon artwork envelope, including maximum labels. The slot translates
  the native origin without scaling or resizing artwork, vertically centers the
  envelope. Optional fixed `opticalBounds` describe the largest known-state ink
  inside that canvas. Padding compensates their side bearings, putting 11px
  outside each optical edge (`PanelStyle.barIconGap / 2`), without shrinking the
  reserved canvas or consulting current-state ink. Omitted optical bounds use
  the full envelope. Padding never becomes negative.
  Opt-in shadows affect only the loaded foreground, using `BarForegroundShadow`:
  black at 0.4 opacity, offset (0, 1), `blur: 1`, `blurMax: 2`, and
  `blurMultiplier: 0`. Qt's 2px-radius kernel approximates Waybar's CSS blur.
  Automatic effect padding lets shadows extend outside the envelope without
  changing layout or input bounds. Only a separate black copy is blurred; the
  original foreground stays unlayered and renders at native device resolution.
  Implicit height is 28px; implicit width is envelope width plus compensated
  left/right padding. Use `Row.spacing: 0`.
  This yields 22px between declared optical bounds in any order. Positive
  `centerPitch` instead centers that fixed optical silhouette in a uniform slot.
  Content with attached text may declare `iconCenterX` in native coordinates;
  this centers only its artwork and retains the usual trailing padding after text.
  Read-only slot `iconCenterX` exposes the resulting anchor. Harmony opts only its
  right-hand system row into 38px pitch; other consumers retain the default.
  Smaller states can
  have larger visible-ink gaps; current ink must never drive layout. Consumers
  own pointer handling, hints and service state. Do not anchor loaded content
  back to the slot or change its envelope with state. Interaction backgrounds
  are separate from icon bounds: center them within the button, allowing them
  into its padding but never beyond its hit area or into adjacent buttons.
- `PanelStyle.js`: shared typography, spacing and color tokens.
- `PointerMotion`: service-free numeric hover/press amounts, 80ms hover/release
  and 40ms press, OutCubic. `mix(normal, hover, down)` derives current colors from
  those amounts, so palette changes never start a color animation. Startup,
  disabled/focused feedback, and animation opt-out settle synchronously.
- `SurfaceEntrance`: 100ms paint-only entrance for independent action surfaces,
  started by the first `targetWindow.frameSwapped`. Closing cancels immediately;
  it owns neither native visibility nor input/focus. Hosts bind `opened`,
  `mappingEnabled`, `animationsEnabled`, and their paint opacity to `amount`.
- `ContentEntrance`: incoming-only 120ms OutCubic paint for task replacements,
  using `contentMotionDuration` independently of native/dropdown entrances.
  Bind paint opacity to `amount`, and either bind `revision` to a stable task key
  or call `restart()` on explicit navigation. Creation is settled; a replacement
  restarts incoming paint without retaining outgoing content. `active: false`,
  animation opt-out, and `settle()` cancel synchronously. It never controls
  visibility, input, focus, geometry, actions, or resource lifetime.
  `duration` and `easingType` can override the defaults for an approved surface;
  notification history uses 320ms InOutCubic for its empty-state entrance.
- `PopupSurface`: live 8px-corner 96%-alpha frame, fine 1px/10% edge and 8px/10% black
  shadow. It paints only; native hosts reserve 8px clearance outside its bounds
  and exclude that clearance from input masks. Item menus reserve the same
  clearance when clamping to their host.
  Opt-in `variant: "osd"` retains Rectangle geometry/input without its paint or
  shadow; a CurveRenderer Shape draws the radius-16 squircle in osdSurface/osdEdge.
  `Squircle.path(x, y, w, h, r)` clamps the corner to half the shorter side and
  uses the shared fourth-power approximation. The normal variant stays `popup`.
- `VolumeSlider`: Basic.Slider API, `appearance` (`square`, `filled`, or `rounded`),
  `cornerScale`, `foreground`, `muted`, `known` (true), and `animationsEnabled`.
  Range 0 to 1, step 0.01; consume `moved()` for requests.
  External value updates do not emit interaction requests.
  `rounded` shares the switch's light thumb and neutral live track palette, with
  a neutral filled keyboard cue. Muted thumbs stay light by default; Audio's
  main row supplies disabled ink through `foreground` while muted.
  `animateMuted`, default false, opts fill and thumb colour into `m.state`
  (120ms, OutCubic) for the caller's own flip. Unmarked flips jump, and reduced
  motion, unknown or disabled controls finish the blend immediately. Value and
  geometry never animate. Disabled controls dim.
  Rounded fill is foreground ink regardless of accent, disabledText when muted
  or disabled. Track and thumb paint remain independent. Unknown hides fill and
  thumb without changing value or emitting requests.
  `cornerScale: 0` makes the rounded track and thumb square. Legacy styles remain
  available and the component default stays `square`; Audio opts into `rounded`.
  Only pointer colors animate; value, thumb position, focus, and disabled state
  remain immediate.
- `PanelPopupFrame`: `contentComponent`, `contentPadding`, read-only
  `loadedContent`/`menu`, `contentLoaded()` signal and `resetScroll()`.
  `popupHost` defaults to the frame parent and is injected into menus declaring it.
  A menu's `frameVariant: "osd"` selects the content-sized frame with zero outer
  padding; the menu owns its tray padding. Other menus keep the normal width,
  padding and radius hook. Native hosts align the smaller frame without resizing
  their own surface.
  `dropdownSurface` forwards the menu's visible floating surface for mask unions.
  Scrolling closes a menu's optional `closeDropdown()` so it cannot lose its anchor.
  Set height to bound the clipped, scrollable viewport.
  An optional menu `viewChanged()` signal resets scrolling and stops momentum.
  Optional `contentTransitionKey` identifies task replacements independently of
  observation/text updates. Incoming menu paint fades with `ContentEntrance`;
  native hosts set `contentMotionEnabled` only after their own entrance settles,
  avoiding compounded entrance fades. Content loading itself stays host-owned.
   Shrinking content clamps the existing scroll position to the new endpoint.
   Actual descendant focus transfers reveal clipped controls after layout without
   acquiring focus. Keyboard-focused controls remain visible as sections expand;
   mouse-focused controls reveal only on transfer. Nested Flickables reveal from
   inside out, using mapped bounds and each viewport's origin/margins. Already
   visible controls stay put. Focus navigation stops shared wheel/momentum travel;
   ordinary pointer scrolling does not trigger focus following.
  An optional menu `popupRadius` overrides the frame radius; otherwise it uses
  the shared live 8px outer radius. `PopupActionRow.cornerRadius` defaults to
  the shared live 4px inner radius; explicit overrides retain joined seams.
  Optional `animationsEnabled` is null by default, preserving a standalone menu's
  setting. A native host supplies a boolean; the frame binds it to loaded menus
  declaring the property and its text context menu, including live changes.

## Legacy row composition

This section is historical composition guidance, not a current desktop
specification. Unmigrated consumers may still use its APIs and defaults, but do
not copy its literal palette, extra header insets, network Interface row or
settings footers into approved desktop panels. The canonical guide supersedes
conflicting presentation here; domain safeguards remain independent.
The pattern draws on [KDE layout and navigation guidance](https://develop.kde.org/hig/layout_and_nav/)
for related-content grouping and [Windows content guidance](https://learn.microsoft.com/en-us/windows/apps/design/basics/content-basics)
for hierarchy and a four-unit spacing rhythm. The pixel values here are this
project's chosen interpretation, not literal KDE or Windows platform requirements.

- `PanelPopupFrame` supplies the only outer padding: 16px, including scroll ends.
  A 360px frame yields one 328px content column. Full-width filled action backgrounds
  span that column. Icon-free headers, property labels, paragraphs, errors, and action text
  use 12px inner insets: logical text edges are 28px from the frame, with 304px
  available for text. Icon-bearing headers place their slot at the 16px frame inset,
  with text at 68px (48px slot plus 4px gap) and 264px available for text;
  their right edge remains aligned with other content.
- Similar text actions keep a stable left edge across collapsed, expanded, pending,
  error, and confirmation states. Legacy wireless rows group Disconnect and
  Forget in one footer below full-width Details and its unboxed properties.
  More remains full-width. Chevrons occupy a stable trailing slot; property values,
  selection marks, header power, and icon-only entry overflow retain their distinct
  anatomy. This is not a rule to left-align technical values or every control.
  Other panel compositions require their own review; preserve navigation and safeguards.
- Group gap is 12px. Header uses natural text height and a 4px subtitle gap,
  with a 48px minimum when an icon is present. Action rows have a 36px minimum, 12px
  horizontal padding and 4px padding above/below (8px total); wrapped labels grow the hit area.
  Implicit width includes both horizontal pads. Text rows must never override them
  to zero, including disclosures, selection rows and launchers.
   Tonal backgrounds fill the row with live 4px corners and a fine 1px edge, premixing 8%
   white over the current fill so opaque buttons stay wallpaper-independent.
   Keyboard focus uses a distinct neutral fill, never an accent outline. The
   ordinary edge stays unchanged; compact and grouped rows remain borderless.
- Surface colors follow [Quiet utility](../DESIGN.md): `#1c1917` lightened by
  1.18 at 96% alpha, with a 10% `#b4bdc3` edge. Session stays opaque. Lists use the warm resting
  `#34312d` tint at 60% alpha. Shared actions, inactive control tiles, and session actions use
   the same opaque warm fills: resting `#34312d`, hover `#403c37`, keyboard
   focus `#48423b`, darker pressed `#292725`, and disabled `#292725`.
   `PopupPalette.js` defines defaults; `PopupStyle` supplies the live palette.
   `PanelStyle.js` retains static default-color exports and the button edge.
    `SessionActionRow` defaults to opaque fills independently of shared button opacity
    and sets the shared row's `borderWidth` to 0; other rows retain their computed edge.
   Labels stay opaque. Keyboard-focused tonal action fills have a minimum 80% opacity,
   including when configured resting fills are transparent. Other controls retain
    neutral PopupFocusRing cues; the slider's `sliderFocus` object keeps its fill
    independently of the ring.
   Harmony binds validated `appearance.popup` settings to the shared palette;
    SessionFrame inherits live surface RGB, edge and shadow, with independent opaque fill.
   No runtime theme reader is introduced. Opaque `surface` remains
  the ink for inverse active toggles and selected calendar dates. Parent opacity
  stays 1, preserving text and icon rendering. Grouped selectors remain transparent at rest,
  including disabled state, avoiding stripes. Headers remain bare. Mouse focus
  leaves no focus fill after pointer exit. Groups have 8px vertical padding and
  12px section gaps, inside the existing 16px frame inset.
- UI labels inherit the system/theme sans-serif font through Controls, with no
  hardcoded font candidates. Root Control `font` overrides propagate. Legacy headings
  remain 16px, reviewed titles 18px, actions 15px, secondary labels and property values 13px.
  Technical/icon consumers opt into `PanelStyle.monospaceFontFamily` explicitly;
  it is not a UI default. Tooltip text inherits its Popup font, including overrides.
  Legacy consumers retain their explicit monospace flags. Network overrides those
  flags for normal details and IP headings, using the system font throughout.

- `PointerFocus` observes actual global pointer-coordinate changes within `scope`
  and resolves controls under `focusRoot` (default `scope`), so a host's inert
  press-observer overlays do not hide frame controls. It requires an active window,
  does not activate targets, and suspends during a held press or an explicit
  `suspended` condition. First samples establish a baseline; stationary layout
  changes do not transfer focus. `PanelPopupFrame.focusFollowsPointer` is opt-in and
  suspends for owned dropdowns, overflow and text menus. Native seat ownership is a
  separate host concern, handled by the panel's bootstrap-only handoff helper.
- Property labels occupy 92px at normal width, capped at 35% of available width,
  then an 8px column gap. Values share the right edge. Rows are top-aligned,
  at least 20px high, with attached (4px) spacing. Long IPv6, MAC and SSID text wraps,
  including unbroken strings. Below 240px, label and value stack with a 4px gap;
  values remain right-aligned. Never use rich text for metadata.
- Network opens plain Ethernet/Wi-Fi groups with selectable connection details:
  interface, IPv4, negotiated Ethernet speed, signal, frequency, and separate Wi-Fi
   Tx/Rx link rates. SSID has no redundant Connected line; Primary attaches to the
   group heading. Choose network is a local quiet 40px-minimum command that replaces details with a focused transparent-resting
  list and starts discovery; Back cancels owned work and restores the overview.
  Refresh is picker-only. Overview opening and observation updates never scan.
  The first Wi-Fi inventory entry is the stable target for power, details, and picker;
  removal cancels owned work and falls back without scanning. No adapter selector,
   global radio abstraction, nested cards, or diagnostic disclosure. Terminal Network settings
  requests Impala after releasing ownership and clearing secrets. Passwords, progress,
  and errors stay local to the initiating entry. Saved-profile and manual/hidden
   management remain external. Failed relevant reads show Unknown, not stale SSID,
   metrics, or Last observed details. Off/disconnected targets also hide old details;
   Unknown remains distinct. Logs and mutation freshness gates are retained.

Font inheritance, wrapping, plain text, column alignment and narrow widths need
owner verification. The previous service-free fixture was removed with the old suite.

## Popup-specific composition

- Popup frames and the launcher share `TouchpadScrollController.qml` for pixel
  gestures and release momentum. Keep mouse-wheel handling separate, stop momentum
  on close/reset, and never add a second tail after platform momentum.
  `wheelStep` defaults to zero (native wheels), and `wheelAnimationDuration`
  defaults to zero (immediate custom steps). The picker opts into 84px over
  220ms and notification history into 240px over 220ms, both OutCubic for unphased notches,
  including TouchPad-labelled wheels. Besides angle-only events, the captured
  120-angle/15-pixel signature counts as a notch (whole 120-unit multiples,
  no horizontal delta, no phase).
  Other pixel input and phased gestures retain the continuous touchpad path.
  The picker and notification history both use 3.5× continuous touchpad gain.
  Repeated notches accumulate against the pending destination; reversals start
  from the current position. `stop()` cancels all motion; `stopWheel()` cancels
  only custom wheel travel, including before a consumer replaces its model.
  Phased mouse input and touchpad pixel gestures retain their existing paths.
  `verticalOnly` defaults to false. History opts in so vertical events scroll over
  card controls while horizontal gestures reach card swiping. Classify blocking
  before wheel delivery; `event.accepted = false` alone does not release a
  blocking `WheelHandler` on Qt 6.11+.

### Superseded popup-specific composition record

The following layout descriptions preserve earlier work only. Current desktop
headers, overflow, Session groups, Battery without Details and Tailscale client
switch/address treatment are specified in the canonical guide. Native input and
ownership safeguards below remain relevant; old layouts are not approved examples.

- Session uses separate opaque, borderless filled buttons in two spatial groups: Lock/Log out and
  Sleep/Restart/Shut down. Retain 36px rows, regular 15px leading-aligned labels,
  and 8px row gaps. The inset divider has `2 * compactSpacing` (16px) on each side;
  `2 * spacing` (24px) separates header content from actions. Its
  `PopupHeader` uses the shared 18px bold title while keeping the narrower
  52px text anchor, 40px artwork fit and 13px optical gap. Confirmation uses the
  same wrapping title and filled rows, with Cancel initially focused.
  See [the design rationale](../DESIGN.md#session-actions-approved-composition)
  before applying this pattern to other control types.

- Audio preserves `PopupTitle`, its unboxed device selector and volume row.
  Applications is a local quiet disclosure above unboxed stream controls, initially
  collapsed; Mixer is always-accessible terminal `PopupNavigation`.
   Device selection uses `ChoiceDropdown`, `PopupChoiceList`, and `PopupChoiceRow`
  with 36px elided choice rows, accessible full names, observed selected fill, and
  a 126px viewport cap (three and a half rows, so past three devices half of the next
  row peeks) plus 16px padding. Opening it does not resize the frame.
  `ExpandingSection` preserves live stream sliders and restores focus on collapse.
- Compact icon-only mute controls center their artwork in 36px hit areas. Row gaps
  are 4px for square sliders (whose track starts 6px inside the control) and
  8px for filled sliders: 10px/8px from button bounds to the visible track.
  Rounded sliders retain the 4px row gap plus 9px half-thumb inset, giving 13px.
  This keeps the icon aligned with text; percentage columns end on the 12px right inset. Application rows
  retain 72px height, with a 32px label and 40px slider. Lists longer than two rows
  reserve the scrollbar width in addition to the inner inset on the right; short lists share the text edge.
  Mute controls use a transparent resting background (`grouped: true`) while
  preserving hover, press, keyboard focus, accessible checked state and muted artwork.
- Battery leads with percentage and state, followed by a power-profile selector.
  Compact right-aligned Details reveals unboxed, selectable power, ETA, and capacity
  properties in the system font. It is not a full-width centered command.
  Its presentation adapter recognizes existing model formats and keeps unknown
   lines intact as paragraphs, without splitting colons or guessing property names.
- Bluetooth keeps the observed-state power switch beside its reviewed title. Plain
  connected/saved rows show names, status, quiet inline Connect/Disconnect, and `⋮`
  for secondary actions. Unpaired discovery entries retain inline Pair. Pair device
  attaches to the devices heading; Refresh/Stop searching stays local to discovery.
  Bluetooth settings uses terminal `PopupNavigation`, superseding the old
  right-aligned Pair/Advanced footer stack. Confirmed Off leaves only header/power
  and settings; Unknown stays distinct from Off. On restores rows without scanning.
  Pair device opens discovery; prompts and confirmations stay local to the
  initiating device. Bluetooth settings is always accessible and releases owned work before
  requesting the existing Bluetooth launcher. Controller-null menus retain selectable
  status data without pretending it is writable.
- Tailscale uses PopupHeader with status/dot and the client switch on the ink edge.
  Account is a filled selector in the main body, outside Preferences. Exit node
  is a labelled filled field beside its routing switch. Connection details is a
  quiet disclosure holding selectable addresses without Copy. Local network access
  appears only with an exit node; Preferences holds DNS and subnet-route switches.
  Floating selectors replace nested expanding lists;
  selection follows readback and offline exit nodes remain unselectable. This surface
  does not launch or modify the external vpn-picker.
- Controls keeps two columns of 48px tiles and the tray. Connectivity details use
  the same `ControlsTile` rendering and state-transition clock as the main action,
  not a separately styled chevron box. Their 40px targets remain enabled when the
  main action is busy or unavailable; hover, focus, and dispatch stay independent.
  Its reviewed title preserves the existing 40px 和 artwork. The existing 120ms
  inverse foreground/fill blend remains; intermediate colors can have low contrast.
- Native Bluetooth retains confirmed Trust/Forget behind secondary device actions.
  Plain rows and local prompts share leading text edges; prompt input retains its
  input-specific focus edge. Back cancels owned discovery and preserves the return
  input modality. Presentation changes do not change adapter targeting, request
  correlation, pairing-agent ownership, or automatic trust/discoverability policy.
- Every menu resets focus to its root. Standard Qt Tab/slider navigation remains;
  keyboard activation keeps focus, while mouse-acquired focus has no persistent
  chrome after pointer exit. Errors and unavailable placeholders wrap as plain text.
- DND and Keep awake use compact title/corner alignment; retain Keep awake as the
  idle title. Shared roles own no services, request leases, or observed-state policy.
  Native focus, scale, and compositor appearance remain user-run verification after
  static checks; approved study sheets alone do not prove live behavior.

The previous independent consumer smoke test was removed with the old suite.
Accepted/rejected disclosure requests, external state updates, pointer input and
keyboard slider input no longer have that automated coverage.

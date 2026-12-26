# Harmony design language

**Design the interaction first. Only introduce a surface when the interaction needs one.**
Apply this [shell-wide principle](../DESIGN.md#quiet-utility) before choosing
a popup, an OSD, or an inline control.

The opt-in `appearance.adwaitaPopups` pilot varies the presentation of Controls,
Audio, both Session hosts, Network, Bluetooth, Battery, Calendar, Tailscale,
Tunnels, Notification History, live notifications, and Now Playing. The QML paint maps the
default light and dark
[libadwaita 1.10 stylesheet](https://gitlab.gnome.org/GNOME/libadwaita/-/tree/1.10.0/src/stylesheet)
to Harmony's controls. It does not load GTK, the system accent, or user CSS.
Controls groups related switches on one card.
Nested menus use a darker fill and a distinct edge so they remain visible
against a parent popup even without shadows.
Audio keeps device and level controls on one surface, separated from its
disclosures. Session uses a compact command list with a divider between action
groups, and an explicit destructive confirmation button.
Network and Bluetooth use an 18px frame inset. Box active links and known
devices together in their respective panels; keep changing inventories flat.
Boxed action rows have a 50px minimum height and a 3px title-to-status gap.
Flat rows use 9px vertical padding. Leave the same 12px on either side of the
leading icon slot. Trailing chevron and overflow targets use a 6px inset,
independent of the text-button lane. Details and prompts start at the row's
text edge.
Bluetooth keeps discovery inline, with short known-device lists and the Nearby
heading above the scrolling inventory. Longer lists share a bounded viewport;
power stays outside it. Neither theme changes scan or power admission.
Battery keeps the charge, state and estimate in one reading that wraps when
needed. Power mode is one full-width selector, not a button inside a card.
Its floating choices do not change the frame height.
Calendar centers the month between fixed pager targets, with a 14px gap before
the weekdays. A filled circle marks today; a separate selection follows
the agenda. The date-only panel uses one pane. The agenda keeps its own viewport
and the Go to today action sits below the panes.
Tailscale leads with the connection action and groups the full-row account and
exit-node selectors. Exit-node warnings stay with routing. Tunnels groups
saved connections in a bounded list with Retry on the failed row and Add tunnel
outside the scroll area. Add replaces the list with a form. Neither popup changes
connection admission or what its switches and selectors request.
Adwaita History uses the rounded pilot frame and the same card paint for
grouped and standalone notifications. Leave 18px between a group and the next
standalone card, without changing its inner padding. Now Playing keeps Previous
and Next 6px from Play/Pause while Shuffle and Repeat stay at the edges.
Live notifications keep their compact icon, summary, and body, with 15px
corners at reference scale, stronger summary ink, and filled action buttons.
Overflow uses the same card paint. The notification service still owns
admission, expiry, actions, and stack motion.
The default compositions below still apply outside the pilot. Focus, dispatch,
and confirmation safeguards apply in both styles.

## Authority and scope

The generic Capture strip is retired. Examples below that name that strip are
historical design rationale, not a shipped surface or a reason to restore it.
Native screenshot selection and preview are separate and remain supported.

This is the canonical guide for Harmony panel work. Agents read it first, and
the other guides in this tree defer to it. It states the rules the owner decided
through October 9, 2026, for the popups, the bar's additions, the OSD family and
motion. `STYLE.md` records implementation contracts and explicitly separated
history; [shared controls](../components/STYLE.md) documents reusable APIs;
[README.md](README.md) describes behaviour, configuration and verification.
Those three describe the code as it is and change in the same commit as the code
they describe, so where one still describes behaviour a rule replaces, the rule's
status tag says so. [AGENTS.md](AGENTS.md) points agents here and keeps only
their workflow: static checks, user-run verification and no real actions by agents.
[DESIGN.md](../DESIGN.md) keeps the launcher's rules; its panel passages are
history this guide supersedes. Superseded measurements, screenshots, study
sheets and the review's mock page are not specifications.

Each rule is written in one form: when a condition holds, do one thing; the
component owns one part and the caller another; one real example and one real
counterexample. Each rule carries a native-status tag:

- `native`: the tree does this today.
- `partial: <commits>`: some of it is native, and the named commits finish it.
- `pending: <commits>`: none of it is native yet, and the named commits build it.

Commit ids (`C2.3`, `C4.17b`, `0.6c`) are the design-language implementation
plan's. Each commit flips the tags it satisfies, in the same commit. A tag
describes the code; it never makes a pending rule optional. If an outcome looks
wrong once you see it, change the rule here, with its example and
counterexample, rather than exempting one surface.

Share presentation roles, not one universal Audio scaffold. Detailed
information, compact status and purpose-specific surfaces have related
typography and geometry but different compositions. Domain wrappers own labels,
service observations, request wiring and safeguards; shared components own paint
and geometry. Import through `components -> ../components`, preserving the
consumer-local symlink.

### Protected surfaces

The launcher (`dmenu/`), the regular OSD, the Voxtype theme and the bar change
only in commits flagged Protected, and only for owner-approved additions. The
launcher's own rules live in [DESIGN.md](../DESIGN.md). This guide states the
bar's, the OSD's and Voxtype's contracts only as its rules reproduce them:

| Surface | Native contract | Rules that produce it |
| --- | --- | --- |
| Launcher | compositor fade (179ms in, 139ms out) over still, opaque content; card height on `m.disclosure` while open; keyboard selection instant, pointer selection on `m.hover`; 96px wheel glide | M4, M8, M10, M3, M12 |
| Regular OSD | compositor fade; level, waves and text jump; 1200ms hold restarted per event; reversible mute morph on `m.morph` from the form last shown; a static namespace for the opt-out | M2, M4, M6, M8, M13, O6, O7, M14 |
| Voxtype theme | the layer fade; strip-to-pill change on `m.shift` either way; a dot loop with a static form; 250ms stale clear | M4, M8, M11, O6, O7 |
| Bar | reorderable status icons followed by fixed 和 at the right edge; clock centred by default or immediately left of 和, hiding on collision; optional per-output center gap leaves workspaces and status dots on its left and Now Playing, status icons, and clock on its right; workspace motion per setting; state blends on confirmed flips; delayed hints | M2, M9, O5, rule 7 |

Ctrl+drag reorders the right group using each module's fixed footprint. Only
the visible peers crossed by the held module move aside. Release commits the
preview across screens; Escape restores the order. The inline tray moves as a
unit. Status changes never initiate a reorder.
The row uses a 38px nominal icon pitch. The battery reserves its full `100%`
label and keeps its tighter trailing padding in every position.
Underline the open popup's owner at its optical centre without dimming peers
or moving controls. Keyboard focus, hover and attention remain independent.
Bluetooth and Tailscale open from their
own bar modules. The owner-approved bar additions are the
notification bell with its unseen dot (`native`), the launcher module, off by default
(`native`), the tray module at the right group's leading end by default and its
attention dot (`native`), the urgent workspace's accessible
name (`native`), the recording dot reading the attention role and drawing
a ring while its state is unknown (`native`). Activating that ring opens Capture
on the bar's screen in Screenshot mode, with Record blocked; busy or pending
capture launches refuse the opening (`native`). Rules 3a and 3b
on the bar's glyphs are `native`.

The filled notification bell matches the bar's 14px ink height in both its
normal and Do Not Disturb states. The unread dot is independent of that height.

## Composition rules

### 1. Header `native`

- *Rule:* start with the reading, choice or object the user opened the popup
  for. Do not repeat the bar's icon and name to identify a surface. Use a
  header when it carries a reading in its own right or gives the user a way
  back. Keep a short status beside the subject when it fits; otherwise wrap
  at the title-text edge. Headers never clip.
- *Owner:* PopupHeader owns the slots, the title-text edge, the trailing
  cluster's alignment and the status wrap. The caller owns the subject, the
  status words and which control is the surface's state control.
- *Example:* Battery's percentage, state and estimate answer the question
  that opened the popup. Keep them on one line when they fit.
- *Counterexample:* Audio starts with the device selector. Its stable label
  identifies the choice even when the device has a technical name.
- *Geometry* `native`: use the system font. Identity is single-line, regular
  18px text through `CompactPopupTitle`, never an oversized or bold title with a
  redundant subtitle. Header artwork uses the bar's native artwork at a shared
  integer 2× scale, never a per-icon fit. A shared 52px artwork column and 12px
  gap align titles across panels; standard popovers retain 16px outer padding.
  Center the fixed optical union vertically; bar artwork is unchanged. Align header ink with the
  body's leading edge using a fixed union across service states, so quieter or
  narrower states never move the title or artwork, and measure the
  minimum 12px icon-to-title gap from ink, not canvas. Center text optically using a fixed
  capital-height reference, and center trailing targets regardless of height.
  Headers add no horizontal inset inside
  the content column. Purpose-specific confirmation questions can wrap; they are
  not identity headers and keep their activation safeguards.

**The navigator variant** `native`

- *Rule:* when a view moves through a sequence (previous and next) or sits under
  the view that opened it (Back), its navigation takes the leading slot, where
  artwork goes: Back alone, or ‹ then › together, with the subject at the
  title-text edge after them. Navigation never takes the trailing slot, which
  belongs to a state control, and ⋮ keeps the trailing slot in every view that
  has one.
- *Owner:* PopupHeader's navigator variant owns the slot, the pair's order and
  the derived title-text edge. The caller owns the subject and whether it shows
  Back or previous and next.
- *Example:* Calendar's [‹][›] October 2026 with nothing trailing.
- *Counterexample:* tray submenus expand beneath their parent row; they have no
  header or separate Back row.

**At group scope** `native`

- *Rule:* when one group of a surface with several subjects has a two-state
  control of its own, its heading row takes this rule's slots, [heading][status]
  … [control], with the control's ink on the content edge. The status is one
  phrase, shown only when the control cannot express the state: a phase from
  your press, a phase the service reports itself ("Joining…"), Disconnected or
  Blocked, or a qualifier only that group owns. A heading with no control
  carries at most one qualifier. A list heading that holds a read's command may
  instead carry one status phrase about that read, in this precedence: its
  failure in the error ink ("Could not search"), a restart's outcome ("Service
  restarted"), then the write the read waits on, Quiet ("Connecting…"); the
  read's own verb stays on its command.
- *Owner:* the heading row owns the slots and the edge; the caller owns the
  words.
- *Example:* Refresh belongs beside Other Wi-Fi networks, while Sign-in
  required belongs to the active connection.
- *Counterexample:* radio power is not a list heading. When on, put the
  explicit Turn off action after the inventory. When off, show the state
  beside Turn on. Only the inventory scrolls, not its controls or active links.

### 2. Place by kind, then frequency `native`

- *Rule:*
  - Direct at rest: what the surface is opened to change, each subject's
    everyday action, the one commit, a prerequisite for the main operation and
    the main task's recovery path.
  - Disclosures hold nouns: a nameable body of the surface's own information or
    settings that most openings do not need.
  - ⋮ holds rare, destructive or bulk verbs, and handoffs to the domain's
    general tool. A handoff that continues the surface's own task stays visible.
  - A collection has no header (rule 1) and so no surface ⋮: its bulk verbs sit
    at rest in its footer, behind a confirmation at view scope (rule 4). A
    surface with a header keeps them in ⋮.
  - Anything with its own lifecycle (scanning, credentials, a list longer than
    the body) gets a sub-view.
  - Never hide glanceable state, and never add a step before the everyday
    action.
- *Owner:* the surface owns placement. ⋮, the footer, the disclosure and a
  handoff entry own only their form.
- *Example:* Audio keeps the device and volume Direct, and Applications as a
  disclosure; the notification list's Clear all sits at rest in
  its footer.
- *Counterexample:* Calendar's "Open Google Calendar" is a handoff to the
  domain's general tool, yet it stays visible, because editing events is the
  next step.

### 3. Three command tiers, the quiet icon, and ⋮ `native`

- *Rule:*
  - **Priority:** the one commit of a task surface, at most one per view, with
    its own paint.
  - **Direct:** neutral fill; compact in a row's action lane (32 target, 28
    pill paint), ordinary when standalone; peers share a width.
  - **Quiet:** text with an imperative verb. Notification actions use rounded
    pill feedback, balanced around the text and bounded by their targets; the
    first label still aligns with the message reading edge (owner, October 19, 2026).
    A standalone footer command owns only its label, glyph and padding. Empty
    space beside it neither highlights nor activates the command. Disclosures
    still own the row they expand.
  - **Quiet icon:** when an entry opens another Harmony surface, is used too
    rarely to earn a tile (rule 15) and has a universal glyph (bell, power),
    make it a quiet icon in its collection surface's entry row, the last row at
    rest after a divider. It takes ⋮'s button form: a 32 target with its ink on
    the content edge, an outline glyph in foreground ink, no fill at rest, and
    brightening on hover and press. Its literal name is its tooltip and its
    accessible name. An entry with no universal glyph keeps its text, and a
    Harmony command always does.
  - **App art is not a tier.** An app's tray art is an app-owned cell (the
    App-owned entries recipe), never a command.
  - A command that replaces another in place inherits its form and size. When a
    surface opens, a command that ends something running is never its default
    target.
- *Owner:* the command components own each tier's metrics and paint. The quiet
  icon button, PopupOverflow's button generalized, owns its target, edge
  alignment and accessible name; PopupTooltip draws its tooltip. The caller owns
  the tier, the glyph, the name and the target surface.
- *Example:* The bar bell opens the notification list. Controls opens
  Session through the power glyph, named "Session". No glyph means
  "tray", so nothing in a popup opens the tray; on the bar the tray module draws
  layers (`appearance.trayGlyph: "circle"` draws the plain circle), named "Tray".
- *Counterexample:* Controls' Capture and Record also open another Harmony
  surface, yet stay Direct with glyph and text: their glyphs are not universal,
  and they are used often enough to keep full weight. Session's five commands
  are peers, so each is an ordinary Direct command at the column's full width,
  with no Priority.

### 3a. One glyph per meaning `native`

- *Rule:* when two places depict the same thing (a battery, Wi-Fi's signal, the
  microphone, a mute, Session's power, a state Harmony does not know), they draw
  the same glyph from the same set, scaled to the place, with rule 3b's treatment
  where it shows a level: never a variant drawn for one case, and never another
  set's drawing of it. A new glyph needs a stated reason: a meaning no glyph in
  the set has, or a size where the shared one fails a named native check. A
  whole-set alternative (`appearance.heavy`) switches every
  glyph together and draws every glyph the default set draws. One glyph never
  names two mechanisms.
- *Owner:* each glyph's component owns its paths, strokes and states
  (NetworkIcon, BatteryIcon, BluetoothIcon, VpnIcon, AudioIcon with SpeakerIcon,
  CustomIcon's table, SchemeIcon, IdleIcon, and HeavyArtwork.js for the heavy set).
  A caller passes a size and a state, never a path. App art and a sender's
  notification art are not Harmony's glyphs.
- *Example:* a Bluetooth device's battery is BatteryIcon, the bar's battery, at
  0.75 on the row's line.
- *Counterexample:* the corner cluster's purple and green dots are mode marks,
  not depictions of Do not disturb and Keep awake, so they stay dots while the
  controls use a bell and a cup. Tailscale's own tray art and Harmony's
  shield both stay: the art is the app's and is never redrawn.
- *Native implementation:* Custom's unknown "?" uses CustomIcon kind
  `"unknown"` in each glyph slot, scaled 0.72 inside the battery body; the power
  glyph uses one CustomIcon `"power"` path, and the unused SessionIcon.qml is removed;
  Controls' Capture and Record take the Capture strip's corners and ring from
  CaptureGlyphs.js. PopupSwitch's "?" is the control's value text and
  stays. Three horizontal dots mean only the waiting mark (M11).

### 3b. A level glyph keeps its full silhouette `native`

- *Rule:* Wi-Fi draws reached sectors solid in its own ink and unreached sectors
  with the same filled paths at 25% of that ink's opacity, never as hollow
  outlines. Standard and Heavy retain their full silhouette at every strength.
  The battery keeps its 1.5px case around its charge fill. An empty form means
  zero, so a level the source does not report draws the glyph's unknown form,
  subject to the recorded Wi-Fi limit below.
- *Owner:* the glyph's component owns the paths and empty-sector paint;
  the caller passes only the level.
- *Example:* the bar's Wi-Fi at fair signal draws the inner wedge and the middle
  band solid and the outer band filled with #e0e0e0 at 25% opacity. Heavy and
  picker rows use the same treatment, with picker artwork at 0.943 scale.
  BatteryIcon's case remains its unreached part's outline. Native-scale
  verification at 1.33 and 2 remains owner check V43; dim Wi-Fi sectors may
  lose contrast against some wallpapers.
- *Counterexample:* volume. The speaker adds and drops whole waves and draws no
  unreached wave, because its level reads on the track and the value beside it.
  Tracks are continuous levels, not glyphs.
- *Recorded limits:* Ethernet's disconnected plug says its state in tone alone,
  left for the next bar pass; a connected Wi-Fi with no strength reading keeps
  the full ripple, and the popup's details say "Signal Unknown".

### 4. Confirm at the scope of the consequence `native`

- *Rule:*
  - When an action needs confirming, confirm it at the scope of its
    consequence: an item inline under it, a view by replacing its body, a
    session-level action by replacing the surface.
  - The question uses the confirming verb, and Cancel never shares it. Cancel is
    Quiet and takes focus first; the verb is filled. When the confirmation is
    the whole surface, both may be equally large filled targets.
  - Place the confirming verb clear of every confirmable trigger the pointer
    could be on when it appears, including an item of a just-closed floating
    menu, so the second click of a double-click commits nothing.
  - When the confirmation replaces the view that held its trigger, keep the
    replaced view's input region until it ends, so a click in the vacated area
    does nothing.
  - Escape returns focus to the trigger. When the confirmation is the first view
    of an opening, Escape dismisses the surface and focus returns to the window
    you were in.
- *Owner:* the surface owns the anchor, the input region and the verb's
  clearance. The caller owns the question, the verb and any consequence line
  (rule 9).
- *Example:* Session's confirmation keeps the rest card's top edge and shrinks
  toward it, and its [Cancel][verb] pair sits above Log out, the first
  confirmable trigger. Constrained or scrolled layouts that cannot preserve
  clearance take the platform double-click guard instead.
- *Counterexample:* dismissing a live notification card asks nothing, because
  nothing is lost: the entry stays in the notification list.

### 4a. A single-task surface or sub-view ends when its task is confirmed `partial: C4.2m`

- *Rule:*
  - When a surface's whole purpose is one decision (one Priority commit, or peer
    commands of which you run one: Session, Capture), a confirmed success closes
    it, as the launcher does. Failure or ambiguity keeps it open with the draft
    intact.
  - When a sub-view's whole purpose is one decision, its
    confirmed success returns to the view that opened it with
    Back's travel (M5), focus on the command that opened it with the same
    modality, and the result shown there and announced ("Connected to <name>").
    Failure, ambiguity or a partial success keeps the sub-view open, with a kept
    draft and a held row (rule 8). A rare verb the sub-view also offers (Forget
    network) is not its decision, so its success keeps the sub-view open. A
    request you stopped waiting for that the service completes later is an
    observation and returns nothing.
  - When the commit hands off to a tool that needs the screen, the surface
    closes at commit, and failure reopens it with the draft intact. Cancelling
    inside the tool is not a failure.
  - A result that arrives after the work runs unattended is reported by its
    class (O9), never by reopening the surface.
- *Owner:* the surface or sub-view owns closing and returning; its controller
  says whether the request confirmed, failed or partly succeeded.
- *Example:* a confirmed command closes the floating Session menu.
- *Counterexample:* surfaces with ongoing controls (Audio, Bluetooth) stay open
  after a command; Connect flips to Disconnect, so a second press is a different
  action.

### H1. A handoff closes its popup `native`

- *Rule:*
  - When a command hands off to another app or surface and the launch starts,
    close the popup on that frame.
  - When it fails to start while the popup is still open, keep the popup and the
    command's label, and show the failure beside the command in its component's
    form: for a command, a line in the error ink beside it, cleared on the next
    press and on the next open; for a tray cell, its tooltip's failure line.
  - A failure that arrives after the popup has closed is reported where the
    handoff's runner reports it, never by reopening the popup.
- *Owner:* the host closes; the command reports started or failed; the caller
  owns the words.
- *Example:* The bar bell, Session in Controls, the tray
  popover's activation, and Calendar's Open Google Calendar and Open Online
  Accounts.
- *Counterexample:* Go to today navigates inside the surface, and Bluetooth's
  Connect is an ongoing control; neither closes.

### 5. Selectors and disclosures never share a presentation `native`

- *Rule:* a closed value selector is a filled field with its label above; it
  retains leading text and a trailing caret. Text followed by a chevron that
  points to its state is a disclosure, labelled with a noun that names its
  contents. The chevron swaps glyph on the frame the disclosure changes and
  never rotates, because the body's opening is that change's one motion (M2).
  A disclosure exposes purposeful content, never a single low-value property.
  Floating selectors never become nested disclosure lists.
- *Owner:* PopupSelector (on ChoiceDropdown, PopupChoiceList and PopupChoiceRow)
  owns the field; PopupDisclosure and ExpandingSection own the chevron and the
  reveal. The caller owns the label or the noun.
- *Example:* Audio's "Output device" over its filled field; Tailscale's account
  and exit node as filled fields.
- *Counterexample:* an open list where every option is visible (the Wi-Fi
  picker) shows the choice on the row: the current network says "Connected" on
  its line. Battery has no Details disclosure.

### 6. ⋮ means one thing `native`

- *Rule:* ⋮ is a floating menu of verbs ("More actions"), anchored to itself,
  one per scope, never reflowing the surface; it holds what rule 2 sends there,
  not only settings handoffs. Opening it moves focus to its first item; Escape
  or an outside press returns focus to it. Every layer works this way: Escape
  closes the innermost open layer (list, menu, sub-view, options) and returns
  focus to what opened it, and only at a surface's root does it dismiss the
  surface. When a menu opens from a stop by a gesture (right-click, Menu or
  Shift+F10) or from a ⋮ that is not a focus stop of its own (a saved Wi-Fi
  row's ⋮ inside a list that is one stop), Escape or an outside press returns
  focus to that stop, keeping the modality. Keep the `⋮` glyph.
- *Owner:* PopupOverflow owns the floating menu, focus, its name and its ink on
  the edge. The caller owns the items.
- *Example:* Bluetooth's row ⋮ holds Trust and Forget, and Forget confirms
  inline under the row. Today the row ⋮ expands the row inline.
- *Counterexample:* tray app menus may contain check and radio state, because
  Harmony owns only their container.

### 7. A closed state vocabulary `native`

The UI presents useful state, not a backend health report (`native`). Routine
observations stay quiet: no loading prose, dimming, flicker or layout shifts.
Retained data is not fresh mutation authority. Do not invent telemetry, fake
freshness or a second generic error banner. Keep actionable failures,
credentials, validation and recovery beside their initiating control, and log
diagnostic context even when the fallback presentation stays quiet. Requests,
progress and failures never masquerade as confirmed state. Busy gates the
affected operation, not unrelated navigation, copying, draft edits or details.
Preserve explicit activation, confirmation, fresh-state checks, target identity,
request correlation and lease ownership. Recording shows Stop only when observed
active and never substitutes process age for an unavailable timer. Native
power-profile APIs keep their documented optimistic-state limitation; do not
invent guarantees the API does not give.

- *Owner:* each service's controller owns the request: one request in flight,
  your latest intent per control held behind it, the value to show, the deadline
  and the outcome. Every toggle entry (the control, its binding, IPC such as
  `dnd toggle`, a launcher action) inverts the controller's shown value, your
  latest intent, never confirmed state. The control component owns how each
  state looks: the optimistic form, the waiting mark and its delay, Blocked and
  Unknown. The caller owns the domain's words, which content depends on
  confirmation, and the stale policy. The mute keys' shell helpers write outside
  their controller, with each flip marked yours through the OSD admission each
  makes next (C4.1a). harmony-menu's Notifications item and both DND wrappers
  route explicit intent through the notification service's DND controller.
- *Example:* Tailscale offers Disconnect after you request Connect, and the status
  reads "Connecting…" from that frame. The routing group is content the
  connection unlocks, so it appears only on the frame Connected is confirmed;
  while a disconnect is in flight it stays, Blocked, with "Disconnecting…" as the
  reason, until Off is confirmed.
- *Counterexample:* Connect is a command, not a two-state control: its face is a
  verb, so it keeps confirmed state. Bluetooth's pill takes "Connecting…" while
  the request runs, and Wi-Fi's current row keeps "Connected" on its line while
  the chosen row's line reads "Joining…". It becomes Disconnect only once the
  device is connected.

**Value** `native`

- *Rule:* a control shows confirmed state, including Off, and is never dimmed
  except in the unavailable form. The one exception is a two-state control you
  flip, whose face shows a state (a switch, a mode tile's state word, Audio's
  mute glyph): it shows your request from your press until the request settles.
  A control whose face is a verb (Connect, Lock, Record) keeps confirmed state
  and takes a progressive verb, even when it flips a two-state value.
- *Owner:* the controller supplies the value to show; the control draws it.
- *Example:* Keep awake shows the requested state. A separate error line
  reports when the idle lock could not be acquired.
- *Counterexample:* Capture's Record is a verb; Stop appears only once recording
  is confirmed.

**Pending** `native`

- *Rule:* a request of yours is pending from your press until it settles,
  whether it leaves on that frame or queues.
  - **A two-state control you flip is optimistic.** It moves to your request on
    your press (M2), carries no waiting mark and stays live. A second press
    changes your intent. The request in flight confirms the value it carried;
    once it settles, the controller sends your latest intent exactly once if it
    differs, so two presses in flight end at the original value after two
    writes, never one.
  - **Everything else keeps confirmed state while it waits:** selectors,
    commands with progressive verbs ("Connecting…"), readings and OSD-family
    members (O10). The old value stays at full paint, the control refuses a
    second press, and the waiting mark (M11) appears on the control you used
    only if the request is still unconfirmed after `t.pendingDelay`. A
    navigation is not a pending request of the control you used: that control
    acts on its frame and stays live, and what waits is the content (Unknown,
    after you navigate).
  - **When a service runs one write at a time,** a setting (a switch or a
    selector) changed while a write is in flight queues behind it as your latest
    intent, and is never refused. A queued switch moves on your press; a queued
    selector keeps its confirmed value. A command never queues: while one runs,
    its peers are Blocked. A choice in an open one-of-N list is a selector, not a
    command, so its peer options are never Blocked by a pending choice.
- *Owner:* the controller holds the queue and the replay; PopupPending owns the
  delay and the mark.
- *Example:* Tailscale's DNS switch pressed during an exit-node write moves at
  once and is sent after that write settles.
- *Counterexample:* Session's Lock is a command: a second press is refused, and
  after the delay it reads "Locking…" while its peers dim.

**A request leaves when its controller accepts it** `native`

- *Rule:* when the controller takes your request on your press and holds it
  behind a gate of its own (a debounce, a wait for the service to be idle), the
  request has left: its waiting mark counts `t.pendingDelay` from the press.
  Only a request held behind another write in flight is queued, and its mark
  counts from the frame that write settles.
- *Owner:* the controller says whether a request is in flight, queued, or held
  by its own gate; PopupPending owns the delay.
- *Example:* Dictation's Output chosen alone shows its three dots at 200ms,
  though the worker waits 500ms and then for dictation to finish before writing.
- *Counterexample:* Tailscale's exit node chosen while a DNS write is in flight
  is queued, so it keeps its value and shows no mark until that write settles.

**A restart blocks its peers** `native`

- *Rule:* when the write in flight restarts the service it configures, the
  service's other settings are Blocked instead of queued, from the frame the
  write starts until it settles, with the write's progressive verb, or a fenced
  restart's failure line, as their reason. A choice made before the write
  starts, while the controller still holds the request behind its own gate,
  joins that write. The controller declares which writes restart the service,
  and refuses a set that arrives while one is in flight.
- *Owner:* the controller declares and enforces it; the field owns the Blocked
  paint; the group owns the reason's line.
- *Example:* Output pressed while a Model change restarts Voxtype is refused,
  dimmed, with "Restarting dictation…" under the group.
- *Counterexample:* Tailscale's DNS switch pressed during an exit-node write
  queues: that write restarts nothing.

**Reads hold no write slot** `native`

- *Rule:* when a request only refreshes what a service reports (a Wi-Fi scan,
  Bluetooth discovery), it is a read. Commands and settings never wait for it,
  and a write may end it. Its command shows its progressive verb for as long as
  the service reports the read running, whoever started it, and refuses presses
  meanwhile, whether or not the service can stop the read. A stoppable read
  that a view started ends when you leave the view, so no stop verb is drawn. A
  read already running is not a failure. A read that a navigation starts
  follows Unknown, after you navigate: only a read with its own command
  (Refresh) carries a verb or refuses presses.
- *Owner:* the controller; the caller declares which requests are reads.
- *Example:* a network row pressed during "Scanning…" joins at once, and nothing
  reads "Waiting for scan to finish…".
- *Counterexample:* Bluetooth's Pair ends discovery before it starts: the write
  still does not wait, it ends the read.

**A navigation read waits for its chance** `native`

- *Rule:* when a navigation would start a read while a write is running or the
  read's controller is not current, the read starts on the first frame it can,
  once, provided you are still in the view. Until then its command is Blocked by
  the running write's progressive verb, or the region reads "Unknown" while the
  controller is not current. When the view does not draw the running write, that
  verb also shows, Quiet, in the status slot of the heading that holds the
  read's command (rule 1 at group scope), from `t.pendingDelay` after the
  write's press until the read starts. Re-entering the view always starts a
  read and never sends a stop.
- *Owner:* the controller holds the deferred read and drops it when you leave;
  the view says whether you are still in it.
- *Counterexample:* Refresh pressed while a Pair runs is refused, Blocked with
  "Pairing…": a press on a read's own command is not a navigation, and a command
  never queues.

**A newer request that makes the running one moot goes first** `native`

- *Rule:* when your new request would make the one in flight moot (a later
  choice in a one-of-N list, or a setting the caller declares removes its
  precondition), the controller stops waiting for the old request and sends the
  new one at once. If the old request is still waiting for you (a prompt), it is
  rejected and its draft cleared. The stopped request reports nothing, and
  anything the service completes anyway arrives as an observation. Other
  settings still queue as your latest intent.
- *Owner:* the controller; the caller declares which requests make which moot.
  Network and Bluetooth declare no setting that does.
- *Example:* pressing Café Lumen while Larkspur Attic is joining joins Café
  Lumen at once; the picker's peers are never Blocked by a join.
- *Counterexample:* Tailscale's DNS switch pressed during an exit-node write
  queues, because neither makes the other moot.

**An option row's progressive verb takes its status line** `native`

- *Rule:* when the control is an option row (the row is the option, a selector),
  its name never changes. After `t.pendingDelay`, its progressive verb replaces
  the status line within that line's slot, and the current mark ("Connected" on
  the line) keeps confirmed state: it reaches the new choice only when that
  choice confirms, and leaves the old one when a reading says the service left
  it.
- *Owner:* the row owns the slot and the delay; the caller owns the verb.
- *Example:* a Wi-Fi row's line reads "Joining…" at 200ms, and Refresh dims as
  Blocked on that frame.
- *Counterexample:* a closed selector has no status line, so its three static
  dots sit in its caret slot.

**Content the confirmation unlocks waits for confirmed state** `native`

- *Rule:* when content depends on a request's outcome, it keeps its confirmed
  form from your press until the request that decides it settles, and its
  controls are Blocked with the subject's status phrase as the reason, even
  though the control that asked has already moved. An optimistic press never
  blocks its peer settings, only the content its confirmation decides.
- *Owner:* the caller declares the dependent content; the controller says when
  the deciding request settles.
- *Example:* Tailscale's routing group appears only when Connected is confirmed,
  and native already removes it only on confirmed Off.
- *Counterexample:* Battery's power mode has no confirmation to wait for: when
  an API applies your choice locally and offers no confirmation (Battery's power
  mode, Audio's mute), the control shows the API's value, is never
  Pending and never travels back. This is the owner-accepted no-confirmation
  case, not the optimistic request rule. Audio's popup and bar bind the same
  native setter echo. Each mute press writes its inverse once, without a queue,
  replay or deadline. A setter that leaves the value unchanged reports "Mute
  was not confirmed." or "Unmute was not confirmed."; a later server disagreement
  is an external flip, with no failure line.
- Keep awake's switch and bar dot show requested intent immediately, without
  Pending or rollback. Its separate logind idle-lock holder confirms FD
  acquisition and reports acquisition/lifetime failures through the mode error
  line while retrying. Intent is not proof of effective idle suppression.

**Blocked** `native`

- *Rule:* a Blocked control is dimmed, with its reason nearby, only while
  another operation holds the service or a request of yours decides what the
  control depends on. The reason is that operation's progressive verb, an open
  prompt from it, or the subject's status phrase. Blocked paint appears on the
  frame its reason does: a peer of a running command refuses presses from the
  request's frame but dims only when the verb appears after `t.pendingDelay`,
  or when a prompt from that request arrives if sooner, so a confirmation inside
  the delay shows neither. Content blocked by a status phrase dims on your
  press, because the phrase appears then.
- *Owner:* the controller says what holds the service; the component owns the
  paint; the caller places the reason.
- *Example:* while Network's Disconnect runs, the picker's rows, Refresh and the
  row menus' items are its Blocked peers.
- *Counterexample:* a selector's peer options are never Blocked by its own
  pending choice.

**Unknown, by source and after you navigate** `native`

- *Rule:* "?" or "Unknown", and nothing derived from it is claimed. A two-state
  control whose value is unknown is not optimistic: it refuses presses until
  the value is known. When a surface shows facts from more than one source, a
  fact reads Unknown only while its own source is not current, a control fed by
  a current source stays live, and the header says Unknown only for the source
  that feeds its artwork. When two current sources disagree, the writer's
  reading wins, and facts that need them to agree read Unknown until they do.
  When you navigate to content a reader has not delivered, or its reader
  restarts while it shows, the content is what waits: the control you used acts
  on that frame and stays live. A confirmed snapshot held in memory shows
  unmarked; otherwise the content's known frame shows with nothing derived from
  it, and after `t.pendingDelay` the waiting mark stands in its first status
  slot until the read settles. No loading prose. A capability checked only at
  run time (Sleep) is not Unknown: it renders normally until an attempt learns
  otherwise.
- *Owner:* the domain's view model maps each fact to its source; the reader owns
  the request, its deadline and the held snapshots; the component owns
  Unknown's form; PopupPending owns the delay and the mark.
- *Example:* with the Wi-Fi controller restarting and Ethernet up, Ethernet
  stays intact and Wi-Fi reports unknown status. › to a month with nothing held shows Calendar's grid and
  day headings at once, with the dots in the first heading's slot at 200ms.
- *Counterexample:* Battery has one source, so it falls back as a whole to
  "Battery · Unknown". Audio's output selector puts the mark in its own caret
  slot, because the value it shows is what waits.

**Never ready means unavailable** `native`

- *Rule:* when a WirelessController helper (Wi-Fi's or Bluetooth's) exits before
  any ready reading since its last start, the controls it feeds are unavailable,
  not Unknown: they hide, one Quiet line names the loss ("Bluetooth controls
  unavailable"), and the domain's settings handoff takes the slot of the command
  it replaces, in that command's form. The form holds across retries, and the
  first ready reading clears it. A controller that had been ready and whose
  helper exits is Unknown while its restart runs; if the restarted helper exits
  before a ready reading, it is unavailable from that exit.
- *Owner:* the controller publishes a sticky `unavailable` flag, set on such an
  exit and cleared on the next ready reading, with its retry unchanged; the view
  maps it to the form; the caller owns the words.
- *Example:* with the Bluetooth helper failing at every start, Bluetooth shows
  Quickshell's connected devices as readings, then "Bluetooth controls
  unavailable", unchanged across retries.
- *Counterexample:* Calendar's reader feeds no controls: its restarting helper
  is Unknown, and it becomes "Events unavailable" only after three consecutive
  starts with no reply. Dictation's worker follows an optional group's presence
  instead, because its empty reading cannot say which fields exist.

**Unavailable** `native`

- *Rule:* said once, with dependent controls hidden. When the source names what
  is missing (zero adapters), say it once as a Quiet line where the missing
  capability's content would be, naming the thing ("No Bluetooth adapter"),
  with no header status. When the source can say only that a whole surface's
  capability cannot be used, a status line says "Unavailable" once and the
  body holds nothing that depends on it. When only one group or some controls
  lose their source, say it once as a Quiet line in that place and leave the
  header alone.
- *Owner:* the domain's view model says which; the header and the list own each
  form; the caller owns the words.
- *Example:* Bluetooth with no adapter: "No Bluetooth adapter" without a
  power action; a lost Dictation worker says "Dictation unavailable."
  under the group's trigger.
- *Counterexample:* no usable default device does not mean no devices.
  Keep the selector available when it offers a choice.

**An unavailable control** `native`

- *Rule:* when a control's own source is current but a condition outside
  Harmony refuses its setting, the control stays in place in its unavailable
  form: its known value, blocked paint with no "?", no press, the condition said
  once nearby (the status phrase) and, where something on the system can lift
  it, a pointer to where (Needs action). It is the one dimmed value.
- *Owner:* the control component owns the form; the caller owns the condition
  and the pointer.
- *Example:* Tailscale's More settings is unavailable while disconnected.
- *Counterexample:* a switch whose controller is restarting shows "?" and
  refuses presses, because its value is not known.

**Empty** `native`

- *Rule:* when a collection's source is current and holds nothing, say so once,
  in the place its first item would take, as a fragment that names the kind.
  While a read that would refill it runs with nothing held, say nothing; the
  read's command carries its verb. Never Blocked paint, never dimmed. Commands
  that act on the members leave with them; commands that refill the collection
  stay. A surface that exists only to show its members has no empty form: with
  none it leaves, and its entry goes. When the source reports the capability
  itself absent, or cannot be read, that is Unavailable, and every collection
  that depends on it hides with its heading, so no empty line sits beside "No
  Bluetooth adapter". Unknown claims nothing, emptiness included.
- *Owner:* the list owns the form and the place; the caller owns the noun and
  says whether its source is current.
- *Example:* Network's picker reads "No networks found" after a finished scan
  and nothing while "Scanning…" shows; the notification list's empty state is
  its one strip, "No notifications", with no Clear all.
- *Counterexample:* Calendar's empty day keeps its heading and puts "No events"
  in the heading's trailing slot, because the day is the item. The tray popover
  never says "No apps": with no app, the tray module goes.

**Unsupported, and an optional group's presence** `native`

- *Rule:* an unsupported control is omitted. When an optional group depends on a
  capability, whether it shows is decided when the surface opens. A loss while
  open keeps the group's trigger in place: a capability that cannot be read says
  Unavailable once in the group's line with its controls hidden, and a source
  that is merely not current reads Unknown in place. The group is omitted only
  from the next opening, and an arrival while open waits for the next opening
  too.
- *Owner:* the surface owns presence and the line's place; the controller says
  whether its source is lost or not current; the caller owns the words.
- *Example:* Dictation's worker exits while the microphone popup is open:
  "Dictation unavailable." replaces the fields under the same trigger. Session's
  learned "unsupported" Sleep is omitted only from the next opening.
- *Counterexample:* Tailscale's routing group leaves on the frame Off is
  confirmed, because your own request decides it, not a capability learned.

**Needs action** `native`

- *Rule:* the known condition is stated once, with a pointer to where it gets
  fixed. An option in an open list that can be completed only outside Harmony
  stays listed and its status line states what it needs; its press hands off
  only when the handoff can complete it, and otherwise the row is inert, stays
  focusable and announces its line. An option nothing on the system can
  complete is omitted.
- *Owner:* the row owns the form; the caller owns the line and whether the
  handoff can complete it.
- *Example:* an unsaved eduroam reads "Enterprise · Needs a NetworkManager
  profile" and is inert until the profile is provisioned outside Harmony.
- *Counterexample:* a saved 802.1X network joins in place.

**Failed, one channel per subject** `native`

- *Rule:* the confirmed value stays, with a failure line beside the subject. An
  optimistic control travels back to it on `m.state` (M2), so it never ends up
  claiming success. When a controller reports outcomes for more than one
  subject, it reports each subject's failure in its own field, and a line shows
  and clears only on its own subject's outcomes.
- *Owner:* the controller's snapshot owns one failure field per subject; the
  caller maps each to its line.
- *Example:* Audio's device, mute and stream failures each take a line beside
  their subject.
- *Counterexample:* Session's five commands share one failure line under the
  list, because one request runs at a time and they are peers of one subject.

**Stale** `native`

- *Rule:* stale is a qualifier the domain owns. Network turns stale values into
  Unknown (`native`): failed relevant reads show Unknown and suppress the
  affected SSID and metrics, never stale details or "Last observed" prose.
  Calendar keeps its cached events: it says "Offline" once in the header's
  status, with no time, when a client is offline or a collection that owns a
  selected calendar is not connected; a collection awaiting credentials is
  Needs action ("Google needs sign-in", with Open Online Accounts); a failed
  read after a success keeps the snapshot with one
  error-ink line; a helper
  exit clears the snapshot. No copy says "as of" or "last updated".
- *Owner:* the helper reports each collection's state; CalendarState maps it;
  the menu draws it.
- *Example:* the owner's setup reads "October 2026" with "Google needs
  sign-in", then "Google events aren't shown." with Open Online Accounts.
- *Counterexample:* a stale signal level is no longer a fact, but a cached
  meeting still is, so Network and Calendar take different policies.

**Each fact once** `native`

- *Rule:* opacity never carries a state on its own, and each fact is said once
  per surface. The bar's marks may repeat what a popup says, but no surface says
  a fact twice. Two written exceptions: a relative-day word on a list heading
  ("Today · Thursday, Oct 8"), which places you in the list rather than restating
  a state, and a collision qualifier on an option row, which may restate the
  row's signal band only while two visible names match.
- *Owner:* the surface; the list owns its headings.
- *Example:* the 和 hint drops the Bluetooth and Tailscale summaries whenever
  their bar modules show beside it (native since 0.6b).
- *Counterexample:* " · Offline" on every Calendar day heading restates the
  header's status, so it goes.

### 8. Feedback never moves the next target `native`

- *Rule:*
  - A control reserves its widest state label.
  - Feedback that arrives later uses the subject's own secondary line, or one
    line after the subject or spanning its group, never inside one cell of a
    grid.
  - Regroup only on confirmation.
  - A surface reserves its largest silhouette and grows in whole rows away from
    its anchor; the row holding its commit never moves.
  - Layout jumps, except a disclosure you opened (M10). Nothing reflows under a
    pointer press on the items that would move, or while the pointer rests in a
    stack whose items arrive by themselves, and what the cue reveals never
    retracts while the pointer is inside the surface.
  - **A row holds while it carries something of yours:** your pending request,
    your prompt or your outcome line. It neither moves nor leaves until the
    request settles and the line clears, and the list's freeze also holds while
    a credential prompt, a row's menu or a Forget confirmation is open.
  - **A submitted prompt's space:** a prompt that keeps its draft stays in place
    through a submit, so the second click of a double-click lands on its verb,
    which refuses it. A prompt that leaves (a passkey commit, Cancel, Escape, a
    backend withdrawal) leaves an inert gap at its drawn height, validation line
    included, while the pointer is in the freeze zone, and the gap closes as a
    jump only when the pointer leaves.
  - **A settled row holds until you leave, and a hold never outlives its
    source:** when your request settles with a partial success that would move
    its subject to another view's list while the view stays open, the row stays
    with its outcome and its new command until you leave, and focus follows it.
    When the source listing the rows stops being current, held rows go with the
    rest and the region reads "Unknown". A success that removes the subject (a
    confirmed Forget) is not this case.
  - **A press that replaces what is under the pointer** (it enters a view,
    switches the month by an outside-month day, regroups its list on
    confirmation, or returns a one-decision sub-view): the second click of that
    press's double-click, within the platform's double-click interval, does
    nothing on the new content.
- *Owner:* the list owns reflow, the freeze and the holds; the surface owns the
  double-click guard; the controller says whether a request is live.
- *Example:* a nearby phone drops out of a rescan while its prompt is open, and
  its row, prompt and draft stay.
- *Counterexample:* validation under a field pushes content down, because focus
  and the next action are there. › keeps its place, so a double-click on it
  moves two months, as two presses on one control do.

**A readout reserves its widest value** `native`

- *Rule:* a readout whose text changes (a percentage, a count, a time) sits in a
  column as wide as its widest value and starts at that column's start edge; the
  control beside it keeps its width and its end at every value.
- *Owner:* the row owns the column; the caller owns the value.
- *Example:* the volume row reserves the width of "100%", so the track ends at
  the same x at 5%, 50% and 100%, and the percentage starts at the track's end;
  an unavailable value (the em dash) uses the same column.
- *Counterexample:* a label sized to its current text moves the track's end when
  "99%" becomes "100%".

### 9. Copy is a claim about state `partial: C4.2f`

- *Rule:* explain only consequences the control does not make obvious, only
  when the system guarantees them, and only at decision time or while degraded.
  Write fragments, never restating the control beside it. Labels are short and
  literal, without trailing ellipses (Pair device, Choose network, Custom),
  and a handoff's label names its
  destination. Navigation, disclosure, selection and mutation are different
  roles even when they share a button primitive.
- *Owner:* the caller owns the copy; the controller supplies the outcome codes
  the copy may claim.
- *Example:* "Forget this device? Pair it again to reconnect." appears at
  decision time and names a consequence you cannot see.
- *Counterexample:* Session ships without a consequence line, because "unsaved
  work may be lost" describes a possibility, not a guarantee.

**Links from content someone else wrote** `pending: C4.16d`

- *Rule:* when a command opens a link taken from content someone else wrote, it
  opens only an https URL on an allowlisted host (meet.google.com, zoom.us and
  *.zoom.us, teams.microsoft.com, teams.live.com, *.webex.com), with no userinfo
  and the default port, and names the service in visible text beside it.
- *Owner:* the reader that extracts the link validates it and sends nothing else
  from that field; the front end validates it again; the row shows the service
  word.
- *Example:* Join on a meeting row whose time line ends " · Zoom".
- *Counterexample:* Open Google Calendar opens a URL Harmony builds itself, and
  Network's Open sign-in page opens the probe's own plain-HTTP URL, never a
  Location the portal sent, so neither needs the allowlist.

### 10. Accent marks On; red marks what needs you; interaction is neutral `native`

- *Rule:*
  - **Accent** marks On and nothing else: confirmed On, your request for On on a
    two-state control you flip, and Tailscale's Connected dot.
  - **The attention red** (the palette's `attention` role, #F07083 by default,
    which a theme can change) marks something Harmony knows needs you, as a mark
    on its subject: a live recording, missed notifications, an app's declared
    attention on its tray cell and on the tray module. It means nothing else,
    and no other mark Harmony draws uses it.
  - **A hue is chosen for what it means where it shows.** A mark keeps a hue of
    its own when, in its place, that hue already names exactly that fact, its
    form tells it from every other mark there, and the fact also reads in
    accessible text. The list: the urgent workspace's amber outline (#e4c49e) on
    the workspace strip. Any other mark that needs you takes the attention red
    unless this list is amended.
  - **A red mark is a mark, not a paint:** a dot, a disc or an outline on its
    subject in a fixed place. It never fills a surface, a card or a command's
    background, and never colours text.
  - **The error ink** (#DE6E7C) is a second red with its own jobs: failure text
    and Battery's critical level. It is text or a fill, never a dot, a disc or
    an outline.
  - **Neutral:** hover, focus, highlight, levels, emphasis and selection among
    peers. Interaction feedback always brightens, never darkens. A raised
    object's shadow is part of its rest paint, not feedback: interaction may
    take it away (the tray tile goes down on press and stays down while its menu
    is open) but never grows it, because a growing shadow darkens what surrounds
    the target. Example: the tray tile (App-owned entries). Counterexample: a
    hover lift. Quiet text-only controls keep foreground feedback rather than
    becoming filled buttons; overflow hover is circular; continuous tracks stay
    neutral.
  - **Meaning lives in the role and the form,** never in hue alone. Turning
    accent off still works, and every mark that says something needs you
    carries its fact in accessible text.
  - **Other hues keep their own jobs** and never stand in for the attention
    red's facts: the bar's purple Do not disturb and green Keep awake, Battery's
    level bands, the urgent amber, and app art.
- *Owner:* the palette owns the attention hue as a named role beside On paint
  and the error ink. A listed hue is owned by the component that draws its one
  mark (WorkspaceButton for the urgent amber). Each mark's component owns its
  form and place; the caller owns only whether the fact is true.
- *Example:* the unseen dot is red on the bell, and the
  recording dot is red in the corner cluster: one meaning, told apart by form
  and place.
- *Counterexample:* a critical notification gets no red, though it needs you:
  the card is a surface, and its urgency is its lifetime (it stays until
  dismissed).
- *Selection and focus* `native`: selected rows take a neutral
  selected treatment and a right-side checkmark. Bind authoritative selection to
  observation or readback, never the latest request or the hovered row; local
  draft choices stay drafts. Keyboard focus is the neutral ring (Tokens), drawn
  after a key only, including on selected rows; focus never changes selection or
  dispatches actions, and pointer-driven returns never manufacture the ring. The
  popups' amber focus border becomes that ring.
- *The urgent workspace* `native`: it keeps its amber outline and gains
  ", needs attention" in its accessible name while urgent.

### 11. Text by job `native`

- *Rule:* there are four jobs: Identity, Heading, Content and Quiet. Adjacent
  styles among Heading, Content and Quiet differ in at least two of size, weight
  and brightness. Popups use one Heading style, which never matches its items or
  the status text. Commands use the Content size, and the compact form uses the
  Quiet size. OSD-family text is the same jobs × `osdScale` × s in the system
  font (Content 17px, Quiet 14px at s = 1). Notification cards, live and in
  history, instead use popup Content and Quiet sizes without `osdScale` or s:
  15px summaries and 13px body text, counts and actions. Card geometry and
  artwork retain their scale (owner, October 19, 2026).
- *Owner:* the text-role tokens own sizes, weights and inks; the caller names
  the job.
- *Example:* Bluetooth's "Devices · 1 connected" and Network's "Wi-Fi" take the
  Heading style, Quiet size at a heavier weight in ink, so a heading never reads
  as an item.
- *Counterexample:* surfaces with a single group (Battery) need no heading.

### 12. Geometry is owned, not written

- *Rule:*
  - Controls own their paint-to-hit-area offset, so placing one at a content
    edge puts its ink there (⋮, switch tracks, icon buttons, on both sides), and
    text edges are derived, never literal. The 32 lane stays for row carets and
    checkmarks.
  - Spacing is one of four relationships: attached, related, group or divided
    (Tokens). A label belongs to the control under it, so it names only that
    control: what follows a labelled control, unless it is a labelled peer of
    the same set, starts a new group (`native`).
  - Heights follow the number of content lines and the minimum target, with no
    minimum height beyond what the content needs.
  - Compositions write no numbers, durations, delays or curves (M7).
    OSD-family geometry derives from the strip's tokens (O8). The tray popover
    borrows the OSD material but not the strip's 1.1 grid: every size derives
    from one art size, `trayArtSize` (16, the bar's glyph box), with the popup's
    own spacings at s = 1: the tile or station is the art plus attached 4 a side
    (24), the cell the tile plus related 8 (32, the compact detail target), the
    frame's padding attached 4, the frame's corner the launcher's (16) and the
    well's and station's each 4 less (12, 8). So each 1px line (the tile's band,
    the well's hairline, the station's edge) lands on whole pixels at s = 1,
    which 39.6, 35.2 and 4.4 cannot, and a change of the art size moves every
    size and the dot with it. Example: the tray popover's cells (App-owned
    entries, the tray). Counterexample: the OSD's strip keeps the 1.1 grid,
    because its only 1px line is its frame's edge, on the frame's own
    whole-pixel bounds.
  - Related controls stay together; revealed content has its own spacing, and
    collapsing it leaves no phantom gap. Dividers separate meaningful groups,
    align with the content column without a second inset, and leave with their
    gap when a group empties. Feedback may use the frame margin only with at
    least 2px clearance from the surface edge. A scrolling list reserves its
    scrollbar in the margin, never by shifting its rows' trailing lane. Verify
    mapped label and paint bounds and actual glyph ink, not padding properties.
- *Owner:* PanelStyle.js owns the values; each component owns its offsets; the
  caller names relationships.
- *Example:* Audio's "Output device" label attached over its field, then the
  volume row a group below it.
- *Counterexample:* filled fields and pills keep their internal padding: their
  container meets the edge and their text does not. Flat command labels start at
  their content edge, while centred commands centre the whole text and icon
  group. A tunnel switch keeps its own hit target before the details chevron.

### 13. Names grow according to their role `native`

- *Rule:* a name that distinguishes otherwise identical controls wraps to two
  lines, with the distinguishing part first. List-row names stay on one line and
  cut off at the end, with the full name in a tooltip on the name and in the
  accessible name. Headers never clip. Tooltips wrap at their maximum width and
  never cut off. A tray cell's tooltip is the only place its app's text shows.
- *Owner:* the row, header and tooltip components own elision and wrap; the
  caller owns the name and its order.
- *Example:* two Bluetooth devices whose names cut off alike end their lines
  with the last two octets of their addresses.
- *Counterexample:* a closed selector cuts off on one line, because opening it
  shows the full names.

### 14. A surface must earn its existence

- *Rule:* a surface needs its own entry point that you actually encounter, and
  at least one decision or reading its compact form cannot carry.
- *Owner:* the surface's domain.
- *Example:* Do not disturb belongs to history and Keep awake to Controls.
  Neither needs its own popup. Errors appear under the affected switch.
- *Counterexample:* Battery is as small as Do not disturb, but its bar glyph
  cannot show the estimate or the power mode.

### 15. Rare things need a visible way in; muscle-memory things do not `native`

- *Rule:*
  - When you won't reliably remember a capability's shortcut, give it one
    visible way in: a pointer-reachable entry on Harmony's own surfaces, placed
    in this order: where its state is shown; otherwise inside the surface about
    its subject; otherwise in Controls' entry row, the shell's hub.
  - When its shortcut is already muscle memory, a pointer entry is optional:
    offer it as an opt-in, off by default, among the ordinary bar modules.
  - When the capability has state worth seeing at a glance, its entry shows it.
  - Shortcuts, IPC calls and launcher actions call the same action as the
    visible entry, including its confirmation.
  - Tooling calls (`notifications ready`, `notifications unseen`) need no entry.
- *Owner:* the action (one catalogue entry or one IPC route) owns behaviour,
  confirmation and state. Each entry owns only its glyph and the state it shows.
  The surface that holds the entry owns where it sits (rules 2 and 3).
- *Example:* The bar bell opens the notification list,
  carries the unseen dot and calls the same action as
  `notifications history`. Session has no bar button and no state, so it takes
  the entry row and calls the same action as `harmony-menu session` and IPC
  `session toggle`. The tray's attention is
  state worth a glance, so its way in is the tray module on the bar, with
  `tray toggle` as its keyboard twin. Calendar and
  Network keep their bar entries and gain keyboard twins, `calendar toggle` and
  `network toggle`, with no binding.
- *Counterexample:* the launcher (Super+Space) is muscle memory, so it has no
  button by default; `panel.launcherButton`, off by default, adds an ordinary
  bar module that runs the same `harmony-launcher`.
- *Decides:* when action rows reach the launcher (an owner-approved change,
  deferred), Lock and Sleep run through Session's controller, and Log out,
  Restart and Shut down open Session straight into their confirmation through a
  route such as `session confirm <id>`, where Escape dismisses Session.

### 16. Overflowing scroll edges fade, except in a select `native`

- *Rule:*
  - When a scroll region's content can scroll past its clip, it fades only the
    edges with content beyond them. The 16px popup ramp leaves the centre of a
    36px row clear; the launcher keeps 20px. Short viewports retain an opaque
    centre, and software rendering clips without a layer. Nested regions act
    independently, indicators stay outside the layer, and keyboard focus clears
    the frame's active ramp, clamped at scroll ends.
  - When a chooser is capped to a few rows and floats over other content (a
    select), it draws no ramp and peeks instead. With more than three rows its
    viewport is three and a half (`popupChoiceVisibleRows`, 126 for rows of 36),
    so half of the next row shows; when everything fits it is exactly its rows.
    The indicator still shows while you scroll, and a focused row is revealed
    with `ListView.Contain` and no inset. A 16px ramp covers nearly half of a
    36px row, so a hovered or selected band would fade to a smudge, and the
    controls behind the select would show through it.
- *Owner:* PopupEdgeFade owns the overflow test, the edges, the ramp and the
  fallback, over ListEdgeFade's mask; a region's file owns its Flickable.
  PopupChoiceList owns a select's cap and peek, so Audio's device list,
  Battery's profile list and PopupSelector inherit both. Content-sized
  selects have no cap or peek: they show exactly their rows,
  with no edge fade; if FloatingDropdown clamps them to their host,
  they scroll with PopupScrollIndicator
  and reveal keyboard rows with `ListView.Contain`, without an inset.
- *Example:* Audio's device list with twenty devices is 126px tall, three rows
  and half of the fourth, with no layer wherever it is scrolled.
- *Counterexample:* a region whose rows flow over the popup's surface or the
  wallpaper (Bluetooth's list, Calendar's agenda, the frame's viewport) still
  fades. Tailscale's account and exit-node lists draw no ramp but keep their
  shared row cap and half-row peek through PopupSelector.

## Motion rules

### M1. Motion is paint, never permission `native`

- *Rule:* when logical state changes (open, close, select, commit, expand,
  dismiss, invoke), apply it on that frame. Focus, input mask, ownership,
  dispatch, readback, close reasons, timers and text never wait for an
  animation. Only pixels may outlive a close, never input. Keyboard focus is
  requested once the first mapped frame has been submitted, which is also when
  an entrance starts, and the compositor decides when it takes effect.
  [native-v0.3.2: /usr/lib/qt6/qml/Quickshell/Wayland/_WlrLayerShell/quickshell-wayland-layershell.qmltypes:67-71;
  src/wayland/wlr_layershell/surface.cpp:185-206,243-244;
  read, not run; FD01, owner focus timing check V21]
- *Owner:* the component owns a paint amount from 0 to 1 and nothing else; the
  caller owns logical state, focus and resource lifetime.
- *Example:* PanelPopover's close closes its dropdowns and text menu, disables
  the content and empties the mask before its fade; ExpandingSection disables
  its content the moment collapse starts.
- *Counterexample:* Capture waits and polls the compositor before any helper
  runs. That is action safety owned by the handoff, not motion: nothing
  animates during it, and the opt-out never shortens it.

### M2. Readings jump; your own two-state changes move their indicator `native`

- *Rule:*
  - **Readings jump:** a level, value, slider position, readout, count, text,
    status phrase, glyph or failure line paints on the next frame.
  - **The control you flip moves on your press:** its paint blends on
    `m.state`, and a switch thumb travels on `m.state` while its track blends.
    A second press retargets from where it is (M6). A failure travels back on
    `m.state`, with the failure line on that frame.
  - **What shows only confirmed state moves on confirmation:** the bar and
    OSD-family members move on the frame that confirms your flip, from the form
    you last saw, and never invent a prior form.
  - **A standing indicator follows its value, whoever set it** `native`: when
    an indicator shows only confirmed state and draws one subject's two-state
    value as two forms of one mark, it moves between them on its own token
    whenever the confirmed value changes. Shown afresh, it starts from a form it
    has shown for that subject and moves once per appearance.
  - **A phase that a process you started drives** shifts on `m.shift`, in
    either direction.
  - **A motion you chose in a setting** follows that setting for every change
    (the workspace highlight).
  - **Your own** means a command you gave through any of its entries: the
    control, its binding, IPC or a launcher action.
  - **Instant:** a flip with no request of yours on a control (another program,
    a reload, a device); a confirmation of the shown value; moves into or out of
    unknown, partial, unavailable or disabled; a member's or reading's error
    form; membership in a one-of-N set from keys. When the same change already
    moves something, its indicator swaps on the frame: one change, one motion.
  - **A press that sets a selection** `native` blends on `m.state`
    only if that press moves nothing else; when it also replaces content, which
    fades in place, the membership swaps on the frame.
- *Owner:* the component owns the indicator's forms, tokens and gate (ready,
  known, enabled, and your press or its return). The controller owns the request
  and the value to show; the action layer flags a change as yours.
- *Example:* the OSD's mute morph opens only for a command, waits for readback,
  runs from the current amount and ignores repeated readings. The bar's audio
  mute paint blends for every native value flip, a device's included, by the
  standing-indicator clause. Native mute is the no-confirmation case: a setter
  echo is not proof of server success. In the popup the glyph swaps immediately,
  the button's fill and ink stay unchanged, and only the track's fill and thumb
  blend on `m.state` for your press. A key flip blends only when its OSD readback
  marks it yours before the native observation; a late mark moves nothing twice.
- *Counterexample:* a volume key changes a level you caused, but the level is a
  reading, so its fill jumps. The Audio popup's mute track is a control, so it
  jumps for a device's flip that the bar blends.

### M3. Frequency decides `native`

- *Rule:* when an input can arrive again before its feedback would finish (a
  key, autorepeat, arrows, volume keys, wheel notches, repeated dismissals), its
  feedback paints on the next frame. Keyboard focus and keyboard selection never
  fade. A two-state flip keeps its M2 motion in either modality. A nested layer
  opened from the keyboard appears on the next frame; one opened by the pointer
  keeps its fade. Only pointer hover and press fade. A whole surface keeps its
  entrance in either modality. Inside Harmony, autorepeat never replays an
  entrance, a travel or a morph, never commits, and never flips a two-state
  control.
- *Owner:* the component owns the gate (`PointerMotion.visualFocus`,
  `FloatingDropdown.entranceFadeEnabled`, the `isAutoRepeat` checks); the caller
  passes the modality that opened it.
- *Example:* launcher keyboard selection is instant while pointer selection
  fades; Capture ignores autorepeat Return and Enter.
- *Counterexample:* a popover opened by its key binding still fades and travels
  from the bar: it happens once per open, focus is already live, and the travel
  says where it came from.

### M4. One owner per appearance `native`

- *Rule:* when a whole surface maps or unmaps, exactly one layer animates it.
  The compositor owns it (`animation = "fade"`, no QML opacity) when the surface
  is stationary and maps whole; a surface that dims the screen is always
  compositor-owned. QML owns it (`no_anim`) when it needs direction from an
  origin, when its parts arrive and leave independently, or when an exit image
  would be harmful, and then it uses `m.enter` (`m.newsEnter` for notification
  arrivals) and never imitates the
  compositor's fade. `ignore_alpha` is 0 for the shadowless OSD/news fine-edge
  material, otherwise 0.5. News keeps `no_anim` for its QML-owned motion even
  while matching the OSD's alpha-aware blur (owner, October 19, 2026).
- *Owner:* the host owns the choice through its namespace; content never adds a
  second fade.
- *Example:* harmony-osd and harmony-launcher fade in Hyprland with no QML opacity;
  harmony-panel-popover is `no_anim` because QML travels it from the bar.
- *Counterexample:* harmony-capture is stationary yet `no_anim`, because a
  compositor fade-out would end up in the capture. Session has
  no QML surface entrance; V2 still checks the compositor's dim fade.

### M5. Motion names its origin `native`

- *Rule:* when a surface or view has a visible origin, its entrance says where
  it came from: a popover travels `m.travel` from the bar and its children
  inherit the direction; a list attached to its field reveals from the field's
  edge; a view that shows Back travels in from the trailing side, and Back
  travels in from the leading side. Content that replaces content at the same
  level, a layer that floats at its own trigger, and a screen-anchored surface
  fade in place, except new notification cards slide in from the screen's right
  edge on `m.newsEnter`. A nearby module switch in a fully open popover moves
  the frame between owners, adapting height and fading in the new content.
  A warm handoff between the cells of one grid is one tooltip whose text and
  place jump. Ordinary entrances move only paint; the input region follows a
  moving module frame, and a sliding notification's input region follows its
  card so it never covers undrawn space.
- *Owner:* one ContentEntrance that takes a direction owns the paint; the
  caller owns the revision key and its kind: deeper, back or replace.
- *Example:* Network's picker enters from the right and Back from the left.
  Tray submenus expand inline.
- *Counterexample:* Session's confirmation and Calendar's month grid and agenda
  fade in place on `m.content`, because they replace a view at the same level.
  Month navigation fades grid and agenda together by default; the comparison
  setting `appearance.calendarMonthFadeTogether: false` keeps the agenda opaque
  instead. It applies live and settles current motion. Selecting another day within that month retains its
  agenda content fade in either form.

### M6. Interruptions retarget, replacements restart, repeats do nothing, close wins `native`

- *Rule:* when a new target arrives mid-motion, a reversible amount continues
  from its current value; replaced content is dropped on that frame and only
  the incoming paint restarts; an identical or observation-only update restarts
  nothing; an item arriving while a sibling's identical entrance runs joins it;
  new input stops momentum and takes hold where the object is; a close beats a
  running entrance. No motion waits for another to finish.
- *Owner:* the component owns retargeting; the caller owns the revision key that
  defines a replacement.
- *Example:* the OSD morph runs from its current value; ExpandingSection
  reverses in place; reopening a popover mid-fade continues from the current
  opacity.
- *Counterexample:* switching to a different width or moving more than one
  standard popup width replays the entrance rather than crossing the desktop.

### M7. Durations come from the role ladder; compositions write none `native`

- *Rule:* when something animates, it takes its role's token (Tokens). Surfaces
  never write a duration, delay or curve. A package that cannot import the
  tokens keeps a synchronized copy, listed and checked, never tuned by hand.
- *Owner:* the PanelStyle.js motion block owns the numbers; the caller names
  the role.
- *Example:* shared components read the motion block, and the OSD morph reads
  `osdMorphDuration`.
- *Counterexample:* Voxtype's size change and dot timings are copies, because
  its package may not import panel files; they are listed as `m.shift` and
  `m.loop`. Calendar now uses the shared scroll hold; the launcher's local 180
  remains independent.

### M8. Easing by job `native`

- *Rule:* ease out (OutCubic) when something appears, gives feedback, travels or
  settles, or changes size because a process you started moved it. Ease in and
  out (InOutCubic) when a size change you caused can reverse in place.
  almostLinear belongs to the compositor alone; Linear to the loop and the
  workspace fade. Nothing overshoots or bounces, text never scales, and artwork
  scales only inside a silhouette morph.
- *Owner:* the component owns the curve; the caller never picks one.
- *Example:* ExpandingSection, the launcher card height and the OSD morph use
  InOutCubic; PointerMotion and every entrance use OutCubic.
- *Counterexample:* Voxtype's collapse is a size change, yet it eases out,
  because the daemon drives it in either direction.

### M9. Nothing moves that you did not cause `native`

- *Rule:* when a component is created, a host loads, a palette or setting
  changes, a reload re-emits state, or an observation arrives that no command
  caused, the new value applies at once, nothing opens and no motion replays.
  Three exceptions: an unasked arrival (a notification, but not one the server
  re-emits after a reload and marks `lastGeneration`) slides in from the right
  edge at full opacity on `m.newsEnter`, and moves nothing else (`native`, owner,
  October 19, 2026); motion you chose in a setting; and a
  standing indicator's two forms (M2).
  [native-v0.3.2: /usr/lib/qt6/qml/Quickshell/Services/Notifications/quickshell-service-notifications.qmltypes:37;
  src/services/notifications/qml.hpp:27-31; read, not run here, V-N reload check]
- *Owner:* the component gates motion on readiness and mixes colours from
  numeric amounts, so palettes never animate.
- *Example:* "No service-change signal opens feedback" in the OSD; observation
  updates never replay ContentEntrance.
- *Counterexample:* a clock publication, replacement or cross-screen relocation
  never replays an existing card's entrance. New live cards start their own
  slide without overlapping. Visible and overflow admissions are at least
  200ms apart and wait for any active entrance to finish.

### M10. Layout animates only where you opened space, and never under a pointer that is using it `native`

- *Rule:* when you open space at a spot (a disclosure, results growing under a
  query you typed), height and revealed opacity animate together on
  `m.disclosure`, reversibly, inside a host that already reserves the largest
  size. Live notification exits reserve their positions until clear, then
  surviving cards close the gaps together on `m.shift`. Other layout changes
  jump on the frame that confirms them. In a
  stack whose items arrive by themselves, nothing reflows while the pointer is
  in its freeze zone (the drawn items plus 16·s) or a menu hung from one of its
  items is open: arrivals wait undrawn and gaps stay until both end. The holds
  of rule 8 apply. Your own navigation is never frozen: a reply that fills
  content your navigation made Unknown applies wherever the pointer is, while a
  reply that refreshes content already current waits under the freeze.
  Notifications alone freeze over drawn cards, not gaps or an outside margin;
  press and open-menu holds remain. This is the owner's October 16, 2026
  exception for notification pop-ups and the list, not a change to picker rules
  or the cards-and-gaps input mask.
- *Owner:* the list, stack or surface owns reflow, the freeze and the holds; the
  caller owns what counts as a confirmation.
- *Example:* ExpandingSection animates height and opacity and reverses in
  place; the launcher card grows under your query inside a window reserved up
  front.
- *Counterexample:* a validation line pushes content down at the field you are
  in, yet it jumps, because it is feedback, not space you opened. Network's
  overview has no freeze, a stated limit.

### M11. Waiting is static, and only a request with no optimistic form shows it `native`

- *Rule:* a two-state control you flip carries no waiting mark. Otherwise the
  control is pending from your press: it refuses a second press, reports
  pending to assistive technology and keeps its old value at full paint. The
  mark appears only if neither a confirmation nor a failure has arrived within
  `t.pendingDelay`, leaves on the settling frame and never fades. One mark
  means waiting, three equal static dots: a labelled control's label becomes
  its progressive verb ending in "…" within its reserved width; an unlabelled
  control shows the dots alone in its mark slot (a selector's caret, Capture's
  Record glyph), on the slot's axis and never the text baseline, never in the
  attention red, never in a lane that can hold ⋮. It never animates. A
  subject's status phrase is not a control's mark: when your flip starts a
  transitional phase, the status takes that phase's verb on your press. Only a
  passive surface waiting on work with no measurable progress may loop, and
  every loop has a static form.
- *Owner:* the component owns the delay, the mark, its glyph and its slot; the
  controller owns the request's lifetime and deadline; the header, or the
  heading of the group the control governs, owns the status phrase.
- *Example:* Session's pending command reads "Locking…" after 200ms, and on that
  frame the others dim with it as their reason; a selector switching device
  shows the dots alone in its caret slot.
- *Counterexample:* Voxtype's transcribing pill is three looping dots: no
  control waits there, so the loop clause allows it, and it rests at its static
  form when animations are off.

### M12. What follows your hand is 1:1; what follows release is physics; gestures commit only light actions `native`

- *Rule:* a position or value that follows continuous input tracks it every
  frame with no easing or token, and observations do not move it while held.
  After release, momentum follows TouchpadScrollController's physics, outside
  the ladder and the opt-out. A gesture that would act commits only on release,
  when its projected end passes half the object; otherwise it returns on
  `m.settle`. A destructive action never commits from a gesture. Focus-reveal
  scrolling jumps.
- *Owner:* the component owns tracking, projection and release; the caller
  declares the action and how heavy it is.
- *Example:* touchpad pixels move the list 1:1 times its speed setting, and
  slider values never animate.
- *Counterexample:* the wheel glides, which looks decorative, but
  notches add to one destination and a reversal restarts from where the list
  is, so it never lags input. It is physics. News swipes are `native`.

### M13. Leaving is never slower than arriving, and holds never delay it `native`

Owner exception, November 29, 2026: confirmed notification-history clears slide
right at full opacity for 320ms InOutCubic per visible entry, staggered bottom-to-top
by 55ms from the clear action. Collapsed groups count as one entry; expanded
groups clear card-by-card. Offscreen entries add no delay. The empty state fades
in over 320ms InOutCubic only after removal completes. Reduced motion skips the
slides and stagger. Clear acknowledgement can hold outgoing content offscreen,
but does not restore it between the animation and removal.

- *Rule:* when a surface or item leaves, its input, focus and ownership go on
  that frame. Its exit is no longer than its entrance and starts on that frame:
  the compositor's leave, the mirrored `m.enter` fade, a notification's
  `m.newsExit` slide, or nothing. Notification timeouts slide out to the right
  at full opacity; manual dismissal does likewise by default, with a live
  slide/fade preference for manual exits. Policy holds retain their fade.
  Nothing applies when an exit image would be harmful, when focus returns to a
  trigger, or when the leave is an observation no command caused other than a
  notification timeout. A passive or
  self-arriving surface's hold restarts on every counted event and pauses while
  the pointer is inside it.
- *Owner:* the component owns the hold and the exit; the caller owns which
  events count and how long the hold is.
- *Example:* the OSD unmaps 1200ms after the last event; dropdowns close on the
  frame and return focus to their trigger.
- *Counterexample:* the OSD is passive, so the pointer never pauses its hold; a
  news card takes pointer input, so its hold does pause.

### M14. The opt-out finishes motion without losing meaning, from one source `native`

- *Rule:* when reduced motion is on, every decorative animation completes to its
  target on that frame and dispatches nothing. Travel becomes 0,
  the level OSD is recreated under its `-static` namespace, and loops
  take their static form. Functional motion, holds, the pending delay and safety
  timing are untouched. Follow the desktop appearance portal; the
  `HARMONY_REDUCED_MOTION=1` override also works without a portal.
- *Owner:* the component owns finishing early; `MotionPreference` supplies
  the session preference. The greeter uses only its own environment.
- *Example:* ExpandingSection completes both animations and rebinds; the OSD
  recreates its host as harmony-osd-static.
- *Counterexample:* mirroring Hyprland's `animations:enabled` was rejected: the
  screenshare optimizer flips it with a keyword batch, which a mirror would miss
  or race.

## OSD-family rules

### O1. Membership and material

- *Rule:* a surface is an OSD-family member when it is screen-anchored, does not
  dim the screen, exists for a moment (one event, process, quick decision or
  arrival), and is about one thing (no header, scrolling or navigation). A
  member takes the family material unchanged: `PopupStyle.osdSurface` (popup
  RGB darkened by 1.18, alpha 0.75) with a 1px `osdEdge` at 0.10; no shadow,
  glow, halo or title; the size boost s from its own device pixel ratio, with
  content at `osdScale` 1.1 × s; a stadium for a single row, and the strip's 22·s
  end radius when taller.
- *Owner:* PopupStyle, `OsdPlacement.sizeBoost` and each member's layer rule own
  material, shape and scale; the caller owns only the content.
- *Example:* harmony-osd and the Voxtype strip.
- *Counterexample:* the launcher shares the 0.75 surface and the edge, but it
  dims the screen and scrolls, so it keeps its radius and shadow. The tray
  popover hangs from its bar module, so it is a popover, not a member: it
  borrows the family's material, not its shape, at the popup's compact sizes at
  s = 1, derived from one art size (rule 12), with squircle corners of radius 16
  and, behind each cell's art, a lit tile in the material's own colour
  (`osdSolid` shaded down, on the bar's contact shadow) or, under
  `appearance.trayBacking` "well", one `osdSolid` well with a station per cell;
  the frame keeps no shadow, glow or halo, and the tiles' contact shadows are
  the only shadow inside it.
- The keyboard shortcut reference also borrows the OSD material without being
  a member: it is a summoned, filterable reference surface with whole sections
  in balanced columns, sticky section headings, and no overall title. It takes
  the decision input contract and dismisses without executing a listed action.

### O2. The class follows who started it and what comes next `native`

- *Rule:* **Event:** it answers your own command, has no follow-up, and its
  reading fits one strip line. **Process:** it mirrors a live reading of a
  process you started. **Decision:** you summoned it to choose and commit.
  **News:** everything else. A sender that can choose sends events through the
  OSD's custom message and news through notifications.
- *Owner:* the sender owns the class; the event, decision and news surfaces own
  the presentation.
- *Example:* "Touchscreen disabled" is an event; "Screenshot saved" carries an
  image and an action, so it is news. The media router's confirmed play, pause,
  stop or changed-track answer is an event: filled state artwork alone,
  centered in the mute-sized pill at the mute icon's scale. No media title or
  progress track is displayed. Only an explicit key command presents;
  unconfirmed readback and passive player changes stay quiet. The live wrapper
  routes media keys through this confirmed feedback path; native-off calls keep
  SwayOSD's feedback. Confirmed Caps Lock, Num Lock and Scroll Lock events use
  a key-specific glyph and an explicit on/off reading.
- *Counterexample:* a delayed notification answers a command you gave minutes
  earlier, but it must survive being missed, so it is news.

### O3. Input follows the class `native`

- *Rule:* events and processes are passive: an empty input region, no keyboard
  focus, no grab, Ignore exclusion, never revealing or restacking the bar. A
  decision enables keyboard focus after its first mapped frame, with an input
  region covering its painted parts and the gaps between them. Session holds
  a native grab until dismissal so pointer movement cannot take Escape away.
  Bar popovers also grab keyboard and pointer input, admitting Harmony's
  bars so clicks can still switch modules. Clearing the grab dismisses the
  popover. The keybind sheet grabs input while editing its filter, not while
  reading. Pointer-following surfaces take an initial grab on keyboard openings
  once the compositor press observer is armed, then hand focus back on pointer
  movement. News takes pointer input on its drawn cards only, never keyboard
  focus or a grab, and every action it offers is a Harmony IPC call. A member
  never changes class while mapped.
- *Owner:* the component owns the mask, focus mode and grab per class; the
  caller declares the class.
- *Example:* OsdSurface is passive; CaptureSurface is a decision.
- *Counterexample:* mako cards take clicks but reach the keyboard only through
  bindings, and news keeps exactly that split.

### O4. Place by class `native`

- *Rule:* an event takes the OSD anchor (centred, its centre at 0.9 of the
  screen height). A decision takes the stage, a stack of slots above the anchor
  at related spacing, slot 1 ending 8·s above the OSD's largest shape. A process
  takes the band under the bar. News takes the news corner under the bar's
  right end, its right edge at `panelEdgeInset`, its top 12 below the bar's
  reservation, stacking away from the bar. The screen is the explicit one, else
   the focused one, else the first. News and notification history add 12 logical
   pixels to their usual right/top offsets so their borders do not align with
   ordinary windows (owner, October 19, 2026). Each arriving notification moves the whole
   live news stack to that screen, including arrivals coalesced into an existing
   card. Focus changes alone do not move it (owner, October 19, 2026).
- *Owner:* OsdPlacement.js owns the bands and the slot arithmetic; the caller
  names its class.
- *Example:* the OSD sits at 90%; Voxtype sits under the bar.
- *Counterexample:* a live screen recording gets no process member, because
  anything on screen would be recorded, and the bar's dot already says it is
  live.

### O5. One member per slot, the anchor never moves, popups cover news `native`

- *Rule:* the OSD anchor never moves or yields. Each decision row takes its own
  stage slot. Panel popups render above news: covered cards stay painted,
  arrivals continue and timed holds keep running. While the
  notification list is open live cards yield to it. When you open the native
  screenshot selector, already visible live notifications and
  history stay in the frozen frame. The screenshot preview always yields.
  `notifications.includeInScreenshots: false` also makes live cards and history
  yield before the frame is captured. A protected member never moves.
- *Owner:* a per-screen band registry in the primary panel arbitrates; members
  declare their class and painted rectangle.
- *Example:* Controls covers the intersecting part of a notification rather than
  hiding its entire card. Pressing Print can capture the visible part. The
  notification list still suppresses live cards.
- *Counterexample:* Voxtype runs in its own host and cannot join the registry;
  geometry alone keeps it clear.

### O6. Silhouette shows the state; readings stay in place `native`

- *Rule:* when a member's indicator is its whole silhouette, its state changes
  the silhouette around a fixed centre inside a host that reserves the largest
  shape (M2 applied to a member): a two-state flip morphs on `m.morph` once
  readback confirms it, a phase of a process you started shifts on `m.shift`,
  and a move into unknown or error takes the new shape on that frame. A member
  needing more rows grows in whole rows away from its anchor, and the row
  holding its reading or commit never moves. Readings within one state jump.
- *Owner:* the component owns the shapes, the morph, its gate and the reserved
  host; the caller owns only the confirmed state.
- A plain-text reading fits its label up to the level strip's width. A text
  update within the same visible hold resizes around the fixed centre on
  `m.morph`; a fresh show uses the fitted width immediately.
- *Example:* a mute key morphs the OSD strip to the pill once readback confirms
  it; Voxtype shrinks to its transcribing pill around a shared centre.
- *Counterexample:* zero volume is a reading, so it keeps the strip.

### O7. Lifetime follows the source `native`

- *Rule:* an event holds `hold.osd` after the latest event, restarts on each and
  replaces itself in place. A process shows exactly while live, and stale live
  data clears after `stale.live`. A decision lives until commit, dismissal or an
  outside press. News lives as the sender declares: critical or a timeout of 0
  until dismissed; otherwise a positive timeout wins; otherwise 5000ms.
  `transient` leaves the notification list once it ends and never counts as
  unseen; it is listed while live, and
  `resident` keeps it after an action.
- *Owner:* the component owns timers; the sender owns urgency, timeout and the
  two hints.
- *Example:* battery-monitor's critical "Time to recharge!" stays until
  dismissed though it asks for 30s.
- *Counterexample:* a short sender timeout wins even below Harmony's default,
  and only a pointer pause can lengthen it.

### O8. One reading, no chrome, neutral ink `native`

- *Rule:* a member's content is [artwork] then [one reading]: a level mark where
  a level exists, otherwise text, or one row of peer commands. It never has a
  title, header, app name, number on a level or invented level. Ink is
  `PanelStyle.foreground`, `PanelStyle.secondary` for a second text job, and the
  error ink only on a failure line. The only hues are a switch's On paint,
  attention red and a subtle accent tint for sender-reported notification
  progress. Geometry derives from the
  strip: height 44, artwork box 24.2 at x 13.2, reading from x 50.6 to the
  17.05 right inset, a 4.4 concentric inset for targets, a 9.9 vertical artwork
   inset. Live and listed notification cards share a width of 380·s
   (`notificationCardWidth`). Their action overflow sits at the trailing
   reading edge and keeps the floating menu's fill and edge, without a shadow.
   Attachment previews leave 20·s above and 12·s below between content rows.
   Progress tints the card background from left to right without adding a row
   or changing the text, artwork or border. Notification artwork
   uses a smaller 20·s box, centred in the original artwork lane and vertically
   centred on the summary/dismiss header band, regardless of body height; wide
   artwork centres within that box.
   Live overflow shows rounded, receding edges. Scroll to unfold the next
   card from its edge, not from the side. Unlike a square history group,
   this stack spans sources and has no group heading or click-to-expand action.
   Its dismiss glyph is 16px within a 24px target
  and hover circle, both without extra scaling, centred vertically on the
  summary line (owner, October 19, 2026).
- *Owner:* the component owns the anatomy, the ink and the geometry tokens; the
  caller supplies artwork and reading.
- *Example:* the volume strip is [speaker][track]; "Touchscreen enabled" is text
  because no level exists.
- *Notification disclosure:* a body longer than its two-line preview gets an
  explicit caret beside the second line, below ×. It expands/collapses the full
  body without an extra command row or hover expansion. The caret stays put;
  × only dismisses. Covered/truncated messages never open a full-body tooltip.
  Growth/shrinkage and the extra text's fade share `m.disclosure`; header and
  preview lines stay opaque, with reversal from the current reveal amount.
- *Counterexample:* a news card carries up to four rows, because its reading is
  a message you may act on, but it still has no app name, timestamp or urgency
  paint, and a critical card is not red.

### O9. Late results go by class, never by reopening a focus-taking member `native`

- *Rule:* when a decision's task fails while its own tool is still in your
  hands, reopen the member on the same screen with its draft intact and one
  state fragment. When the work then runs unattended and its result arrives
  after you moved on, report it by class: an event for a one-line answer,
  otherwise news. Never reopen a focus-taking member on its own initiative.
- *Owner:* the task's controller routes results; the caller owns the phase.
- *Example:* a capture helper failure reopens the pill on its screen with its
  mode.
- *Counterexample:* stopping a recording finalizes after Capture has closed, so
  a stop failure is news plus the Controls row's error, never a reopened strip.

### O10. Truthful arrival `native`

- *Rule:* a member shows only the confirmed value of a hardware or service
  reading. Passive service changes never open a member, and an unconfirmed read
  stays quiet. A state that cannot be confirmed is said once as Unknown, and
  every command derived from it is blocked with that reason. Sender text is
  shown as sent. A member never shows a requested value; it may mark your
  request pending while keeping the confirmed value.
- *Owner:* the component owns the gating; the caller owns the confirmation.
- *Example:* the volume OSD appears only after its ticketed readback; Stop
  exists only while recording is observed active.
- *Counterexample:* a notification opens without any command, by definition,
  yet a listed entry offers no actions once its live notification is gone.

### O11. A summoned view of what members showed is a surface, not a member `native`

- *Rule:* when you summon a view that lists what members showed or show, it is a
  summoned surface: it takes the decision input contract, sits in its members'
  place and extends from there, lives until you close it, run a default action,
  press outside or open Session or Capture. Panel
  popups cover the list without closing it or resetting its scroll/focus state.
  It draws each item with the
  members' own component and material, adds no overall title or header, and groups
  notifications by source. Sources sort by their newest entry, newest first
  within each. Collapsed sources show the newest card above visible stacked
  outlines. Clicking the card or exposed stack expands
  it without invoking a default action. Explicit card commands remain independent.
  Expanding drops
  older cards down from beneath it; collapsing brings them back underneath, at
  full opacity, over `m.disclosure`. Reversals retain their current positions;
  animation opt-out snaps. The list also adds received times, the red missed mark
  and one content-sized
  floating Clear all command below the entries, without a full-width backing.
  Its members yield to
  it on every screen, and it takes their arrivals.
- *Owner:* the card component owns anatomy, material and per-card gestures; the
  list owns grouping, source disclosure, scoped clear confirmation, order, focus,
  scrolling, the time lane, read-only entries, the footer and Clear all; the server
  owns liveness and expiry. Timeout retention is unchanged by grouping.
- *Example:* the notification list, opened by the bell or
  `notifications history`.
- *Counterexample:* `notifications restore` brings back one read-only card that
  takes no keyboard and never scrolls, so it stays a news member.

## Tokens

### Motion

Shared components read these from the `components/PanelStyle.js` motion block;
compositions name the role, never the number (M7).

| Role | Value | Variable | Status |
| --- | --- | --- | --- |
| `m.press` | 40ms, OutCubic | `pressMotionDuration` | `native` |
| `m.hover` | 80ms, OutCubic: hover, press release, a tooltip's fade | `hoverMotionDuration` | `native` |
| `m.enter` | 100ms, OutCubic: QML-owned fades and depth travel, including the manual notification fade option | `popupMotionDuration` | `native` |
| `m.barSlide` | 150ms each way: the fullscreen bar slides down from the top edge (OutCubic) and back up (InCubic). Input follows the visible height on entry and returns to the top pixel immediately on exit. | `barSlideDuration` | `native` |
| `m.newsEnter` | 250ms, OutQuad: new notification cards slide from the right edge, no opacity entrance | `notificationEnterDuration` | `native` |
| `m.newsExit` | 200ms, OutCubic: timeout/default dismiss snapshots slide to the right edge; manual fade remains selectable | `notificationExitDuration` | `native` |
| `m.travel` | 4px, paint only | `popupMotionOffset` | `native` |
| `m.content` | 120ms, OutCubic: replacement at the same level | `contentMotionDuration` | `native` |
| `m.state` | 120ms, OutCubic: two-state blends, thumb travel | `stateMotionDuration` | `native` |
| `m.disclosure` | 180ms, InOutCubic: space you opened | `disclosureMotionDuration` | `native` |
| `m.settle` | 180ms, OutCubic: a released gesture returning | `settleMotionDuration` | `native` |
| `m.morph` | 240ms, InOutCubic: a member's silhouette morph (protected) | `osdMorphDuration` | `native` |
| `m.shift` | 140ms, OutCubic (Voxtype's synchronized copy, protected) | voxtype/HarmonyStrip.qml | `native` |
| `m.loop` | opacity 0.35 to 1 and back over 300ms each, 120ms stagger, Linear; static form 0.45/1/0.45 (protected) | voxtype/HarmonyStrip.qml | `native` |
| `m.workspace` | 80ms by default, user setting 0 to 1000; fade, slide or none (protected) | `workspaceAnimation`, `workspaceAnimationDuration` | `native` |
| `compositor.in`, `compositor.out` | 179ms and 139ms, almostLinear | Hyprland `fadeLayersIn`, `fadeLayersOut` | `native` |

Components write `Easing.OutCubic` and `Easing.InOutCubic` inline; almostLinear
is the compositor's alone. Retired: CSS `ease`, spinners and the dotted ring,
chevron rotation, Calendar's private scrollbar fade, TrayButton's drawer, and
mako's slide once mako is gone.

### Timing that is not motion

These decide presence, permission or physics. Slowing motion never changes
them, and the opt-out never touches them.

| Name | Value | Variable | Status |
| --- | --- | --- | --- |
| `t.pendingDelay` | 200ms before the waiting mark appears and blocked peers dim | `pendingDelay` | `native` |
| `t.tooltip` | popups only: 750ms on hover, then a fade on `m.hover`; the next frame on keyboard focus, except focus the popup moves itself, which shows none until focus moves on; hidden on press, leave, blur and while its item's menu is open; a warm handoff between cells of one grid | `tooltipDelay` | `native` |
| `t.barHint` | 1500ms of stationary hover; no warm handoff, no keyboard grab. Suppress while pressed, reordering or using a popup. | `panel.hintDelayMs` | `native` |
| `t.scrollHold` | the scroll indicator shows on the frame scrolling, hover or drag starts and hides 450ms after the last activity | `scrollIndicatorHold` | `native` |
| `hold.osd` | 1200ms after the latest event | OsdState.qml | `native` |
| `hold.news` | the sender's tags (O7) | Notifications.js, NotificationState.qml | `native` |
| `stale.live` | 250ms | Voxtype's theme | `native` |
| `f.scroll` | touchpad 1:1 × speed with momentum; 220ms wheel glide, 48px in popups, 96px in the launcher, 84px in the stdin picker, 240px in notification history | TouchpadScrollController.qml | `native` |
| `f.swipe` | projected end = offset + 0.4s × velocity; commit past half the card | NotificationCard.qml | `native` |
| `safety.captureHandoff` | unmap, wait 120ms, poll the compositor's layers; a 600s helper deadline | CaptureSurface.qml, capture_menu.py | `native` |

### Text

| Job | Size, weight, ink | Variable | Status |
| --- | --- | --- | --- |
| Identity | 18px regular, foreground | `popupCompactHeaderTextSize` (later `identitySize`) | `native` |
| Heading | 13px, weight 600, foreground | `groupHeadingSize`, `groupHeadingWeight` | `native` |
| Content | 15px regular, foreground | `primarySize` (later `contentSize`) | `native` |
| Quiet | 13px regular, secondary | `secondarySize` (later `quietSize`) | `native` |

The Heading weight is a preference the owner may revisit, and its rendering in
the system font is a native check.

### Spacing

| Relationship | Value | Use | Status |
| --- | --- | --- | --- |
| attached | 4 | text that belongs to one control or name, a label over its field, and one subject's reading rows | `native` (`spaceAttached`) |
| related | 8 | siblings in a group, and revealed content under its trigger | `native` (`spaceRelated`) |
| group | 16 | between groups, and from header to body | `native` (`spaceGroup`) |
| divided | 16, rule, 16 | a divider centred in a boundary, replacing the group gap | `native` (`spaceDivided`) |

Labelled controls own their label gap. Session's modal profile may scale these
values but adds no relationship; Calendar's grid gutters are internal to the
grid.

### Paint and settings

Use semantic Zenbones defaults through validated `appearance.popup` settings,
not literal colours in domain layouts (`native`). Accent emphasis is
configurable (`appearance.popup.accent.enabled`) and enabled by default.
`PanelSettings.qml` watches the settings file, debounces reloads and applies a
complete validated snapshot; invalid or unreadable settings keep the last valid
snapshot (defaults before the first valid load) and log diagnostics. A theme
engine can generate that contract without a second parser or daemon. See
[settings fields and validation](README.md#live-configuration) and `Settings.js`.

| Role | Value | Where | Status |
| --- | --- | --- | --- |
| On | the configured accent | `PopupStyle.activeBackground` | `native` |
| Notification progress | configured accent, or foreground with accent off, at 16% opacity (14% on light) | `PopupStyle.activeBackground` | `native` |
| Priority | provisional #5F5953, hover #69635C, pressed #746D66, distinct from On with accent on and off | palette `button.priority*`, `PopupStyle.priorityFill` | `native` |
| Neutral fills | rest #34312E, hover #3E3B37, pressed #48443F, each brighter than the last | palette `button` | `native` |
| Attention | #F07083 | `appearance.popup.attention.color`, `PopupStyle.attention` | `native` |
| Error ink | #DE6E7C | `PopupStyle.error` | `native` |
| Focus ring | 2px rgba(238,241,238,0.78) at offset 2, inset 1 in clipped lists, after a key only | `focusRingColor`, `focusRingWidth`, `focusRingOffset`, `focusRingInset` | `native` |
| Scroll-edge fade | 16px popup ramp (none on a select), 21px launcher ramp, software clipping | `PopupEdgeFade`, `ListEdgeFade`, `scrollEdgeFadeSize` | `native` |
| Family material | `osdSurface`, `osdEdge`; `osdSolid` #1c1917 for the tray's tile face and well | `PopupStyle` | `native` |

Priority, hover, press and the error ink are provisional until the palette
pass. Settings keys the rules name: `panel.launcherButton` (`native`), `appearance.trayGlyph`,
`"layers"` or `"circle"` (`native`), `appearance.trayBacking`, `"tile"`
or `"well"`, default `"tile"` (`native`),
`appearance.popup.attention.color`
(`native`) and `network.captivePortalCheck`, default false
(`native`).

### Geometry, rounding and opacity

All `native`:

| Role | Value |
| --- | --- |
| Frame | equal margins, normally 16px; Session 20px |
| Content column | 328 in a 360 popup |
| Switch | 44px hit target, independent of track and thumb paint |
| Compact detail action | 32px minimum target, 28px pill paint |
| Larger desktop control | 6px corners; not a global replacement for legacy control geometry |
| Outer surface | 8px corners, gated by live `appearance.roundedCorners` |
| Row carets and checkmarks | the 32px trailing lane |

Rounding changes paint, not dimensions or input targets. Geometry, opacity,
blur, artwork, bar metrics and semantic dots stay independent of palette
changes, except the attention red, which is the palette's `attention` role
(`native`). The popup surface defaults to 96% opacity with fully
opaque content; Session stays opaque. List tint keeps its independent 60%
default. The OSD and the launcher stay at 75%, and the bar at 50%. Desktop
sliders and switches have rounded paint with independent hit geometry and share
the light thumb and the neutral track palette; legacy square roles, launcher
and OSD silhouettes, icon contours and semantic dots stay separate.

The tray popover's sizes derive from one art size, `trayArtSize` 16, the bar's
glyph box: the tile or station is the art plus 4 a side
(24, `trayTileSize`), the cell the tile plus 8 (32, `trayCellPitch`) and the
frame's padding is 4 (`trayFramePadding`), with `trayTileMargin`,
`trayTileShade` 1.25, `trayTileHoverTint` 0.06, `trayDotOffset` 1 and
`trayPopoverRadius` 16.

## Components, recipes and do not build

### Extract now: one implementation each

| Role | Component | Owns | Status |
| --- | --- | --- | --- |
| Header | `CompactPopupTitle`, `PopupHeader` | slots, title-text edge, the trailing cluster, status wrap; variants identity, status-led, navigator, none | `native` |
| Value selector | `PopupSelector` on `ChoiceDropdown`, `PopupChoiceList` and `PopupChoiceRow`: one trigger, one keyboard handler | the filled field, the current value kept apart from the highlight, the waiting mark in its caret slot; Space chooses on release with an autorepeat guard | `native` |
| Disclosure | `PopupDisclosure`, one quiet trigger, and `ExpandingSection` | a chevron that swaps glyph, revealed spacing, focus restore | `native` |
| Command | `PopupCommand`, `PopupDetailCommand` | metrics, one label size per size, tier paint; tiers Priority, Direct, Quiet; sizes ordinary and compact | `native` |
| Switch | `PopupSwitch` | true, false and unknown (unknown refuses presses); the controller's value; travel on your press and on a failure's return | `native` |
| Continuous control | `VolumeSlider` | neutral fill, unknown with no fill and no thumb, target lock | `native` |
| Overflow | `PopupOverflow` on `PopupIconButton` | the floating menu, focus, "More actions", ink on the edge; variants header, row, and the quiet icon (the button alone) | `native` |
| Tooltip | `PopupTooltip` | `t.tooltip`, placement clamped to its host's column, wrap at 280, never cut off; a control's literal name, a cut-off name's full text, or a tray cell's app text | `native` |
| List row | `PopupListRow` | whole-row paint and hit area, name over one status line, a reading slot, the lane, one-line names with a tooltip, the progressive verb on the line, the focus ring inset 1 | `native` |
| Credential prompt | `PopupCredentialPrompt` | placement in the asking row, the 44 field, validation, the [Cancel][verb] pair, the draft's lifetime; variants `passphrase`, `pin`, `passkey`, `confirm-code`, `display` | `native` |
| Details rows | `PropertyList` of `PropertyRow` | label and value columns, the 240 stack threshold, Quiet label and Content value, selection, Copy, no Tab stop | `native` |
| Pending | `PopupPending` | `t.pendingDelay`, the waiting mark | `native` |
| Focus group | `PopupFocusGroup` | roving focus, the axis, no wrap in a scrolling list | `native` |
| Scroll indicator | `PopupScrollIndicator` | one indicator for popups, Calendar's agenda and Network's picker, on `t.scrollHold` | `native` |
| Depth travel | `ContentEntrance` | deeper, back or replace (M5) | `native` |

`PopupNavigation` remains available for independently approved navigation; its
existence does not authorize restoring desktop settings footers. Style tokens,
not components: the text jobs, the four spacing relationships, height by line
count, state paint versus Priority paint, and feedback colours (routine is
secondary, failure is the error ink).

### Recipes

- **Which status goes in the header, and which control is the surface's state
  control:** rule 1.
- **Command form by role, and confirmation scope and form:** rules 3 and 4.
- **Group headings, dividers and gaps:** an optional group takes its boundary
  with it when it disappears (rule 12).
- **The placement test:** rule 2, then rule 15.
- **PopupListRow's option variant** `native`: when picking a row makes
  it the one current item, the whole row is the option: name over one status
  line, a reading slot, and a trailing 32px lane only on rows with a ⋮ for rare
  verbs. The current item says so on its line in the caller's word ("Connected")
  and is the checked option to assistive technology. Rows whose names read
  alike are told apart on their lines by
  security and signal band, and their accessible names gain ", open" or
  ", secured". The reading slot draws the subject's own glyph under rules 3a and
  3b. *Example:* the Wi-Fi picker. *Counterexample:* Bluetooth's rows carry a
  command, because several devices can be connected at once.
- **PopupListRow's action variant and a lone lane** `native`:
  when several rows can be active at once, a row is its name over an optional
  line, then a lane with one compact Direct command and, only in a view where
  some row has rare verbs, ⋮, whose slot is then reserved on every row. A line
  that appears moves neither the name nor the pill: a row with no line at rest
  centres its name on the lane, and a failure line fits one line. The pill takes
  the press; the row is not a pointer target. While a prompt from the row's
  request is open, the lane empties and the prompt is its peers' reason. An
  inert row has no lane. *Example:* Bluetooth's connected rows have
  [Disconnect][⋮], while nearby devices have [Pair] alone. *Counterexample:* the Wi-Fi
  picker's rows are options.
- **Keys for a single lane command** `native`: when a list's rows are
  one focus group and a row's lane holds exactly one command, Enter or Space on
  the current row runs it, that command is never its own Tab stop, and
  cross-axis arrows do nothing. *Example:* Enter on a meeting row runs Join.
  *Counterexample:* Bluetooth's main-view rows hold a command and a ⋮, so Enter
  would be ambiguous; an option row's Enter chooses it, and its ⋮ opens with
  Menu or Shift+F10.
- **PopupCredentialPrompt** `native`: when the backend asks for a secret
  or a code for one request of yours, the prompt sits inside the asking row under
  its line at related spacing, bound to (lease, request, target, prompt id); a
  mismatch drops it and clears the draft. Focus moves to the field on its first
  frame, or to Cancel for the display and confirm-code variants. The verb is a
  compact Priority command after a Quiet Cancel and is never dimmed; validation
  runs on commit only ("Enter the password.", "Use 8 to 63 characters."). A
  commit sends once. `passphrase` and `pin` keep their draft, read-only at full
  paint, through the request and select it after a failure; `passkey` clears and
  leaves on commit. The draft also clears on success, Cancel, Escape before
  submission, Back, close, lease or controller loss, and a change of target, and
  is never logged. Each field accepts only what its backend accepts. A backend
  withdrawal makes the prompt leave on its frame. *Example:* a first Wi-Fi join.
  *Counterexample:* Tailscale sign-in belongs to the Tailscale app.
- **Details rows and selectable values** `native`: when a surface shows
  a subject's readings as label and value pairs, each is one PropertyRow: the
  label in Quiet secondary, the value in Content size, right-aligned on the
  content edge, selectable but never a Tab stop, with Copy and Select all in its
  text menu. Rows stack at attached spacing; a missing value reads "Unknown" and
  a known absence says so in a word ("None"); below 240 the label stacks above
  the value. *Example:* Network's Wi-Fi details. *Counterexample:* the SSID is
  the group's subject, so it is selectable Content text with no label.
- **The empty collection:** rule 7, Empty.
- **App-owned entries (the tray)**:
  - *The cell:* each app's entry is a cell holding the app's art and nothing
    else: no name, no Harmony glyph, no ⋮. The art is drawn as delivered, with
    no tint, opacity, filter, shadow or mask in any state. In the tray popover
    every app's art draws in one 16 box, the bar's glyph box, as delivered and
    never trimmed to its ink, and each cell draws a small opaque object behind
    it: by default a 24 lit tile in the material's own colour (`osdSolid` at its
    top, shading darker toward its foot) with a 1px band lit at the top,
    standing on the bar's contact shadow; under `appearance.trayBacking`
    "well", a station in one `osdSolid` well. Hover and press brighten the tile
    (press takes its shadow away) or light the station's edge, and the focus
    ring is the neutral 2px ring, 1 to 3 outside the tile or centred on the
    station's outline, all neutral. Missing art leaves the art box reserved
    and empty, with the empty tile, or the station's outline, still drawn.
  - *Text:* the cell's text is its tooltip, verbatim: tooltipTitle, then title,
    then id, then "Unnamed application", with tooltipDescription as a second
    line. It is a reading, so it jumps. The accessible name is the same text;
    the description is the status word, then "Press Menu or Shift+F10 for its
    menu", or "Opens its menu" for a menu-only app.
  - *Input:* a click, Enter or Space activates, and a menu-only app opens its
    menu instead. A right-click, Menu or Shift+F10 opens the app's menu; arrows
    never do.
  - *Failure:* a synchronous activation failure, or a menu asked of an app with
    none, shows the cell's tooltip on that frame with "Activation failed" or "No
    application menu available" as a Quiet line in the error ink, held while
    pointer or keyboard focus stays on the cell. The art never changes, nothing
    moves, no OSD event is sent, and a console warning names the item's id.
  - *Declared attention:* SNI NeedsAttention is a 5px attention-red dot with the
    bell's 0.6px halo in `osdSolid`, centred 1 outside the art box's top-right
    corner on both axes (the art's centre + (9, -9) in the tray popover's
    cells), overlapping the box's corner and the tile's, never masking, tinting
    or fading the art, with "Needs attention" in the accessible description; on
    the bar the tray module carries the same dot while any app declares it.
  - *Order and placement:* cells follow registration order, newest at the far
    end, so an arrival moves nothing; every registration shows, Passive ones
    included. In the popover rows fill right to left from under the module. The
    set sits behind one entry, the tray module.
  - *Owner:* the app owns its art, text, status, menu and what activation does;
    the cell owns geometry, its tile or station (hover and press paint), the
    ring, the attention slot and the failure form; PopupTooltip owns timing and
    wrap; the home owns placement, its entry and the well where it has one.
  - *Example:* Slack's cell holds the grey hash with Slack's own badge, and its
    tooltip reads "You have 5 notifications". *Counterexample:* a notification
    card's app art is not a cell: it annotates content the app sent.
- **Tray menus have no header**: an app's menu opened
  from its cell has no Harmony header; its first row is the app's first item.
  Submenus expand beneath their parent rather than replacing the menu.
  The cell's tile holds its hover face (the
  well's station its hover edge) while the menu is open, every tray tooltip
  stays hidden, and the menu's accessible name is the cell's text. Harmony
  owns the separate opaque frame, content-sized width, almost unpadded list edges,
  conditional mark/disclosure lanes, one expanded branch per level, the 360px
  height cap, "No menu items" and the error line; the app owns every label.
- **Focus groups** `native`: when peers of one kind form a set (a real
  grid, app-owned entries, one decision's peer commands, a confirmation's pair),
  the set is one Tab stop with roving focus. Arrows follow the visual layout; in
  a group of two every arrow moves to the other member; peers in unequal groups
  lie on one axis. When the group is its view's only stop in every state (Session's
  rest view), Tab walks it like the arrows. Fixed, independent controls in a
  composite surface (the Controls switches and footer buttons) are each
  their own stop, and the Tab path never depends on which apps are running. Tray
  cells are one sequence wrapped into rows only by width: Left and Right follow
  the visual direction across rows, Up and Down move one row in the same column,
  Home and End go to the set's ends, and nothing wraps. *Example:* Session's
  commands as one column. *Counterexample:* Calendar's days are a real grid
  whose rows are weeks, so Home and End go to the week's ends.

### Do not build

- A shared mode-tile component beyond Controls, until a second hub exists.
- A generic settings schema renderer or connection layer.
- A universal operation controller that hides service differences.
- Booleans that switch layout, or padding, colour and offset knobs
  (WirelessEntry's flags are the warning).
- A card or section template every popup must fill.
- Renames or a directory reorganisation.

## Worked examples

Each example is the decided composition, tagged with how much of it is native.

**Audio** `native`. Keep the accepted composition: a flat
information and control body with no redundant subheading or inner card.
The output selector is a filled field with "Output device" beside it, or above
it when space is tight. It's a request bound to
readback that shows the waiting mark in its caret slot, with its failure
directly under it. Then, a group below, [mute | track | value]: the track takes
a neutral fill to the level, mute uses the native no-confirmation case and is named "Mute" with
a pressed state, the value column has a fixed width, and the mute ink sits on
the content edge. Applications is a compact disclosure above unboxed streams in
the named layout. Each subject's failure sits beside it. With no devices
the body says "No output device"; with devices listed
and no usable default, the field stays and says "None".

**Microphone and Dictation**
`native`. The same AudioMenu in
its input variant: "Input device" beside its field when space allows, and the volume
row a group below. A thin neutral live input
level sits 2 below the thumb and is 2 tall, inside the row, so nothing moves;
Harmony's own capture stream is filtered out of Applications. Dictation is the
popup's last group, a quiet noun
disclosure whose presence is decided at opening; its body holds recognition
[Model, Language] and input and output [Input, Output], and one group line
after it holds at most a settings failure, a wait, or "Dictation unavailable.".
While a write that restarts Voxtype is in flight, the other fields are Blocked
with "Restarting dictation…". Voxtype stays a standalone package: the group
talks to it only through dictation_worker.py and the voxtype CLI.

**Bluetooth** `native`. One scrolling inventory puts connected devices first,
then Saved devices and Nearby devices. Connected rows show status, available battery,
Disconnect and ⋮. Turn off Bluetooth stays outside the list. The row ⋮ holds Trust and Forget, and
Forget confirms inline under its row. Failures take the row's own line in the
error ink, on one line. Long names cut off with a tooltip. A device BlueZ blocks
stays, inert, with "Blocked · Unblock with bluetoothctl". Confirmed Off keeps
only the off state and Turn on; On restores the inventory without scanning.
It opens from its own bar module.

An unpaired input device's connection request appears at the top of the open
Bluetooth popup, with its name and address. Decline takes initial focus;
Trust & connect is the priority command. The prompt leaves on response,
expiry or popup close. A paired device is trusted and authorized without a prompt.

**Bluetooth discovery** `native`. Refresh on the Nearby devices heading
starts a search without changing views. It reads "Searching…" while discovery
runs; closing the popup ends Harmony's search. Nearby rows have [Pair] alone,
with device type from a closed allowlist. Pair trusts and connects. A confirmed
connection moves the device into the connected group; a partial success retains the
row with its outcome and Connect. The inline prompts use PopupCredentialPrompt's
`pin`, `passkey`, `confirm-code` and `display` variants.

**Tailscale** `native`. Start with the status and dot beside Connect or
Disconnect. Place the account selector before the choices scoped to that account,
including the exit node. At most
one explanation line, only while Signed out, Not running, Needs approval or
In use by another user, pointing outside Harmony without repeating the status.
The account selector is absent for Not running and Unknown. If another user
owns the connection, show only the explanation. Exit node is a labelled filled field
that routes through the selected node immediately. Choose "None" to stop
routing. The routing group appears only on confirmed
Connected and is Blocked with "Disconnecting…" until Off is confirmed. Connection
details is a quiet disclosure, starting collapsed, holding the tailnet and
selectable, labelled IPv4 and IPv6 without Copy; Preferences holds three
switch rows (Local network access only while routing is on), never Account.
A setting pressed during a write queues as your latest intent. Observed routing
and account selection stay authoritative. Do not modify the external vpn-picker.

**Tunnels** `native`. Start with a bounded, flat list of saved tunnels, each
with its state, enable switch and details. Failed or dropped enabled tunnels
offer Retry. Add tunnel stays outside the scrolling list and opens a form with
Back.

**Battery** `native`. A status-led header: the charge reading, its state
and the available estimate together. The power mode is a Quiet label over a
filled selector that shows the API's value, rule 7's no-confirmation case. No
Details and no invented properties; with no battery, the bar module is hidden.

**Controls** `native`. Use the standard popup width so switching to history
keeps the frame in motion. Start with brightness and a reserved percentage
when available. Keep awake and Dark style use labelled switch rows with
one Tab stop each. Keep awake
shows your requested value; logind lock acquisition is confirmed separately
and failure is reported without rolling back intent. CPU and memory readings
on the left disclose weather and system details. The power icon on the right
opens a dropdown with the account and host above the session actions. A
divider separates Lock and Sleep from Log out, Restart and Shut down.
The bar bell opens history and its Do not disturb switch.

**The tray** `native`.
A bar module at the right group's leading end by default, present only while an
app is registered, draws layers (or the plain circle under
`appearance.trayGlyph`), is named "Tray", and carries the attention dot. A click
opens, never hover, a
compact popover in the family's material: squircle corners of radius 16, the
popup's compact sizes at s = 1 derived from one 16 art box, up to eight cells
per row on a 32 pitch (232 × 40 for seven apps), filling right to left from
under the module, each cell an app-owned entry on a 24 tile, or on a station
in a well under `appearance.trayBacking`. Activation closes the popover; a
menu-only app opens its menu.
`tray toggle` and `harmony-menu tray` open it with focus and its ring on cell 1,
but no tooltip until focus moves. A second call closes it on any screen. With no app the
module is absent, and an open popover unmaps as a jump. Slack's unread is not a
declaration, so no dot shows it.

**Session** `native`. Headerless, opaque, centred at rest, with horizontal
icon tiles in two groups: Lock and Sleep, then Log out, Restart and Shut down.
The tiles are neutral with 6px corners, form one focus group, and focus opens on
Lock. Log out, Restart and Shut down open one modal confirmation centred on
the originating monitor, whether invoked from the main menu or Controls. The
source menu hides without resetting. Cancel restores it and returns focus to
the originating action. An admitted action dismisses the source. Only the
confirming action gets destructive color.
A pending command reads "Locking…" after the delay with its peers Blocked; a
failure line, mapped from a reason code, grows the card downward and clears on
dismissal. A fresh opening has no stale error. Confirming closes Session at admission. The compositor alone
fades it.

**Calendar** `native`. The approved composition stays: header, six-week
grid, five-day agenda, footer. A filled circle marks today independently of the
selected agenda date. The header is the navigator variant, [‹][›]
October 2026 [status], with no state control and no ⋮. The card is a fixed 712
in events mode, so the footer never moves; the agenda region takes what is
left and scrolls. Day headings start "Today ·" and "Tomorrow ·", and the event
in progress reads "Now · until 10:45 AM". Titles stay on one line with a
tooltip. The footer holds "Go to today" and "Open Google Calendar". Calendar
requests dismissal when its URL launcher accepts the request, or when the Online
Accounts launch helper completes successfully, never merely on helper startup.
A rejected browser request shows its error line directly above the footer inside
the reserved height. Open Online Accounts sits on sign-in condition rows and
keeps the popup open on failure, with its condition text replaced by the retry
line. A retry clears its failure, and a fresh opening clears both failure channels.
Closed popups ignore late runner results. Native focus and window matching remain
owner verification V36. Join is `pending: C4.16d`;
the keyboard twin is `native`: `calendar toggle` and `harmony-menu calendar`.

**Network's overview** `native`. Group active connections before the list,
Wi-Fi first. Each link owns its details chevron. Ethernet is read-only: one row per connected wired
link, with IPv4 and Link speed. The current network's row is [SSID] …
[Disconnect], Bluetooth's connected-row form, with selectable details below
(IPv4 and Signal, plus band/channel and link rate when reported) and no Interface row or repeated
Connected line. Opening Network shows nearby networks and scans when Wi-Fi is
ready. Only the first Wi-Fi adapter is used. Every fact reads Unknown only
while its own source is not current. The opt-in portal probe adds
"Wi-Fi · Sign-in required" with "Open sign-in page", and posts one notification
per association (`native`).
The keyboard twin is `native`: `network toggle` and `harmony-menu network`,
opening the overview with the ring on its first safe target, even without a Wi-Fi
controller.

**Other Wi-Fi networks** `native`. An inline list, scanning on open, with Refresh on
the list heading above one capped scroll
region. Rows are the option variant: name over one line, the signal ripple, and
⋮ on saved rows holding Forget network, confirmed inline. In both styles,
clicking a joinable row or pressing Enter or Space on it joins without a
separate Connect button. Turn off Wi-Fi follows the list and never controls
Ethernet. A newer choice goes first; the chosen row's line reads "Joining…" while the
current row keeps "Connected". The passphrase prompt sits in the row and keeps
its draft through the join. A confirmed join updates the current connection in
place. Arrivals and re-sorts freeze while the pointer is in the
list.

**Capture** `partial: C5.1b`. A decision-class member in stage slot 1:
one strip with four peer commands (Screenshot, Record, Extract text, Pick
colour) and a reading naming what Enter runs. A status row above it carries one
fragment only while true, and an options row ([Desktop audio][switch]
[Microphone][switch]) shows only while Record is current. The live Record is a
filled attention-red disc with "Stop recording", never the default target. A
helper failure reopens the strip with its mode and one fragment.

**Notifications** `native`. Harmony's standalone notification service owns
notification state and live cards. The panel owns history presentation in
the shared `PanelPopover`. Cards are news members in the news corner: no app name,
timestamp, urgency paint or accent border, lifetime by the sender's tags. Do not
disturb keeps the owner's semantics: only `notify-send` cards show, everything
else is held. When it ends, show one count of missed history entries from
that quiet period rather than replaying arrivals. The summary opens history
but never enters it. The notification list is a summoned
surface opened by the bell or `notifications history`; the unseen dot
clears on its first mapped frame. Round floating cards only (8px at s=1).
History uses a single square surface attached to the bar, with Do not disturb
above the grouped list even when empty. Multi-entry groups show the source,
count and disclosure above the newest card. The footer pairs the total count
with Clear all. A message without a default action
does not dismiss on body click. Keep dismissal explicit. History enters from
the bar, not the news edge. Switching between history and a nearby module
moves the frame horizontally rather than replaying the entrance.

`harmony-menu notifications dismiss|dismiss-all|invoke|restore|history`
and `harmony-menu dnd toggle` call the standalone service. Failure never
retries, falls back to another owner, or starts the panel.

The service tracks native objects, coalesces repeat entries, keeps
read-only snapshots across QML reloads, and restarts holds on observable
replacements. Accepted native limit (owner, October 16): an identical known-ID
replacement with no property changes keeps its deadline. Action-caption-only
replacements do update and restart the hold through each action's `textChanged`.
No replacement observer, polling reconstruction or caption workaround is built.
[native-v0.3.2: /usr/lib/qt6/qml/Quickshell/Services/Notifications/quickshell-service-notifications.qmltypes:194-214,242-250;
src/services/notifications/server.cpp:177-205, notification.cpp:58-63,197;
historical private-bus test_notifications_native.py (suite removed, rewrite deferred);
compositor and activation behavior not verified]

## Deferrals

Each stays out until its trigger reopens it.

- **Field with feedback as a component:** deferred until draft-field consumers
  need a shared implementation, such as settings.
- **Per-app notification rules:** apps that send important messages at normal
  urgency with the default timeout still expire after 5s and go to the list.
  Reopened when one of them matters, as mako criteria do today.
- **A per-id tray display name:** written by the owner, it would feed tooltips
  and accessible names only, never a label. Reopened by a decision to write
  names per app id.
- **Final hue values:** Priority, hover, press and the error ink are
  provisional. Reopened by the palette pass, or sooner if the attention red and
  the error ink do not tell apart natively.
- **Launcher action rows and `session confirm <id>`:** no action enters the
  launcher until its activation adapters are connected
  ([actions](../components/ACTIONS.md)). Reopened by an owner-approved
  launcher change.
- **Do not disturb's end time or an allow-list:** either would earn Do not
  disturb a surface of its own, reached from a chevron on its tile. Reopened by a
  decision to add one.
- **Hidden and manual Wi-Fi enrollment:** not yet available in Harmony.
- **Setting up unsaved Enterprise networks:** they stay listed and inert until
  a NetworkManager profile is provisioned.
- **Calendar's Join while the Google sign-in is broken:** Join waits for the
  Google sign-in repair and a read-only check of which property carries the
  link. Reopened when both are done.
- **A pointer entry for dictation:** the keys are the way in, and push-to-talk
  cannot be held from a popup. Reopened by an owner decision, with an ADR
  superseding the dictation worker ADR's "no duplicate popover status".
- **Pairing started from the other device:** not yet available in Harmony.
- **A multi-adapter Bluetooth view:** native's adapter list stays. Reopened by a
  second adapter.
- **Bluetooth power from Controls:** no code is kept once 0.6c deletes the old
  request path. Reopened by a decision to give Controls a Bluetooth power
  control, built on WirelessController's power request.
- **Where recording failures show:** no home for now. Reopened by an owner
  decision.
- **Squircle corners for the OSD family:** declined; only the tray popover takes
  them, and every member keeps its circular arcs. Reopened by an owner
  decision.

## Owner calls

### Open

- **Heading style.** Default: 13px at weight 600 in foreground ink, rule 11;
  the owner has not been asked.

- **The tray's three defaults (call 57).** The owner decided call 57 (decided
  table below); these three stay open to a veto, and no commit waits on them:
  the art box is 16, not the bar's ink height 14 (one token, `trayArtSize`); the
  attention dot may cover a sliver of art (0.8 px^2 of Fleet's top-right dot)
  where it overlaps the box's corner; and the tile is a full squircle (radius
  12), not concentric with the frame's corner.

### Decided, October 7 to 9

Tailscale's "More options" becomes "Preferences" in C4.3b as written in the
approved plan, open to veto. C4.3c restores the old name only on that veto.

| Call | Subject | Decision |
| --- | --- | --- |
| 1 | Controls' power entry | power icon, accessible name "Session" |
| 2 | Unseen dot hue | the attention red |
| 3 | Critical notifications | always stay until dismissed |
| 4, 11 | The bar's mute blend, the OSD's fresh-show morph | M2's standing-indicator clause; neither surface changes |
| 5 | The mute keys' repeat | the owner bound both with `L`, so a held key toggles once |
| 6 | Rule 15's placement | one visible way in, placed in order |
| 8 | Session's consequence line | none |
| 9 | The notification list | Clear all includes live notifications; click and Enter dismiss a read-only entry |
| 10 | The launcher module's setting | `panel.launcherButton`, default false |
| 12 | Urgent workspace | stays amber; its accessible name gains ", needs attention" |
| 13 | Presses while Tailscale is busy | queue as your latest intent |
| 14 | Which controls are optimistic | switches, mode tiles and Audio's mute |
| 15, 16, 23 | Where the tray lives | a default-on bar module opening a compact popover on click; no Controls entry |
| 17 | Tray names | art only; the app's text is its tooltip |
| 18 | Tray activation | closes the popover; a menu-only app opens its menu |
| 19 | App attention on the bar | the dot on the tray module |
| 20 | A keyboard path to the tray | `tray toggle` and `harmony-menu tray`, no binding |
| 21 | Pins | none |
| 22 | Bar hints | accessible text plus optional delayed visual hints |
| 24 to 26 | Calendar's header, glance and height | the navigator header; the five-day agenda with glance aids; a fixed 712 card |
| 27 | Join | yes, with no setting, after the Google sign-in repair |
| 28 | Calendar's keyboard twin | yes |
| 29, 30 | Calendar's visible changes and rule text | adopted and signed |
| 31, 32 | Network's order and Unknown scope | Wi-Fi first; Unknown by source, no connection count |
| 33 | After a confirmed join or pair | return to the view that opened the sub-view |
| 34 | The typed password | kept read-only through the request; a passkey clears |
| 35 | Forget and Disconnect | Forget on saved rows' ⋮, Disconnect on the overview |
| 36 | Unsaved Enterprise networks | listed and inert, with their need |
| 37, 56 | A captive portal probe | opt-in, after every association |
| 38 | Test-only Wi-Fi code | deleted |
| 39 | Network's rule text | signed |
| 40 | One Controls | The rollback layout and its runtime selector are retired |
| 41 | PIN and passkey echo | masked |
| 42 | Bluetooth's visible changes | adopted |
| 43 | Trust on pair | no; Trust stays in the row ⋮ |
| 44 | Device type on Pair device rows | shown, from a closed allowlist |
| 45 | A live input level | yes |
| 46 | Where Dictation sits | last, after Applications |
| 48 | A pointer way to start dictation | none |
| 49 | The device field's label | labelled, with the volume row a group below |
| 50 | Dictation writes in flight | the other fields are Blocked |
| 51 | Wave 2's rule text | signed |
| 52 | The tray module's glyph | layers, with `appearance.trayGlyph: "circle"` |
| 53 | The tray popover's material | the full family material with an opaque tile (or well) per cell |
| 54 | Squircle corners | the tray popover only |
| 55 | A portal on the bar | no; a notification |
| 57 | The tray backing | B, a lit tile, by default; C, a well, under `appearance.trayBacking`; one 16 art box for every app; the attention dot kept on both |

## Review and verification

Use the decided compositions, not historical screenshots, as examples. Read the
relevant domain safeguards before changing presentation. There is no automated
suite; its rewrite is deferred. Follow the static and manual checks in the
[root README](../README.md). Historical fixtures established geometry and modelled
interaction, not live compositor focus, scale or hardware behaviour; native
behaviour remains the owner's verification. Documentation edits do not require
runtime action.

Do not test through real session, connectivity, power, recording, audio,
brightness or idle actions. Preserve the independent motion, OSD and bar
contracts described in `STYLE.md`; those are not templates for popover
composition.

The owner checks these on hardware, because no fixture can:

- icon scale at the authored size (the header envelope is 26px);
- header fit, status inline against wrapped, in the system font;
- pending-label widths, and what reserving the widest label costs each row;
- the neutral slider fill against the OSD at native scale;
- edge alignment: the switch's paint-to-edge offset, ⋮ ink on the edge, and the
  32 lane kept for carets and checkmarks;
- the Heading weight's availability and its two-signal test in the system font;
- Priority and On paint still differing with accent off;
- Space choosing on release, with a key held from the opener never committing;
- the mode copy against the live mako and hypridle setup;
- the spacing changes in Audio and Battery;
- the neutral focus ring's look;
- `t.pendingDelay` and Audio's readback deadline against real services;
- the attention red and the error ink told apart in real rendering;
- the level-glyph silhouettes and dim Wi-Fi sectors at scale 1.33, and the red dots over light wallpaper.
- the tray's art at 16 at scales 1.33 and 2, the tile's band and contact shadow,
  and the well's hairlines.

# Harmony UI conventions

Read `DESIGN_LANGUAGE.md` for the canonical approved presentation rules and
`STYLE.md` for specialized contracts, feedback/fallback policy and explicitly
superseded history. Upcoming networking study changes remain proposals until
approved. Failure observability belongs in logs; it does not imply a visible error.
Network opens a details-first overview: plain Ethernet and Wi-Fi groups with
selectable IPv4, negotiated Ethernet speed, signal, frequency, and
separate Tx/Rx link rates. Omit Interface rows; use semibold primary-size section
headings above regular primary-size SSID text. Keep adapter identity for targeting and picker captions.
Choose network replaces it with a focused plain-list
picker and starts discovery; Back returns to details and cancels owned work.
Refresh only exists in the picker. Target the first Wi-Fi inventory entry, stable
while present; removal cancels owned work and falls back without scanning. No
adapter selector, tabs, diagnostic disclosures, Saved inventory, Forget, or
manual/hidden enrollment pages. Overview opening and observation updates never scan.
Credentials attach to their initiating entry, with one action controller and field
and request/lease/target checks. Network settings clears secrets and releases owned work
before handing off to the existing launcher; future Harmony settings are deferred.
Network, Audio, Battery, Controls, Bluetooth, and Tailscale reuse the reviewed presentation roles in
`components`. Adjust shared geometry in PanelStyle.js and shared presentation in
those components, not copies in each menu. Domain wrappers own labels and wiring.
Use related detailed, compact-status, and purpose-specific layout families, not
one Audio scaffold. Local commands stay with their subject. `PopupOverflow` holds
existing external settings handoffs behind a top-right `⋮`, with 40px menu commands.
`CompactPopupTitle` supplies the quiet desktop header. `PopupNavigation` remains
available for independently approved navigation outside these desktop panels.
Choose network is a local quiet command. Network settings is terminal navigation.
Do not repeat Connected beneath the active SSID. Failed relevant observations
show Unknown, not stale SSID/metrics or Last observed details; retain logs and
freshness gates. Unknown is distinct from confirmed Off or Disconnected.
The approved desktop-study Controls layout uses two labelled modes, Capture/Record,
and independently named brightness rows. `HARMONY_DESKTOP_STUDY=1` selects this
layout and dedicated Bluetooth/Tailscale bar entries; the off state retains the
legacy Controls composition. Never route a named slider through focused-monitor
selection or substitute another display after a mapping/read failure.
Controls retains its two-column modes and tray. Each legacy connectivity split shares
one observed-state fill/contrast and animation clock; its halves retain independent
feedback and actions. Details stays usable while the main action is unavailable.
Battery estimates belong with charge/state. Battery has no Details disclosure in
the current desktop build; do not gate a single property or invent telemetry.
Bluetooth keeps connected and saved devices in plain name/status rows with `⋮`.
On puts connected devices first, then single-line rows under one Saved devices
heading. Saved inventory may collapse explicitly, with breathing room after its
trigger. Keep exceptional status explicit; do not
repeat Saved under every name. Known battery values, including zero, attach to
device identity rather than its action lane.
Confirmed Off leaves only header/power and Bluetooth settings in overflow. Returning On
restores entries without scanning. Unknown is not Off.
Connect/Disconnect uses compact detail pills; `⋮` holds secondary device actions.
Unsaved discovery entries retain inline Pair. Pair device attaches to the devices
heading; Refresh/Stop searching stays local to discovery. Bluetooth settings uses
shared top-right overflow, replacing the old terminal footer.
Pair device opens discovery; pairing prompts and confirmations stay local
to their device. Bluetooth settings is always accessible and releases owned work before the
existing external handoff. Forget stays behind the secondary device action.
Tailscale keeps selectable, individually labelled IPv4/IPv6 details without a Copy
button, an observed-state client switch, and Connected status beside the title
with a vertically centered dot. Exit node is a two-line label/name-with-caret group
with an independent routing toggle centered beside it. Confirmed client Off hides
that routing group; connected but routing Off keeps it visible. Account-scoped
remembered choice survives menu close/helper restart, not shell restart. Choosing
while routing Off must not silently enable it; restore only an explicitly selected,
fresh, eligible node. Requests and failures never masquerade as confirmed routing.
Keep connection details together, separated from routing by an inset divider.
Local network access appears
only with an active exit node, under More options. More options also holds DNS/subnet-route switches and the saved
account selector; selections follow readback, not requests. Do not nest selector
lists inside disclosures or change the external vpn-picker.
DND and Keep awake use compact titles and aligned corners. Session, Calendar,
Reminder, and Tray keep their purpose-specific semantics; do not invent navigation.
Command and navigation labels have no trailing ellipses, even for pickers,
confirmations, or external handoffs. Keep the `⋮` overflow icon.
Audio preserves its flat body: mute is an unboxed icon, Applications is a compact disclosure above
unboxed streams; Mixer is in top-right overflow. Revealed content has independent
spacing; collapse leaves no phantom content gap.
No redundant subheading or inner card. Commands
center their entire text/icon group; device selectors retain leading text and a
trailing chevron. Rounded sliders share the switch thumb and neutral track palette.
Ethernet stays read-only. Do not treat historical Network screenshots or
layouts as templates. Other panels keep their own approved compositions.
Preserve safeguards, explicit activation, lease ownership, and fresh-state checks.
Keep routine refreshes quiet, hide unavailable optional controls, and use neutral
placeholders for missing details. Reserve local feedback for actionable failures
and meaningful unknown states. Never imply an unconfirmed action succeeded.

Use offline fixtures for verification; do not exercise real session, connectivity,
power, recording, or idle actions. See `README.md` for test commands.

`bash tests/run_tests.sh` is the default test loop: lint, then every test file outside
`tests/tiers.txt`, one process per file, in about 170 s. `slow` runs the files in
`tiers.txt` (about 317 s), `lint` the linters, `gates` the six `check_*_panel.sh` scripts,
`all` everything. A failing test listed in `tests/known-red.txt` is tolerated; the exit status
is non-zero only for a `NEW RED:` name, and a listed test that passes is printed as
`NOW GREEN (remove from known-red.txt):`.

Before handing off Network presentation changes, run the focused
`bash tests/check_network_panel.sh` gate documented in `README.md`. Check mapped
label/background bounds, not padding properties alone. Use synthetic controllers
and inspect the new panel's native-scale preview. Never run real wireless actions
as a visual test. Audio changes also run `bash tests/check_audio_panel.sh`.
The live `appearance.roundedCorners` setting gates 8px outer surfaces. The approved
desktop roles distinguish compact detail pills from 6px larger controls; legacy
commands and selectors retain their independent geometry. Optional accent emphasis
is enabled by default; semantic Zenbones colors come from the validated settings
palette, not literal colors in domain layouts. Sliders and switches use the independent
square role for legacy appearances; desktop slider and switch paint is rounded. OSD and launcher keep their own
silhouettes. Keep geometry, blur, icon contours, and semantic dots independent.
Native compositor, focus, scale, and hardware behavior require user verification;
approved study sheets and synthetic tests do not establish live behavior.

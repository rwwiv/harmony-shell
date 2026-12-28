# Quiet utility

**Design the interaction first. Only introduce a surface when the interaction needs one.**

Start with what the user wants to do. Can they act directly on the thing
they're looking at? If they only need confirmation, show the result. Open a
surface when they need to choose, inspect, or recover. For example, changing
volume shows a level; choosing an output device opens the audio controls.

Desktop design language for Harmony's Quickshell surfaces. The launcher is the
first application of this guide, and its launcher sections remain the launcher's
rules. For the panel's popups, Session, the bar's additions and the OSD family,
the [Harmony design language](harmony-panel/DESIGN_LANGUAGE.md) is the
authority, and the [shared controls guide](components/STYLE.md) documents their
components' APIs, not their composition. The panel passages below (Panel
popovers, Session actions, Command labels and Wireless lists) are superseded by
that guide and kept as history; where any line here describes a panel surface
differently, the guide decides. Waybar remains unchanged.

## Foundation

The desktop uses modest window rounding, warm dark surfaces, fine active-window
edges, compact spacing, and restrained color. Waybar uses Dank Mono and inverse
active controls; existing popups use system-font labels and monospaced technical
values. Extend that hierarchy rather than copying another desktop's skin.

- Use one frame per surface. Avoid a bordered input inside a padded bordered card.
- Migrated Network, Audio, Battery, Controls, Bluetooth and Tailscale surfaces use shared 8px frame/4px inner
  corners, with `popupCornerScale: 0` restoring square corners. Bar, OSD, and
  unmigrated surfaces retain their own geometry. Popovers use a fine outer edge and
  faint shadow; OSD retains independent 8px rounding with no outline or shadow.
- Preserve the muted, translucent character, but choose opacity for the surface's
  reading task. Do not impose one opacity on every surface or change it
  incidentally during layout work.
- Preserve each surface's established typography unless a font change is
  explicitly being evaluated. Layout refinement is not a font replacement.
- Work on a 4px rhythm: 4, 8, 12, 16, 20, 24. Optical icon adjustments may be
  smaller; they must not change layout between states.
- Reserve accent colors for meaning. Neutral selection is sufficient; selection
  combines the established subtle row tint with brighter primary text.

## Typography

| Role | Treatment |
| --- | --- |
| Launcher search query | Shared general family, 21px, medium by default |
| Launcher result name | Shared general family, 17px, regular |
| Launcher result detail | Shared monospace family, 13px, regular, including paths |
| Launcher inline status | Shared monospace family, 12px, regular |
| Stdin picker hints | Shared monospace family, 11px, regular |
| Panel popups | Shared families; retain existing type sizes and weights |

Query and selected labels use `selected-text`; launcher names mix 90% of that ink into `text`
while metadata uses muted ink at 88% opacity. The placeholder uses 50% opacity and the launcher
search icon 85%. Errors use muted red (`#de6e7c`).
These are intentional muted treatments,
not disabled states to brighten automatically. Keep user text literal, elide long
labels and paths, and retain the full value for activation. Test both selection
variants. Translucency makes final contrast dependent on the wallpaper and
compositor; do not claim a universal ratio.

## Launcher composition

An empty launcher is a floating search surface: persistent magnifier,
`Search…`, and nothing else. No mode tabs, idle footer, branding, settings button,
or capability sentence. The query receives focus immediately.

- The Joined launcher is 441px wide with up to 378px of results across modes,
  clamped to the screen. When app or file results overflow, end the viewport
  about two-thirds through a row so the next result peeks into view. Search height is
  50px at normal font metrics. Size text, icons and spacing directly rather
  than scaling the surface.
- The magnifier's 21px slot starts 17px from the frame, with 13px before the query.
- A fine inset rule separates search from its results when expanded. The
  result highlight is inset 8px on both sides. Icon and label positions
  don't change with selection.
- A quiet rule separates applications from files. Highlight literal filename
  matches only, since apps may match invisible metadata.
- Keep app names on a single line without subtitles. Desktop descriptions and
  generic names are optional, so using them would make the rows inconsistent.
  Elide file paths in the middle so the final folder remains visible.
- Launcher rows are at least 48px high, growing as needed for the measured
  fonts, with primary and optional secondary text arranged
  as a vertically centered group, 4px between name and metadata, and at least
  2px above and below that group. Do not stretch single-line labels into a fake
  two-line hierarchy. Preserve app artwork; the search icon is a simple outline.
- Fit the list to results up to the maximum, with no launcher footer.
  Keep the search position stable once expanded. Show provider failures in the empty list or
  beside the query when other results remain usable.
- Fade app and file results over 32px from the inset viewport edges. Other
  launcher modes use a 21px fade. The exponential alpha mask reaches
  zero at the clip edge and leaves more ink just inside it. Fade only where
  more results exist in that direction; keep the 6px end spacing and leave
  short lists unfaded. A shaderless renderer falls back to ordinary clipping.
- Hide the overlay scroll thumb at the top of the list. Away from the top,
  it stays visible while results overflow, even after scrolling stops.
- The surface uses the unlightened theme base at 75% opacity, with a
  fine low-opacity theme edge. Dark list selection brightens the glass base
  without changing its opacity. List selection has no outline or edge lighting.
  The emoji grid uses a 16% muted-text tint.
  The shadow stays below the compositor's blur-alpha cutoff.

### Selection experiment

`dmenu/PickerStyle.qml` owns `invertSelection`. It defaults to `false` to retain
the existing muted highlight. Set it to `true` only to try Waybar's
light-background/dark-text selection on result rows. Both variants retain
the same dimensions, navigation, icon positions, and secondary-text hierarchy.
This is an appearance preference, not a change to hover or keyboard semantics.

## Motion and interaction

### Panel popovers

Superseded by the [Harmony design language](harmony-panel/DESIGN_LANGUAGE.md);
kept as history.

The shared-role descriptions in `components/STYLE.md` and each panel's current
composition supersede the legacy styling below, including its square corners,
technical fonts, and outlined keyboard focus. Launcher typography remains distinct.
The approved Harmony layout uses related detailed, compact-status, and
purpose-specific families, not one Audio scaffold. Local commands stay attached to
their subject; approved terminal handoffs use quiet navigation with a leading label,
trailing chevron and tight inset divider, retaining a 40px minimum click target.
Battery and Controls retain their layouts; Session, Calendar and Tray
retain their semantics without invented navigation. Network failures show Unknown,
not Last observed details, and active SSID has no redundant Connected line.

Popovers retain 360px square frames, 16px content padding, system-font labels,
Dank Mono technical values and existing icon sizes. Frames and item-only menus
default to the slightly lightened base at 60% alpha, a 1px edge at 10%, and an 8px
black shadow at 10%. Session inherits these same live palette values.
Transparent native clearance is excluded from input masks. Lists default to
`#34312d` at 60%. Shared buttons, inactive control tiles, and session actions share
opaque warm fills: resting `#34312d`, hover `#403c37`, keyboard focus `#48423b`,
darker pressed `#292725`, and disabled `#292725`. A 1px edge, premixing 8% white over the fill,
defines filled buttons; keyboard focus replaces it with an opaque outline.
Text stays opaque. Compact disclosures, grouped rows, and audio mute controls
remain transparent at rest, including when disabled, with no edge except on
keyboard focus. Session actions retain their `fillOpacity` override.
Active toggles and selected calendar dates intentionally
retain opaque inverse colors. Never apply surface opacity to content parents.

The panel currently has no runtime theme provider. Shared tokens use the current
Zenbones Walker palette; automatic theme switching remains deferred rather than
adding startup I/O for styling. The panel's native hosts stay fixed through
content changes, and their existing no-animation compositor rule remains enabled.

### Session actions

The [Harmony design language](harmony-panel/DESIGN_LANGUAGE.md#worked-examples)
owns Session's composition. The headerless opaque 360px card has 20px margins
and one full-width column of ordinary Direct commands: Lock, Sleep, a
full-column divider, Log out, Restart, Shut down. Commands are 40px tall with
8px peer gaps and 16px on either side of the divider. Shared outlined glyphs
sit at inset 12 in a 24px lane; labels are leading-aligned at x 36.

The rest card's centred top edge anchors confirmations and downward-growing
failure lines. Confirmations retain the rest input rectangle, focus Cancel,
and show the wrapping question above equal neutral-filled Cancel and verb,
with no consequence line. If the verb cannot clear every old confirmable
trigger, one platform double-click interval guards both commands. Navigation
roves through the column, including Blocked peers; only keyboard input shows
the focus ring. Pending commands retain full paint while their peers refuse
presses immediately, dimming only with the delayed progressive verb.

### Command labels

Superseded by rule 9 of the
[Harmony design language](harmony-panel/DESIGN_LANGUAGE.md); kept as history.

Command and navigation labels have no trailing ellipses, even when they open a
picker, confirmation, or external tool. Use Pair device, Network settings, Bluetooth settings, Choose network,
and Custom. The `⋮` overflow icon remains distinct from this label rule.

### Wireless lists

Superseded by the Bluetooth and Network examples in the
[Harmony design language](harmony-panel/DESIGN_LANGUAGE.md#worked-examples);
kept as history.

Keep actions attached to their entries. Bluetooth's connected/saved rows expose
quiet inline Connect/Disconnect; `⋮` holds secondary actions and unpaired discovery
entries retain inline Pair. Pair device attaches to the devices heading;
Bluetooth settings is quiet terminal navigation. Confirmed Off retains only
header/power/settings; Unknown stays distinct.
Secondary actions, confirmation, and credentials expand inside the affected row,
sharing its text edge. Avoid
entry-specific pages or a prompt detached above its list. Saved and discovery
views use one Back/title row; overview controls stay in the overview. Radio
power belongs in Bluetooth's overview header and Network's Wi-Fi group heading.
Its switch reflects the latest requested intent until readback settles it.

Leave comfortable room between labels, actions, and card edges. Preserve text
size, elide long names with accessible full names, and let additional content
grow the row. Current Network and Bluetooth lists use plain rows, not entry cards.
Keep technical copy literal: “Forget network?”, “Forget device?”, “Confirm code”.
Do not repeat the selected name or explain ordinary actions; reserve warnings
for consequences the action does not make apparent.

### Visual iteration

Change one variable at a time when comparing treatments. Hold header, font,
width, action labels and state constant unless one of those is the subject of
the comparison. Render real components with inert controllers, using identical
crops of actual light and dark wallpapers for each variant. Check resting,
hover, pressed, disabled and keyboard-focus states.

Offscreen renders verify layout and QML paint, not compositor appearance.
Backdrop blur and color processing can change the apparent distinction between
surface and button fills. A synthetic light background previously made those
colors nearly coincide even though the live buttons remained distinct. Do not
tune the live palette to compensate for an unvalidated preview. The final
acceptance check is the user's desktop, on representative backgrounds.

### Launcher

Hyprland owns the opening and closing fade. Do not add a QML opacity animation,
slide, or scale to that fade. The empty search is centered horizontally and
rests about a third down the screen, or higher if needed to fit the expanded card.
Use the height of the compositor-selected layer to place the card inside the
surface; don't reposition the layer itself. Results grow and collapse below the
search field without moving it. Reduced motion snaps. Preserve
immediate focus, Escape and click-out dismissal,
selection stability, and touchpad release momentum. Unphased wheel notches
travel 96px, or two standard result rows, with the shared 220ms glide. The
touchpad controller adapts DMS's sampled velocity and frame-based friction
without its extra in-gesture acceleration; local pixel travel uses a 4×
multiplier. Preserve the native fallback toggle. Styling must not introduce startup
I/O, another service, or new result providers.

Pointer-selected row fill uses shared 80ms hover/release and 40ms press feedback.
The launcher shows a Return hint at the trailing edge of the selected row,
immediately for keyboard input or with an 80ms fade after 200ms of pointer
stillness. Reduced motion skips the fade. Apps and
files label it Open in 14px query type when space allows. The keyboard
highlight snaps by default.
The optional slide mode moves it between adjacent rows over 80ms,
including any scroll needed to clear the edge fade.
Keyboard navigation stops at the first and last list rows. Page jumps,
result changes and reduced motion always snap.
Logical selection, keyboard takeover, text, and activation remain immediate.
Inverse selection changes both colors immediately to preserve contrast. The
hosts' `animationsEnabled` disables and settles QML expansion and pointer paint;
it does not change compositor fades or functional scrolling.

## References and boundaries

- [Spotlight](https://support.apple.com/guide/mac-help/search-with-spotlight-mchlp1008/mac):
  search-first interaction, results appearing as the user types.
- [Raycast Compact Mode](https://manual.raycast.com/search-bar#compact-mode):
  collapse to search alone when empty; expand into one integrated results surface.
- [Alfred appearance](https://www.alfredapp.com/help/appearance/): independent
  query/result typography and optional decoration.

Borrow those structural ideas, not rounded glass styling, branding, or controls
for features this launcher does not implement.

For Session, [Windows account and power controls](https://support.microsoft.com/en-us/accounts-billing/security/user-account-access-in-windows),
the [Apple menu](https://support.apple.com/en-ca/guide/mac-help/mchlp1130/mac),
[GNOME session controls](https://help.gnome.org/gnome-help/shell-exit.html), and
[KDE Kickoff](https://kde.org/announcements/plasma/5/5.21.0/) informed the distinction
between session and machine actions and the use of restrained hierarchy. The
KDE reference is historical (Plasma 5.21); arrangements vary by release.
Harmony's separate filled buttons are a locally validated choice, not a claim
to reproduce any of these native menus.

## Review checklist

Check empty search, mixed results, calculation, no matches, provider failure,
narrow widths, long paths, and both selection
variants. There is no automated suite; its rewrite is deferred. Follow the static
and manual checks in the [root README](README.md).
Finish on the actual desktop: compositor blur, display scaling, font rendering,
and perceived contrast require that final visual check.

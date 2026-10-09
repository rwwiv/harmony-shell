# Quiet utility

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
- Migrated Network, Audio, Battery, Controls, Bluetooth, Tailscale, and launcher surfaces use shared 8px frame/4px inner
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
| Launcher search query | Hack Nerd Font Mono, 20px, bold |
| Launcher result name | Hack Nerd Font Mono, 18px, bold |
| Launcher result metadata | Hack Nerd Font Mono, 12px, regular |
| Launcher footer and keyboard hints | Hack Nerd Font Mono, 11px, regular |
| Existing panel popups | Keep their shared-controls typography unchanged |

The launcher keeps the pre-styling font and palette roles. Query and selected
labels use `selected-text`; unselected labels and metadata use `text`. The
placeholder and search icon use 50% opacity. Footer opacity remains 25% at rest
and during provider activity; errors use 50% with muted red (`#de6e7c`) status text.
These are intentional muted treatments,
not disabled states to brighten automatically. Keep text plain, elide long
labels and paths, and retain the full value for activation. Test both selection
variants. Translucency makes final contrast dependent on the wallpaper and
compositor; do not claim a universal ratio.

## Launcher composition

An empty launcher is a single integrated search surface: persistent magnifier,
`Search…`, and nothing else. No mode tabs, idle footer, branding, settings button,
or capability sentence. The query receives focus immediately.

- Retain the existing 644px default width; compact height is 56px at normal font
  metrics. Width remains configurable and screen-clamped.
- The icon's 24px slot starts 20px from the frame. Query and result names share
  a 56px left edge (20 + 24 + 12). Stdin rows without icons use the 20px edge.
- Results appear below the same search row, separated by a quiet rule. Their
  viewport has an 8px inset; each row adds 12px before its icon or text.
- Rows are at least 48px high, with primary and optional secondary text arranged
  as a vertically centered group, 4px between name and metadata, and at least
  6px above and below that group. Do not stretch single-line labels into a fake
  two-line hierarchy. Preserve app artwork; the search icon is a simple outline.
- Keep the existing results-height options and stable search position. A 32px
  footer appears only with results or an input-only prompt; it shows provider
  status and the action actually available. No Enter hint for an empty result set.
- Fade list contents over 20px at an edge only while more content exists beyond
  that edge. Use an alpha mask, never a painted background gradient. The first
  and last rows remain unfaded at their respective scroll limits. Short lists
  need no fade. A shaderless renderer falls back to ordinary clipping.
- The surface uses the unlightened theme base at 75% opacity, with a
  fine low-opacity theme edge. Selection retains the original 7% muted-text tint.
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
Battery and Controls retain their layouts; Session, Calendar, Reminder and Tray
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

### Session actions: approved composition

Superseded by the Session example in the
[Harmony design language](harmony-panel/DESIGN_LANGUAGE.md#worked-examples); kept
as history. Its Lock and Log out group no longer matches the code.

The Session popup establishes a pattern for a short set of related commands,
not a replacement for every list, disclosure, or toggle in the desktop.

- **Choose the actions before arranging them.** Remove unused entries rather
  than retaining them for symmetry. Screensaver was removed; Lock remains a
  useful alternative to its shortcut. The remaining actions have equal visual
  weight because none warrants primary emphasis.
- **Group by purpose, not equal counts.** Lock and Log out concern the session;
  Sleep, Restart and Shut down concern the machine. Two and three entries are
  intentional. Neither group needs a title or an extra enclosing card.
- **Keep individual actions visibly actionable.** Each command has its own
  square, warm filled button and quiet edge. Bare labels at these dimensions
  felt disconnected; continuous filled groups did not provide the desired
  separation between actions. These findings apply to this composition, not
  to compact native menus in general.
- **Use spacing to express hierarchy.** Separate the header from its actions
  and leave more room between groups than between related buttons. Keep the
  divider quiet and inset, and let wrapped text grow the action height.
  Increasing section separation must not spread every row farther apart.
- **Keep labels short and literal.** Use Lock, Log out, Sleep, Restart and
  Shut down. Omit redundant "computer" suffixes and confirmation ellipses in
  this dedicated menu. Confirmation behavior remains unchanged; wording is
  not a substitute for safeguards.
- **Separate material from content.** The outer surface provides a stable
  reading background; button fills identify hit areas. Apply alpha to these
  backgrounds, never to text or icon parents. Keep hover, pressed and keyboard
  focus distinguishable without changing geometry. Reserve accent or inverse
  treatments for meaning, not decoration.

Preserve the existing system-font typography and keep the subtitle secondary.
The warm palette, fine edges and translucency support this hierarchy; opacity
adjustments alone did not resolve problems caused by spacing or composition.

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
power belongs in the overview header and reflects confirmed state.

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
slide, or scale on top. Internal result expansion remains 140ms OutCubic, with
search position fixed. Preserve immediate focus, Escape and click-out dismissal,
selection stability, and touchpad release momentum. Mouse-wheel input remains
native; the reusable touchpad controller adapts DMS's sampled velocity and
frame-based friction, without its extra in-gesture acceleration. Local pixel
scaling starts at DMS's upstream 3.5; it is independent of
styling. Preserve the native fallback toggle. Styling must not introduce startup
I/O, another service, or new result providers.

Pointer-selected row fill uses shared 80ms hover/release and 40ms press feedback.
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
stdin and input-only prompts, narrow widths, long paths, and both selection
variants. Run layout/input tests and render representative states offscreen.
Finish on the actual desktop: compositor blur, display scaling, font rendering,
and perceived contrast require that final visual check.

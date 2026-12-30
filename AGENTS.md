# Working on Harmony

Do not include Omarchy-derived implementations. Use external tools directly or
original Harmony implementations for required behavior; remove unused adapters.
Renaming copied code or deleting its attribution does not satisfy this rule.
Retain any applicable notices until the corresponding derived code is removed.
Other third-party components keep their own licenses and attribution.

The generic Capture strip and its Super+Ctrl+C shortcut are retired. Do not
reintroduce it or build recording/OCR backends to support that unused menu.
Native ScreenshotService/Launcher/Surface and its preview are separate and stay.

The notification service owns incoming cards, history data, DND and native
actions. History presentation belongs to the panel's shared `PanelPopover`.
Exchange display snapshots and versioned intents, not popup geometry or
native action objects.

Harmony handles account login and session locking, not disk unlock. Leave
early boot to the host's LUKS and Plymouth configuration; don't install
password agents or modify TPM enrollment from the greeter installer.
For greeter account discovery, do not keep a configured account list. Label
the manual username entry action `Other...`.
Apply the greeter's clipboard export restrictions to Polkit responses even
when PAM requests visible input. Visibility does not permit copying.

Selecting an exit node routes through it immediately. `None` stops routing;
there is no separate enable switch. Preserve the shared mouse-wheel glide
with per-surface travel distances. Voxtype processing should match the
greeter and lock screen's animated dots and show success or failure.
Harmony packages only the Voxtype theme, not a panel bridge or settings UI.

This checkout is the release source. Installed files under
`/usr/share/harmony` and `/usr/lib/harmony` are deployment outputs,
not another checkout. Never deploy source changes implicitly or restart the
desktop to verify packaging.

Read `harmony-panel/AGENTS.md` and the relevant design documentation before UI
work. Keep interactive button/key paths free of Python startup: handlers use
bounded requests to resident listeners instead.

The old automated test suite has been removed for a later rewrite. Do not
restore its runners, fixtures, known-red lists, or gates as part of routine work.
Run `make check` for static syntax checks, then build and inspect the Arch
package payloads in isolation. Neither establishes live rendering or hardware behavior.
Never use real connectivity, authentication, capture, power, or session actions
as an automated check.

`makepkg` builds from this checkout or an unpacked source archive, without
needing Git metadata or staging files in the index. See `README.md` and
`deploy/README.md`. New runtime
types need an explicit staging rule. Settings are defaults only, never copies
of a developer's live configuration or state.

`components/` is the panel's shared module, reached through
`harmony-panel/components`. `dmenu/components/` intentionally retains the
launcher's distinct deployed snapshot. Do not replace it with a symlink or
silently unify the versions while packaging.
Quickshell's standalone dmenu root cannot resolve a sibling singleton via
`../components`. Keep the two `dmenu/motion` file links to the shared motion
module so the installer stages it within the launcher root.

Canonical integration sources are `integrations/hyprland/harmony.lua`,
`integrations/voxtype/osd/harmony/`, and `systemd/`. Keep Harmony's Hyprland
rules together in `harmony.lua`; the installer does not edit the main compositor
configuration. The integration is additive: it may observe input but must not
claim or replace user-facing shortcuts. Keep event publishing in Lua limited to
transport and compositor facts; the resident panel owns supported actions,
value validation, and behavior.
No installation starts/enables services, reloads Hyprland, installs
OS packages, or changes the user's Voxtype configuration automatically.
Prefer compositor compatibility over coupling to ecosystem tools. Keep awake
belongs to Harmony's own idle handling; don't probe or manage external idle daemons.

The keybind reference reads described live bindings, never executes them, and
keeps each category intact. Balance columns using the actual row renderer's
measured height, not row counts. Sticky headers must remain unfaded and push off
at the next section; effect textures must stay viewport-bounded. Chords wrap
only between `+`-separated tokens, never inside a key name. Resolve physical codes
from the main keyboard's reported XKB configuration, keeping numeric fallback
and raw-code search when resolution is unavailable.
Display all four primary modifiers as Hyper and Ctrl+Alt+Shift as Meh, retaining
expanded spellings in search. Keep modifier hints inline with Esc; footer hints
and the empty filter use dmenu's dim 11px monospace styling. Typed queries keep
full ink. Match its 20px inset and 32px footer, with two spaces around separators.

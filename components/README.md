# Shared components

The top-level Qt Quick controls are service-free; see [STYLE.md](STYLE.md) for
their public API. The panel imports them through its local
`components -> ../components` symlink. The `auth/` subdirectory holds the shared
greeter and locker presentation, display sizing, and power controller. Its
consumers import it directly. Authentication backends stay in `login/` and `lock/`.

`PopupStyle` is a service-free, engine-local singleton. Its `palette` defaults
to `PopupPalette.defaults()`. A consumer root may bind one validated, complete
palette snapshot to it; controls update without reconstruction. Harmony uses
`appearance.popup` in its live settings. Independent consumers keep defaults
without owning a watcher. `PanelStyle.js` retains static layout/typography and
legacy default-color exports; adjustable popup fills bind to `PopupStyle`.
Register new shared QML types in `qmldir`: Quickshell uses its explicit type
list once a singleton manifest exists.

`ActionCatalogue.js` supplies the panel's action definitions, search, availability,
and activation plans without running actions. See [ACTIONS.md](ACTIONS.md) for
the consumer contract and execution boundary.

`BarIconSlot` accepts content declaring a fixed largest-state `layoutBounds`
rectangle. It preserves native artwork coordinates through translation, centers
the envelope vertically, and adds 10px padding per side from `PanelStyle.barIconGap`.
A row with zero spacing therefore has 20px between envelopes in any order. Current-state ink can be
smaller, but must not change the reservation or move neighboring controls.
Reserve maximum labels in the envelope. Inverse backgrounds use the interaction
rectangle, stay inside the button, and do not contribute to icon layout bounds.

`PopupHeader`, `PopupActionRow`, `PropertyRow`, and `PropertyList` implement the
[network reference pattern](STYLE.md#reference-network-popup). Disclosures use
`PopupActionRow.compact` and persistent `ExpandingSection` interiors. Interior
opacity and allocated height animate together for 180ms InOutCubic; native hosts remain fixed.

`PanelStyle.js` supplies numeric motion tokens. `PointerMotion` animates numeric
interaction amounts so live palette changes remain immediate. Controls expose
`animationsEnabled`; native hosts pass it through `PanelPopupFrame` to loaded
menus. Dropdown/context-menu entrances are 100ms, with immediate close.
Incoming task replacements use a separate 120ms OutCubic content fade.
`PopupActionRow.selectionIndicator` reserves an existing selector's check slot;
`selectionMarked` changes semantics immediately and fades only the checkmark.

Choice menus share `ChoiceDropdown` (frame), `PopupChoiceList` (bounded viewport
and scrollbar), and `PopupChoiceRow` (elision, inverse selection, separate hover/focus). These
are presentation-only: consumers supply models, selected/highlighted state,
keyboard policy and activation. `PopupSelector` supplies the shared closed field
and keyboard policy, with draft or request/readback commits. See [API](STYLE.md#choice-dropdown-presentation).

There is no automated suite; its rewrite is deferred. Follow the static and
user-run verification guidance in the [root README](../README.md). Check motion
interruption, collapse focus/input handling, task replacement, reduced motion,
stable slot bounds, and popup interaction when reviewing affected consumers.

# Text selection context menu

`SelectableLabel` handles Qt's platform context-menu request with an item-only
`TextContextMenu` (Copy and Select all). Inside `PanelPopupFrame`, one shared menu
uses `popupHost`; consumers include `textMenuSurface` in their native input mask
and call `closeTextContextMenu()` when dismissing the host. Selection and Ctrl+C
remain native text operations. Standalone labels use a lazily created item menu.

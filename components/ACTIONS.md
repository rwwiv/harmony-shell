# Shared action catalogue

`ActionCatalogue.js` is the service-free registry for launcher, action palette,
and bar actions. It does not launch processes, probe the desktop, read clipboard
content, or change existing UI behavior. Import it through the consumer's shared
`components` directory, like `PanelStyle.js`.

## Definitions

Each immutable definition contains a stable `id`, `label`, `category`, search
`keywords`, optional `description`, and an `execution` descriptor. IDs identify
behavior, not a position in a particular menu.

Execution kinds:

| Kind | Descriptor | Host responsibility |
| --- | --- | --- |
| `command` | `argv` array | Run the fixed executable/arguments; no shell interpolation |
| `panel` | `target` | Open the existing popover through its coordinator |
| `control` | `target` | Use the existing stateful service's operation |
| `workflow` | `target` | Open a form, selector, settings view, or search mode |

Multi-step workflows deliberately have no old `harmony-menu` fallback. Opening
recording controls must not stop a capture. Start/configure (`capture.record`)
and stop (`capture.stop`) are separate actions. Settings do not hardcode legacy
`.conf` paths or automatically restart services after opening an editor. Bar
visibility routes to its owner rather than calling a Waybar-specific script.

Command descriptors retain applicable existing helpers, including the current
Walker-backed keybindings viewer. These are explicitly commands, not a promise
that every helper's UI has already been migrated.

`accounts.online` is "Open Online Accounts", with fixed argv
`["launch-or-focus", "gnome-online-accounts-gtk"]`. Calendar uses that descriptor
on sign-in condition rows, described as "Opens Online Accounts". Its host waits
for successful helper completion before requesting popup dismissal; startup or
completion failure keeps the command available for retry. The catalogue itself
makes no launch or window matching claim; native V36 remains owner verification.

## Observation snapshot

Consumers supply data from their own services; catalogue functions do no I/O:

```js
const context = {
    commands: { "capture-screenshot": true, "capture-screenrecording": true },
    handlers: { "panel.audio": true, "control.dnd.toggle": true },
    features: { touchpad: true, touchscreen: false, suspend: true },
    state: { dnd: false, inhibited: false, recording: true }
};
```

- `commands`: executable discovery results, not assertions that all downstream
  dependencies will work. Omitted means not checked; false means unavailable.
- `handlers`: registered adapters keyed by `<kind>.<target>`. Register only
  after an adapter can actually perform the operation. Missing adapters disable
  their actions, including not-yet-built workflows.
- `features`: observed capabilities. Missing is unknown, not available.
- `state`: observed current state, never the last requested value. Boolean keys
  are `dnd`, `inhibited`, `nightlight`, `screensaver`, `barVisible`, `gaps`,
  `singleWindowRatio`, `touchpad`, `touchscreen`, and `recording`. True means
  enabled/active. `workspaceLayout` is a nonempty string. Missing, null, and
  incorrectly typed state disable actions that require it.

The `suspend` capability concerns actual platform/session permission, not the
old menu-only `suspend-off` flag. Capability/state freshness belongs to the host.

## API

- `all()`: immutable definitions in stable browsing order.
- `get(id)`: immutable definition or null.
- `describe(id, context)`: independent display row, or null for unknown ID.
  Includes `text`, `category`, `description`, `state`, `available`,
  `unavailableReason`, and `confirmation`.
- `search(query, context)`: case-insensitive, all-term substring matching across
  labels, current-state labels, categories, IDs, and keywords. Label-prefix
  matches come first; ties preserve browsing order. Empty query returns all
  rows. Disabled matches remain visible with reasons; consumers choose grouping.
- `prepare(id, context, confirmed)`: rechecks the current snapshot. Returns
  `{ok: true, actionId, execution}` or `{ok: false, error, message}`. Errors are
  `unknown-action`, `unavailable`, or `confirmation-required`.

Confirmation must be literal `true`. It cannot override missing dependencies
or unknown state. Logout, restart, shutdown, and clearing all reminders require
confirmation. Clipboard sharing is a preview workflow, not a direct send.
This is UI policy, not an authorization boundary; the host must collect consent
for the specific action and use a fresh snapshot at activation time.

## Execution boundary

The first stage stops at preparing a plan. Later hosts must enforce cancellation,
busy state, error reporting, and appropriate lifetimes: an interactive capture
picker must not be killed by a timeout intended only for a short launch handoff.
Never execute text from a search query, accept arbitrary argv from UI rows, or
mark a missing adapter available merely to enable its button.

Existing shortcuts, app/file result ordering, and launch latency are unchanged.
No action rows enter the live launcher until activation adapters are connected.

## Verification

Run the shared-component suite from this directory:

```sh
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl /usr/lib/qt6/bin/qmltestrunner -input tests
```

Catalogue tests use observation snapshots and inspect returned plans; they do
not execute commands or take over the desktop.

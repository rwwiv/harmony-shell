# Working on the Harmony panel

Read the [Harmony design language](DESIGN_LANGUAGE.md) first. It is the one
source of composition rules for the panel's popups, the bar's additions, the
OSD family and motion, with a worked example for each surface and each rule's
native status. `STYLE.md` records implementation contracts, the
[shared controls guide](../components/STYLE.md) documents component APIs, and
`README.md` describes behavior, configuration, domain safeguards and manual
verification. Where any of them disagrees with the guide, the guide decides. This
file holds only the workflow.

There is no automated suite; its rewrite is deferred. Follow the static and manual
checks in the [root README](../README.md). Do not exercise real session,
connectivity, power, recording, or idle actions. Native checks are user-run.

The process entrypoints include `../panel.qml`, `../notifications.qml`, and `../wallpaper.qml`, under one
common Quickshell config root. `PanelShell.qml` holds the shell implementation.
Keep IPC selectors separate from helper directories, and inject helper paths
from the entrypoints.
Use `CompositorIntegration.qml` for compositor data and events. Give shared
surfaces workspace and output facts or normalized bindings, not native window
objects or dispatch arguments. Keep resident helpers' compositor operations
in `compositor_backend.py`, not shared brightness, session, or idle policy.
Any future startup smoke checks must exercise the real entrypoint imports, not absolute
`file:` imports that bypass Quickshell's config-root scanner.

Before changing the live panel, inspect `systemctl --user cat harmony-shell.service`
for its coordinator. It runs the installed `~/.local/share/harmony/panel.qml`,
not the old `~/.config/quickshell` checkout.
Source edits alone do not update that installation. Deploy only the intended
runtime changes, preserving unrelated differences between source and installation.

Keep Python off interactive paths. User input, focus, popup opening and rendering
must not wait for a Python helper; existing asynchronous backend workers are not
permission to add Python to those paths.
Use [the backend contract](BACKEND.md) when moving a resident capability.

Before handing off a popup's presentation changes, check mapped label/background
bounds, not padding properties alone, and have the user inspect it at native scale.
Never run real wireless actions as a visual check.

Native compositor, focus, scale, and hardware behavior require user verification;
approved study sheets and synthetic tests do not establish live behavior.

# Working on the Harmony panel

Read the [Harmony design language](DESIGN_LANGUAGE.md) first. It is the one
source of composition rules for the panel's popups, the bar's additions, the
OSD family and motion, with a worked example for each surface and each rule's
native status. `STYLE.md` records implementation contracts, the
[shared controls guide](../components/STYLE.md) documents component APIs, and
`README.md` describes behavior, configuration, domain safeguards and test
commands. Where any of them disagrees with the guide, the guide decides. This
file holds only the workflow.

Use offline fixtures for verification; do not exercise real session, connectivity,
power, recording, or idle actions. See `README.md` for test commands.

The process entrypoints are `../panel.qml` and `../notifications.qml`, under one
common Quickshell config root. `PanelShell.qml` holds the shell implementation;
this directory's `shell.qml` is only a compatibility launcher. Keep IPC selectors
separate from helper directories, and inject helper paths from the entrypoints.
Startup smoke tests must exercise the real entrypoint imports, not absolute
`file:` imports that bypass Quickshell's config-root scanner.

`bash tests/run_tests.sh` is the default test loop: lint, then every fast test, one process
per test file, in about 75 s. `tests/tiers.txt` lists the slow tests, which wait for real
frames, pixels or the clock; `slow` runs them (about 450 s), `lint` the linters, `gates` the six
`check_*_panel.sh` scripts, `all` everything. While you work, run the area you are changing:
`group lint <name>...` runs the linters and that area's fast tests in seconds (`groups` lists
the names, from `tests/groups.txt`; end with `slow` or `all` for the rest of the area). A new
test is fast until `tiers.txt` lists it, and a test file that no group claims is warned
about: add it to `groups.txt`. A test of yours that takes 200 ms or more: `profile <file>` prints
the lines to add to `tiers.txt`. A failing test listed in `tests/known-red.txt` is tolerated; the
exit status is non-zero only for a `NEW RED:` name, and a listed test that passes is printed as
`NOW GREEN (remove from known-red.txt):`.

Before handing off a popup's presentation changes, run its focused gate
(`bash tests/check_<popup>_panel.sh`, one each for audio, battery, bluetooth,
controls, network and vpn, documented in `README.md`). Check mapped
label/background bounds, not padding properties alone. Use synthetic controllers
and inspect the new panel's native-scale preview. Never run real wireless actions
as a visual test.

Native compositor, focus, scale, and hardware behavior require user verification;
approved study sheets and synthetic tests do not establish live behavior.

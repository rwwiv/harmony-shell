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

`bash tests/run_tests.sh` is the default test loop: lint, then every test file outside
`tests/tiers.txt`, one process per file, in about 170 s. `slow` runs the files in
`tiers.txt` (about 317 s), `lint` the linters, `gates` the six `check_*_panel.sh` scripts,
`all` everything. A failing test listed in `tests/known-red.txt` is tolerated; the exit status
is non-zero only for a `NEW RED:` name, and a listed test that passes is printed as
`NOW GREEN (remove from known-red.txt):`.

Before handing off a popup's presentation changes, run its focused gate
(`bash tests/check_<popup>_panel.sh`, one each for audio, battery, bluetooth,
controls, network and vpn, documented in `README.md`). Check mapped
label/background bounds, not padding properties alone. Use synthetic controllers
and inspect the new panel's native-scale preview. Never run real wireless actions
as a visual test.

Native compositor, focus, scale, and hardware behavior require user verification;
approved study sheets and synthetic tests do not establish live behavior.

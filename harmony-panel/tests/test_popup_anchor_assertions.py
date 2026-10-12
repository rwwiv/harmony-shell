"""Replay hidden-host assertions offline, without importing or running Quickshell."""

import ast
import contextlib
import copy
import io
import os
import re
import subprocess
import tempfile
import unittest
from pathlib import Path

import test_popup_anchor as anchor


def geometry_checks(width=1200):
    fixed_x = width - anchor.RIGHT_INSET - anchor.FIXED_MODULE_WIDTH
    samples = []
    # Reveal, collapse, then reverse a partial reveal. Every non-rest phase
    # includes an intermediate frame; endpoints stay exact.
    phases = (
        [0],
        [0, anchor.DRAWER_WIDTH / 2, anchor.DRAWER_WIDTH],
        [anchor.DRAWER_WIDTH, anchor.DRAWER_WIDTH / 2, 0],
        [0, anchor.DRAWER_WIDTH / 4, anchor.DRAWER_WIDTH / 2],
        [anchor.DRAWER_WIDTH / 2, anchor.DRAWER_WIDTH / 4, 0],
    )
    for phase, widths in enumerate(phases):
        for drawer_width in widths:
            samples.append({
                "screen": "synthetic", "phase": phase, "screenWidth": width,
                "hostWidth": width, "implicitWidth": width,
                "hostHeight": anchor.BAR_HEIGHT, "frameHeight": anchor.BAR_HEIGHT,
                "frameWidth": width, "frameX": 0, "clockCenter": width / 2,
                "workspaceBackgroundX": anchor.WORKSPACE_BACKGROUND_X,
                "workspaceLabelX": anchor.WORKSPACE_BACKGROUND_X + 8,
                "calendarAlignment": "center", "trayAlignment": "right",
                "calendarWidth": 360, "calendarRight": max(8, (width - 360) / 2),
                "clockVisible": True, "clockFits": True,
                "drawerWidth": drawer_width, "fixedX": fixed_x,
                "expanderX": fixed_x - anchor.EXPANDER_WIDTH - drawer_width,
                "appRight": fixed_x,
                "popupRight": max(8, min(max(8, width - 368), anchor.RIGHT_INSET + anchor.FIXED_MODULE_WIDTH)),
                "contentY": (anchor.BAR_HEIGHT - anchor.BAR_CONTENT_HEIGHT) / 2,
                "hidden": True, "transparent": True, "frameAlpha": 0.5,
            })
    return {
        "barSamples": samples, "screenCount": 1, "hostCount": 1,
        "screenWidth": width, "popupWidth": 360, "contentWidth": 328, "padding": 16,
        "firstTriggerRight": 978, "secondTriggerRight": 942,
        "firstRightMargin": max(8, min(max(8, width - 368), 234)),
        "secondRightMargin": max(8, min(max(8, width - 368), 270)),
        "bottomMargin": 60,
        "stableNativeDimensions": True, "frameAndMaskFollowContent": True,
        "screenHosts": True, "primaryReservation": True,
        "inlineExpanded": True, "inlineFirstAnchor": True, "inlineSecondAnchor": True,
        "cornerCombinations": True, "hidden": True, "destroyedOwnerCleared": True,
        "lastOwnerCleared": True, "localWindows": True, "sharedIdentity": True,
    }


class PopupAnchorAssertionTests(unittest.TestCase):
    def test_native_trigger_and_mask_expressions_keep_exact_contracts(self):
        tree = ast.parse(Path(anchor.__file__).read_text())
        source = next(node.value for node in ast.walk(tree)
                      if isinstance(node, ast.Constant) and isinstance(node.value, str)
                      and "root.checks.dropdownSurfaceMasked =" in node.value)
        def expression(name):
            return re.search(rf"root\.checks\.{name} = ([\s\S]*?);", source)[1]
        qml = '''import QtQuick
import QtTest
TestCase {
    name: "AnchorExpressions"
    function triggerCheck(trigger, Style) { return TRIGGER; }
    function maskCheck(maskPopup, Intersection) { return MASK; }
    function maskFixture() {
        const surface = {width: 328, height: 124};
        return {menu: {dropdownSurface: surface}, mask: {regions: [
            {item: surface}, {item: null}, {intersection: 2, width: 0, height: 0}
        ]}};
    }
    function test_trigger_uses_optical_width_plus_gap() {
        verify(triggerCheck({layoutBounds: {width: 22}, width: 18 + GAP}, {barIconGap: GAP}));
        verify(!triggerCheck({layoutBounds: {width: 22}, width: 19 + GAP}, {barIconGap: GAP}));
        verify(!triggerCheck({layoutBounds: {width: 21}, width: 18 + GAP}, {barIconGap: GAP}));
    }
    function test_mask_includes_dropdown_text_menu_and_closed_clip() {
        verify(maskCheck(maskFixture(), {Intersect: 2}));
    }
    function test_missing_or_extra_mask_region_fails() {
        const mask = maskFixture();
        mask.mask.regions.pop(); verify(!maskCheck(mask, {Intersect: 2}));
        mask.mask.regions.push({intersection: 2, width: 0, height: 0}, {});
        verify(!maskCheck(mask, {Intersect: 2}));
    }
    function test_wrong_dropdown_identity_or_dimensions_fail() {
        let mask = maskFixture();
        mask.mask.regions[0].item = {width: 328, height: 124};
        verify(!maskCheck(mask, {Intersect: 2}));
        for (const field of ["width", "height"]) {
            mask = maskFixture(); mask.menu.dropdownSurface[field]++;
            verify(!maskCheck(mask, {Intersect: 2}));
        }
    }
    function test_open_text_menu_or_wrong_closed_clip_fails() {
        let mask = maskFixture(); mask.mask.regions[1].item = {};
        verify(!maskCheck(mask, {Intersect: 2}));
        for (const field of ["intersection", "width", "height"]) {
            mask = maskFixture(); mask.mask.regions[2][field]++;
            verify(!maskCheck(mask, {Intersect: 2}));
        }
    }
}
'''.replace("TRIGGER", expression("triggerEnvelope")).replace("MASK", expression("dropdownSurfaceMasked")).replace("GAP", str(anchor.ICON_GAP))
        with tempfile.TemporaryDirectory(prefix="anchor-expressions-", dir="/tmp/opencode") as directory:
            fixture = Path(directory) / "tst_AnchorExpressions.qml"
            fixture.write_text(qml)
            env = {key: value for key, value in os.environ.items()
                   if not key.startswith("HARMONY_") and key not in ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE")}
            env |= {"QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software"}
            result = subprocess.run(["/usr/lib/qt6/bin/qmltestrunner", "-input", str(fixture)],
                                    env=env, capture_output=True, text=True, timeout=10)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("7 passed, 0 failed", result.stdout)

    def check_geometry(self, checks):
        # Call only the pure assertion method, never the native test entrypoint.
        checker = anchor.PopupAnchorTests("test_popup_follows_trigger_edge_and_stays_above_panel")
        with contextlib.redirect_stdout(io.StringIO()):
            checker.check_geometry(copy.deepcopy(checks))

    def test_token_derived_reveal_and_reversal_pass(self):
        for width in (360, 376, 1200, 1920):
            with self.subTest(width=width):
                self.check_geometry(geometry_checks(width))

    def test_shifted_geometry_and_visibility_fail(self):
        changes = {
            "hostWidth": 1, "implicitWidth": 1, "hostHeight": 1,
            "frameWidth": 1, "frameHeight": 1, "frameX": 1,
            "clockCenter": 1, "workspaceBackgroundX": 1,
            "workspaceLabelX": 2, "calendarRight": 1, "calendarWidth": 1,
            "fixedX": 1, "expanderX": 1, "appRight": 1,
            "popupRight": 1, "contentY": 1, "frameAlpha": 0.1,
        }
        for field, shift in changes.items():
            with self.subTest(field=field):
                checks = geometry_checks()
                checks["barSamples"][2][field] += shift
                with self.assertRaises(AssertionError):
                    self.check_geometry(checks)
        for field, value in (
            ("hidden", False), ("transparent", False), ("clockVisible", False),
            ("calendarAlignment", "right"), ("trayAlignment", "center"),
        ):
            with self.subTest(field=field):
                checks = geometry_checks()
                checks["barSamples"][2][field] = value
                with self.assertRaises(AssertionError):
                    self.check_geometry(checks)

    def test_wrong_drawer_endpoint_or_reversal_fails(self):
        for phase, values in ((1, [0, 32, 64]), (2, [68, 34, 1]), (3, [0, 34, 17]), (4, [34, 17, 1])):
            with self.subTest(phase=phase):
                checks = geometry_checks()
                samples = [sample for sample in checks["barSamples"] if sample["phase"] == phase]
                for sample, drawer_width in zip(samples, values):
                    sample["drawerWidth"] = drawer_width
                    sample["expanderX"] = sample["fixedX"] - anchor.EXPANDER_WIDTH - drawer_width
                with self.assertRaises(AssertionError):
                    self.check_geometry(checks)

    def test_fixture_mask_placement_reservation_and_ownership_failures_are_not_ignored(self):
        checks = geometry_checks()
        for field, value in checks.items():
            if isinstance(value, bool):
                with self.subTest(field=field):
                    broken = copy.deepcopy(checks)
                    broken[field] = False
                    with self.assertRaises(AssertionError):
                        self.check_geometry(broken)


if __name__ == "__main__":
    unittest.main()

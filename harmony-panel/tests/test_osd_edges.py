"""Capture the production OSD in an offscreen native window, with fake readings."""

import json
import math
import os
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

from PIL import Image

PANEL = Path(__file__).resolve().parents[1]


class OsdEdgeTests(unittest.TestCase):
    def test_unmapped_native_window_requested_geometry(self):
        for dpr in (1, 1.25, 4 / 3, 1.3333334, 1.5, 2):
            with self.subTest(dpr=dpr):
                self.capture(dpr, hidden=True)

    def test_native_window_edges(self):
        # Include the exact external-monitor scale reported by Hyprland.
        for dpr in (1, 1.25, 4 / 3, 1.3333334, 1.5, 2):
            for rounded in (False, True):
                for heavy in (False, True):
                    with self.subTest(dpr=dpr, rounded=rounded, heavy=heavy):
                        self.capture(dpr, rounded, heavy)

    def test_fractional_border_attenuation_is_rejected(self):
        for dpr in (1.25, 4 / 3):
            with self.subTest(dpr=dpr):
                _, geometry, border = self.capture(dpr)
                border.putalpha(
                    border.getchannel("A").point(lambda alpha: round(alpha / 10))
                )
                with self.assertRaises(AssertionError):
                    self.assert_border_coverage(border, geometry)

    def capture(self, dpr, rounded=False, heavy=False, hidden=False):
        with tempfile.TemporaryDirectory(
            prefix="osd-edges-", dir="/tmp/opencode"
        ) as directory:
            root = Path(directory)
            config = root / "qml"
            config.mkdir()
            for path in PANEL.iterdir():
                if path.name != "shell.qml" and (
                    path.suffix in (".qml", ".js")
                    or path.name in ("components", "assets")
                ):
                    if path.is_dir():
                        shutil.copytree(path, config / path.name)
                    else:
                        shutil.copy2(path, config / path.name)
            source = (PANEL / "OsdSurface.qml").read_text()
            source = source.replace("PanelWindow {", "FloatingWindow {", 1)
            # Production assigns the target screen before native creation too.
            source = source.replace(
                "    id: root", "    id: root\n    screen: Quickshell.screens[0]", 1
            )
            source = source.replace("margins.top:", "readonly property real requestedTop:")
            source = source.replace(
                "required property var presentation",
                f"property var presentation: ({{selected: true, mapped: {str(not hidden).lower()}, animationsEnabled: false, "
                "snapshot: {kind: 'output', level: .65, muted: false, text: ''}})",
            )
            # Keep native integral sizing, real DPR, production paint and empty
            # input mask. Only layer-shell properties need a floating substitute.
            source = re.sub(
                r"^    (anchors\.top|margins\.top|exclusionMode|exclusiveZone|"
                r"focusable|WlrLayershell\.\w+):.*\n",
                "",
                source,
                flags=re.MULTILINE,
            )
            source = source.replace(
                "import QtQuick\n",
                'import QtQuick\nimport Quickshell.Io\nimport "components" as Shared\n'
                'import "assets/icons" as Icons\n',
            )
            # QsWindow's C++ contentItem cannot grabToImage without a QML engine.
            # This zero-inset item captures its complete viewport, not OsdView.
            source = source.replace(
                "    OsdPresentation {",
                "    Item {\n    id: canvas\n    anchors.fill: parent\n"
                "    OsdPresentation {",
            )
            source = source.replace("    mask: Region {}", "    }\n    mask: Region {}")
            source = source.rstrip()[:-1] + """
    Component.onCompleted: {
        Shared.PopupStyle.roundedCorners = ROUNDED;
        Icons.IconStyle.heavy = HEAVY;
    }
    FileView { id: result; path: Quickshell.env("TEST_OUTPUT"); preload: false }
    property bool borderOnly: false
    Timer {
        id: captureTimer
        interval: 200
        running: true
        onTriggered: {
            const paint = canvas.children[0];
            if (root.borderOnly) {
                canvas.grabToImage(image => {
                    if (!image.saveToFile(Quickshell.env("TEST_BORDER_IMAGE"))) throw new Error("Border capture failed");
                    Qt.quit();
                });
                return;
            }
            result.setText(JSON.stringify({width:root.width, height:root.height,
                implicitWidth:root.implicitWidth, implicitHeight:root.implicitHeight,
                viewportWidth:root.contentItem.width, viewportHeight:root.contentItem.height,
                dpr:root.devicePixelRatio, sizeScale:root.sizeScale,
                x:paint.x, y:paint.y, paintWidth:paint.width, paintHeight:paint.height,
                viewX:paint.children[0].x, viewY:paint.children[0].y,
                viewWidth:paint.children[0].width, viewHeight:paint.children[0].height,
                radius:paint.children[0].radius,
                borderWidth:paint.children[0].border.width,
                borderPixelAligned:paint.children[0].border.pixelAligned,
                edgeAlpha:paint.children[0].border.color.a, HOST_GEOMETRY}));
            if (HIDDEN) { Qt.quit(); return; }
            canvas.grabToImage(image => {
                if (!image.saveToFile(Quickshell.env("TEST_IMAGE"))) throw new Error("Capture failed");
                // Keep the original material capture; isolate only the edge for
                // coverage integration, without changing its geometry or paint.
                paint.children[0].color = "transparent";
                root.borderOnly = true;
                captureTimer.restart();
            });
        }
    }
}
"""
            (config / "shell.qml").write_text(
                source.replace("ROUNDED", str(rounded).lower())
                .replace("HEAVY", str(heavy).lower())
                .replace("HIDDEN", str(hidden).lower())
                .replace("HOST_GEOMETRY", (
                    "visible:root.visible, top:root.requestedTop, "
                    "screenHeight:root.screen ? root.screen.height : 0"
                    if hidden else "visible:root.visible"
                ))
            )
            runtime = root / "runtime"
            runtime.mkdir(mode=0o700)
            env = {
                key: value
                for key, value in os.environ.items()
                if not key.startswith("HARMONY_")
                and key not in ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE")
            } | {
                "QT_QPA_PLATFORM": "offscreen",
                "QT_QUICK_BACKEND": "rhi",
                "QSG_RHI_BACKEND": "opengl",
                "QT_SCALE_FACTOR": str(dpr),
                "XDG_RUNTIME_DIR": str(runtime),
                "XDG_CACHE_HOME": str(root / "cache"),
                "XDG_STATE_HOME": str(root / "state"),
                "TEST_OUTPUT": str(root / "result.json"),
                "TEST_IMAGE": str(root / "image.png"),
                "TEST_BORDER_IMAGE": str(root / "border.png"),
            }
            try:
                process = subprocess.run(
                    ["quickshell", "--path", str(config)],
                    env=env,
                    capture_output=True,
                    text=True,
                    timeout=10,
                    check=False,
                )
            except subprocess.TimeoutExpired as error:
                self.fail(str(error.stdout) + str(error.stderr))
            self.assertEqual(process.returncode, 0, process.stdout + process.stderr)
            for error in (
                "ERROR", "ReferenceError", "TypeError", "Unable to assign", "Binding loop"
            ):
                self.assertNotIn(error, process.stdout + process.stderr)
            geometry = json.loads((root / "result.json").read_text())
            self.assertAlmostEqual(geometry["dpr"], dpr)
            if hidden:
                self.assertFalse(geometry["visible"])
                inner_height = math.ceil(51.92 * geometry["sizeScale"])
                self.assertEqual(geometry["implicitWidth"], math.ceil(300 * geometry["sizeScale"]) + 48)
                self.assertEqual(geometry["implicitHeight"], inner_height + 48)
                available = max(0, geometry["screenHeight"] - inner_height)
                inset = min(8, math.floor(available / 2))
                old_top = max(inset, min(available - inset, math.floor(
                    geometry["screenHeight"] * .8 - inner_height / 2 + .5
                )))
                self.assertEqual(geometry["top"] + 24, old_top)
                return geometry
            self.assertEqual(geometry["width"], geometry["viewportWidth"])
            self.assertEqual(geometry["height"], geometry["viewportHeight"])
            frame_x = geometry["x"] + geometry["viewX"]
            frame_y = geometry["y"] + geometry["viewY"]
            for clearance in (
                frame_x, frame_y,
                geometry["width"] - frame_x - geometry["viewWidth"],
                geometry["height"] - frame_y - geometry["viewHeight"],
            ):
                self.assertGreaterEqual(clearance, 24, geometry)
            self.assertAlmostEqual(geometry["viewWidth"], 300 * geometry["sizeScale"])
            self.assertAlmostEqual(geometry["viewHeight"], 44 * geometry["sizeScale"])
            self.assertEqual(geometry["width"], math.ceil(geometry["viewWidth"]) + 48)
            self.assertEqual(geometry["height"], math.ceil(51.92 * geometry["sizeScale"]) + 48)
            self.assertAlmostEqual(geometry["radius"], geometry["viewHeight"] / 2)
            self.assertEqual(geometry["borderWidth"], 1)
            self.assertTrue(geometry["borderPixelAligned"])
            self.assertAlmostEqual(geometry["edgeAlpha"], 0.10, delta=0.00001)
            self.assertEqual(geometry["paintWidth"], geometry["width"])
            self.assertEqual(geometry["paintHeight"], geometry["height"])
            self.assertAlmostEqual(
                geometry["x"] + geometry["viewX"] + geometry["viewWidth"] / 2,
                geometry["viewportWidth"] / 2,
            )
            self.assertAlmostEqual(
                geometry["y"] + geometry["viewY"] + geometry["viewHeight"] / 2,
                geometry["viewportHeight"] / 2,
            )
            with Image.open(root / "image.png") as image:
                image = image.convert("RGBA")
                w, h = image.size
                left = math.floor(frame_x * dpr)
                top = math.floor(frame_y * dpr)
                right = math.ceil((frame_x + geometry["viewWidth"]) * dpr)
                bottom = math.ceil((frame_y + geometry["viewHeight"]) * dpr)
                # The entire native viewport is captured, including transparent clearance.
                for box in ((0, 0, w, top), (0, bottom, w, h),
                            (0, top, left, bottom), (right, top, w, bottom)):
                    self.assertIsNone(image.crop(box).getchannel("A").getbbox(), geometry)
                # A stadium has horizontal straight spans, but its vertical
                # extremities are the centres of semicircular caps, not spans.
                # Fractional coverage can split the 1px edge across two pixels.
                inset = math.ceil(geometry["radius"] * dpr) + 1
                depth = math.ceil(2 * dpr)
                cap_center_y = math.floor((frame_y + geometry["viewHeight"] / 2) * dpr)
                for side, length, point in (
                    ("top", right - left, lambda along, across: (left + along, top + across)),
                    ("bottom", right - left, lambda along, across: (left + along, bottom - 1 - across)),
                    ("left", 1, lambda along, across: (left + across, cap_center_y)),
                    ("right", 1, lambda along, across: (right - 1 - across, cap_center_y)),
                ):
                    positions = range(inset, length - inset) if length > 1 else (0,)
                    self.assertTrue(positions, (side, geometry))
                    for along in positions:
                        pixels = [
                            image.getpixel(point(along, across))
                            for across in range(depth)
                        ]
                        edge = [
                            pixel for pixel in pixels
                            if 0 < pixel[3] <= 26
                        ]
                        self.assertTrue(edge, (side, along, pixels, geometry))
                        # Integral edges and the wider 1.5x/2x raster edge have
                        # fully covered pixels. Demand the full 10%, not just ink.
                        fully_covered = dpr in (1, 1.5, 2) or (
                            dpr == 1.25 and side in ("left", "right")
                        )
                        if fully_covered:
                            self.assertTrue(
                                any(abs(pixel[3] - 26) <= 1 for pixel in edge),
                                (side, along, pixels, geometry),
                            )
                        for pixel in edge:
                            for channel, rgb in zip(pixel[:3], (180, 189, 195)):
                                expected = rgb * pixel[3] / 255
                                self.assertAlmostEqual(
                                    channel * pixel[3] / 255, expected, delta=1
                                )
                self.assertEqual(
                    image.getpixel((w // 2, top + math.ceil(5 * dpr))), (28, 25, 23, 191)
                )
                with Image.open(root / "border.png") as border:
                    border = border.convert("RGBA")
                    self.assertEqual(border.size, image.size)
                    self.assert_border_coverage(border, geometry)
                    return image.copy(), geometry, border.copy()

    def assert_border_coverage(self, image, geometry):
        dpr = geometry["dpr"]
        x = (geometry["x"] + geometry["viewX"]) * dpr
        y = (geometry["y"] + geometry["viewY"]) * dpr
        width = geometry["viewWidth"] * dpr
        height = geometry["viewHeight"] * dpr
        left, top = math.floor(x), math.floor(y)
        right, bottom = math.ceil(x + width), math.ceil(y + height)
        inset = math.ceil(geometry["radius"] * dpr) + 1
        depth = math.ceil(2 * dpr)
        cap_center_y = math.floor(y + height / 2)
        # Rectangle's default pixelAligned pen rounds AFTER DPR scaling:
        # qRound(border.width * dpr), not one fractional physical pixel strip.
        physical_width = math.floor(geometry["borderWidth"] * dpr + 0.5)
        expected = 255 * 0.10 * physical_width
        for side, length, point in (
            ("top", right - left, lambda along, across: (left + along, top + across)),
            ("bottom", right - left, lambda along, across: (left + along, bottom - 1 - across)),
            ("left", 1, lambda along, across: (left + across, cap_center_y)),
            ("right", 1, lambda along, across: (right - 1 - across, cap_center_y)),
        ):
            positions = range(inset, length - inset) if length > 1 else (0,)
            self.assertTrue(positions, (side, geometry))
            for along in positions:
                pixels = [image.getpixel(point(along, across)) for across in range(depth)]
                alpha = [pixel[3] for pixel in pixels]
                # Each stored alpha can round by <1. At the cap centre, the
                # subpixel radial departure is also below one alpha unit.
                self.assertAlmostEqual(
                    sum(alpha), expected, delta=depth,
                    msg=str((side, along, alpha, geometry)),
                )
                # Coverage-weighted RGB over the same depth must retain the
                # configured edge ink, independently of the surface underneath.
                for channel, rgb in enumerate((180, 189, 195)):
                    actual = sum(pixel[channel] * pixel[3] / 255 for pixel in pixels)
                    self.assertAlmostEqual(
                        actual, rgb * sum(alpha) / 255, delta=depth,
                        msg=str((side, along, pixels, geometry)),
                    )


if __name__ == "__main__":
    unittest.main()

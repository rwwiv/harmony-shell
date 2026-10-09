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
            source = source.replace("margins.top:", "readonly property real requestedTop:")
            source = source.replace(
                "required property var presentation",
                f"property var presentation: ({{selected: true, mapped: {str(not hidden).lower()}, "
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
    Timer {
        interval: 200
        running: true
        onTriggered: {
            const paint = canvas.children[0];
            result.setText(JSON.stringify({width:root.width, height:root.height,
                implicitWidth:root.implicitWidth, implicitHeight:root.implicitHeight,
                viewportWidth:root.contentItem.width, viewportHeight:root.contentItem.height,
                dpr:root.devicePixelRatio, sizeScale:root.sizeScale,
                x:paint.x, y:paint.y, paintWidth:paint.width, paintHeight:paint.height,
                viewX:paint.children[0].x, viewY:paint.children[0].y,
                viewWidth:paint.children[0].width, viewHeight:paint.children[0].height,
                radius:paint.children[0].radius, HOST_GEOMETRY}));
            if (HIDDEN) { Qt.quit(); return; }
            canvas.grabToImage(image => {
                if (!image.saveToFile(Quickshell.env("TEST_IMAGE"))) throw new Error("Capture failed");
                Qt.quit();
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
            env = os.environ | {
                "QT_QPA_PLATFORM": "offscreen",
                "QT_QUICK_BACKEND": "rhi",
                "QSG_RHI_BACKEND": "opengl",
                "QT_SCALE_FACTOR": str(dpr),
                "XDG_RUNTIME_DIR": str(runtime),
                "XDG_CACHE_HOME": str(root / "cache"),
                "XDG_STATE_HOME": str(root / "state"),
                "TEST_OUTPUT": str(root / "result.json"),
                "TEST_IMAGE": str(root / "image.png"),
            }
            env.pop("WAYLAND_DISPLAY", None)
            env.pop("HYPRLAND_INSTANCE_SIGNATURE", None)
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
                inner_height = math.ceil(44 * geometry["sizeScale"])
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
            self.assertEqual(geometry["height"], math.ceil(geometry["viewHeight"]) + 48)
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
                # Straight spans on every side, away from corners and controls.
                # Check premultiplied edge RGB AND 10% alpha, not merely ink.
                inset = math.ceil(14 * geometry["sizeScale"] * dpr)
                depth = math.ceil(2 * dpr)
                for side, length, point in (
                    ("left", bottom - top, lambda along, across: (left + across, top + along)),
                    ("right", bottom - top, lambda along, across: (right - 1 - across, top + along)),
                    ("top", right - left, lambda along, across: (left + along, top + across)),
                    ("bottom", right - left, lambda along, across: (left + along, bottom - 1 - across)),
                ):
                    for along in range(inset, length - inset):
                        pixels = [
                            image.getpixel(point(along, across))
                            for across in range(depth)
                        ]
                        # Rounded geometry antialiases fractional coverage; square
                        # edges must retain the complete 10% alpha on every span.
                        edge = [
                            pixel for pixel in pixels
                            if (0 < pixel[3] <= 26 if rounded
                                else abs(pixel[3] - 26) <= 1)
                        ]
                        self.assertTrue(edge, (side, along, pixels, geometry))
                        for pixel in edge:
                            for channel, rgb in zip(pixel[:3], (180, 189, 195)):
                                expected = rgb * pixel[3] / 255
                                self.assertAlmostEqual(
                                    channel * pixel[3] / 255, expected, delta=1
                                )
                self.assertEqual(
                    image.getpixel((w // 2, top + math.ceil(5 * dpr))), (28, 25, 23, 191)
                )
                return image.copy(), geometry


if __name__ == "__main__":
    unittest.main()

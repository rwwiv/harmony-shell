"""Production bar/OSD paint and host contracts, without compositor or services."""

import json
import math
import os
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

from PIL import Image, ImageDraw

PANEL = Path(__file__).resolve().parents[1]
SOURCE = """import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "."
import "components/PanelStyle.js" as Style
import "OsdPlacement.js" as Placement
Scope {
    id: root
    property var screen: ({width: 800, height: 240})
    property var fixtureDprs: FIXTURE_DPRS
    readonly property real fixtureDpr: fixtureDprs[step % fixtureDprs.length]
    property bool presentationVisible: barVisibility.shown
    readonly property bool osdFullscreen: osdPresentation.fullscreen
    BAR_VISIBILITY
    property bool animationsEnabled: false
    property int osdHostCreations: 0
    readonly property var overlay: osdLoader.item
    BAR_HEIGHT
    property int edgeInset: 12
    property bool ownsPopup: false
    property var selectedControl: null
    property var services: fakeServices
    property var coordinator: fakeCoordinator
    property Component leftContentComponent: empty
    property Component contentComponent: empty
    BarVisibility { id: barVisibility; coordinator: fakeCoordinator }
    QtObject {
        id: fakeServices
        property bool primaryPanel: PRIMARY
        property var clock: ({date: new Date(2026, 9, 1, 12, 34)})
    }
    QtObject {
        id: fakeCoordinator
        property bool visible: false
        property var current: null
        function dismiss(host) {}
    }
    QtObject {
        id: sharedPopup
        property bool opened: false
        function cancelMapping() {}
    }
    QtObject {
        id: controller
        property var targetScreen: root.screen
        property bool shown: false
        property var snapshot: ({kind: "brightness", level: 0.5, muted: false, text: ""})
    }
    OsdPresentationState {
        id: osdPresentation
        screen: root.screen
        controller: controller
        available: fakeServices.primaryPanel
        fullscreen: false
        animationsEnabled: false
    }
    Component { id: empty; Item { width: 100; height: 28 } }
    PRODUCTION_WINDOW
    FileView { id: output; path: Quickshell.env("TEST_OUTPUT"); preload: false }
    property int step: 0
    property var samples: []
    function geometry(item) { return {x: item.x, y: item.y, width: item.width, height: item.height}; }
    Timer {
        interval: 80
        running: true
        repeat: true
        onTriggered: {
            stop();
            const sample = {host: geometry(panel), frame: geometry(frame),
                left: geometry(leftContent), right: geometry(content), clock: geometry(clockButton),
                corner: geometry(cornerIndicators), zone: panel.exclusiveZone,
                input: panel.mask.item === frame, attached: osdPresentation.attached,
                standalone: osdPresentation.standalone, osdHeight: overlay.children[0].height,
                osd: Object.assign(geometry(overlay), {x: overlay.mapToItem(canvas, 0, 0).x}), osdVisible: overlay.visible,
                osdNamespace: overlay.surfaceNamespace, osdHostCreations: root.osdHostCreations,
                 osdInputEmpty: overlay.mask.item === null,
                   paint: geometry(overlay.children[0]),
                   view: geometry(overlay.children[0].children[0]),
                  radius: overlay.children[0].children[0].radius,
                  borderWidth: overlay.children[0].children[0].border.width,
                osdKeyboardNone: overlay.keyboardFocus === WlrKeyboardFocus.None,
                osdOverlay: overlay.hostLayer === WlrLayer.Overlay,
                osdZone: overlay.exclusiveZone, osdFocusable: overlay.focusable,
                top: panel.hostLayer === WlrLayer.Top, bottom: panel.hostLayer === WlrLayer.Bottom,
                requestedMapping: panel.requestedMapping};
            root.samples.push(sample);
            canvas.grabToImage(image => {
                if (!image.saveToFile(Quickshell.env("TEST_IMAGE") + root.step + ".png"))
                    throw new Error("Capture failed");
                root.step++;
                if (root.step === 1) controller.shown = true;
                else if (root.step === 2) {
                    // Queue an event before replacing its namespace host in the
                    // same turn; the destroyed view must not run a stale callback.
                    controller.snapshot = {kind: "brightness", level: 0.8, muted: false, text: ""};
                    root.animationsEnabled = true;
                }
                else if (root.step === 3) osdPresentation.fullscreen = true;
                else if (root.step === 4) { osdPresentation.fullscreen = false; osdPresentation.barVisible = false; }
                else if (root.step === 5) { osdPresentation.barVisible = true; controller.shown = false; }
                else if (root.step === 6) { controller.targetScreen = null; controller.shown = true; }
                else if (root.step === 7) controller.targetScreen = root.screen;
                else if (root.step === 8) controller.shown = false;
                else if (root.step === 9) root.animationsEnabled = false;
                else if (root.step === 10) barVisibility.hide();
                else if (root.step === 11) barVisibility.show();
                else { output.setText(JSON.stringify(root.samples)); Qt.quit(); return; }
                restart();
            });
        }
    }
}
"""


def production_window():
    source = (PANEL / "PanelInstance.qml").read_text()
    start = source.index("    PanelWindow {")
    end = source.index("\n    Component {\n        id: workspaces", start)
    window = source[start:end]
    # Only the platform host changes. All production paint/layout/input bindings
    # run verbatim. Layer-shell reservation is a source contract, not live proof.
    window = window.replace("PanelWindow {", "FloatingWindow {", 1)
    window = window.replace("screen: root.screen", "screen: Quickshell.screens[0]")
    window = window.replace("WlrLayershell.layer:", "property int hostLayer:")
    window = window.replace(
        "visible: root.barVisible",
        "visible: true\n        property bool requestedMapping: root.barVisible",
    )
    window = re.sub(r"        WlrLayershell\.[^\n]+\n", "", window)
    window = re.sub(r"        (anchors|margins) \{[^}]+\}\n", "", window)
    window = window.replace("        exclusionMode: ExclusionMode.Normal\n", "")
    window = window.replace(
        "        exclusiveZone:", "        property int exclusiveZone:"
    )
    window = window.replace(
        "        Rectangle {\n            id: frame",
        "        Item {\n        id: canvas\n        width: parent.width\n        height: root.screen.height\n        Rectangle {\n            id: frame",
        1,
    )
    window = window.rstrip()[:-1] + production_osd_loader() + "}\n    }\n"
    return window


def production_osd_loader():
    source = (PANEL / "PanelInstance.qml").read_text()
    start = source.index("    Loader {", source.index("    OsdPresentationState {"))
    end = source.index("\n    // Platform panel", start)
    loader = source[start:end].replace("OsdSurface {", "OsdFixture {")
    loader = loader.replace("id: osdHost", "id: osdLoader")
    loader = loader.replace(
        "Loader {",
        "Loader {\n        x: (parent.width - width) / 2",
        1,
    )
    return (
        production_overlay().replace(
            "Item {",
            "component OsdFixture: Item {\n    property var screen\n    property real devicePixelRatio: root.fixtureDpr\n    Component.onCompleted: root.osdHostCreations++",
            1,
        )
        + loader
    )


def production_overlay():
    source = (PANEL / "OsdSurface.qml").read_text()
    source = source[source.index("PanelWindow {") :]
    source = source.replace("PanelWindow {", "Item {", 1)
    source = source.replace("id: root", "id: overlay").replace("root.", "overlay.")
    source = source.replace(
        "required property var presentation",
        "property var presentation: osdPresentation",
    )
    source = source.replace('    color: "transparent"\n', "")
    source = source.replace(
        "    anchors.top: true", "    x: (parent.width - width) / 2"
    )
    source = source.replace("margins.top:", "y:")
    source = source.replace("exclusionMode:", "property int exclusionMode:")
    source = source.replace("exclusiveZone:", "property int exclusiveZone:")
    source = source.replace("focusable:", "property bool focusable:")
    source = source.replace("WlrLayershell.layer:", "property int hostLayer:")
    source = source.replace(
        "WlrLayershell.keyboardFocus:", "property int keyboardFocus:"
    )
    source = re.sub(r"    WlrLayershell.namespace:[^\n]+\n", "", source)
    return source.replace("mask: Region", "property var mask: Region")


class OsdSurfaceTests(unittest.TestCase):
    def test_primary_geometry_alpha_field_and_comparison_gate(self):
        self.render_surface(True)

    def test_comparison_stays_bar_height_without_feedback(self):
        self.render_surface(False)

    def test_size_multiplier_scales_all_geometry(self):
        self.render_surface(True, size_scale=1.2)

    def test_fractional_display_scale_sizes(self):
        for dpr in (1.5, 4 / 3, 1, 0):
            with self.subTest(dpr=dpr):
                self.render_surface(True, dpr=dpr)

    def test_manual_size_combines_with_display_scale(self):
        self.render_surface(True, size_scale=1.2, dpr=4 / 3)

    def test_display_scale_changes_update_both_host_variants(self):
        self.render_surface(True, dpr=[0, 2, 4 / 3, 1.5, 1, 3])

    def render_surface(self, primary, preview=None, size_scale=1.0, dpr=2):
        dprs = dpr if isinstance(dpr, list) else [dpr]
        with tempfile.TemporaryDirectory(
            prefix="osd-surface-", dir="/tmp/opencode"
        ) as directory:
            root = Path(directory)
            config = root / "qml"
            config.mkdir()
            for path in PANEL.iterdir():
                if path.name != "shell.qml" and (
                    path.suffix in (".qml", ".js")
                    or path.name in ("components", "assets")
                ):
                    # Snapshot inputs so concurrent edits cannot trigger a live
                    # Quickshell reload halfway through the offscreen capture.
                    if path.is_dir():
                        shutil.copytree(path, config / path.name)
                    else:
                        shutil.copy2(path, config / path.name)
                    if path.name == "components" and size_scale != 1.0:
                        style = config / path.name / "PanelStyle.js"
                        style.write_text(
                            style.read_text().replace(
                                "var osdSizeScale = 1.0;",
                                f"var osdSizeScale = {size_scale};",
                            )
                        )
            (config / "shell.qml").write_text(
                SOURCE.replace("PRODUCTION_WINDOW", production_window())
                .replace("FIXTURE_DPRS", json.dumps(dprs))
                .replace("PRIMARY", str(primary).lower())
                .replace("BAR_HEIGHT", self.production_property("barHeight"))
                .replace("BAR_VISIBILITY", self.production_property("barVisible"))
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
                "XDG_RUNTIME_DIR": str(runtime),
                "XDG_CACHE_HOME": str(root / "cache"),
                "XDG_STATE_HOME": str(root / "state"),
                "TEST_OUTPUT": str(root / "result.json"),
                "TEST_IMAGE": str(root / "surface"),
            }
            try:
                result = subprocess.run(
                    ["quickshell", "--path", str(config)],
                    env=env,
                    capture_output=True,
                    text=True,
                    timeout=10,
                    check=False,
                )
            except subprocess.TimeoutExpired as error:
                self.fail(str(error.stdout) + str(error.stderr))
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            for error in (
                "ERROR",
                "ReferenceError",
                "TypeError",
                "Unable to assign",
                "Binding loop",
            ):
                self.assertNotIn(error, result.stdout + result.stderr)
            samples = json.loads((root / "result.json").read_text())
            self.assertEqual(len(samples), 12)
            for index, sample in enumerate(samples):
                dpr = dprs[index % len(dprs)]
                boost = min(1.25, max(1, math.sqrt(2 / dpr))) if dpr > 0 else 1
                paint_width = 300 * size_scale * boost
                width = math.ceil(paint_width) + 48
                paint_height = 44 * size_scale * boost
                reserved_height = math.ceil(51.92 * size_scale * boost)
                height = reserved_height + 48
                left = (800 - width) / 2
                top = math.floor(240 * 0.8 - reserved_height / 2 + 0.5) - 24
                self.assertEqual(sample["osdHeight"], height)
                self.assertEqual(sample["paint"]["width"], width)
                self.assertEqual(sample["paint"]["height"], height)
                self.assertEqual(sample["paint"]["x"], 0)
                self.assertEqual(sample["paint"]["y"], 0)
                self.assertAlmostEqual(sample["view"]["width"], paint_width)
                self.assertAlmostEqual(sample["view"]["height"], paint_height)
                self.assertAlmostEqual(
                    sample["view"]["y"], (height - paint_height) / 2
                )
                self.assertAlmostEqual(sample["view"]["x"], (width - paint_width) / 2)
                # Compare mapped frame coordinates against the previous unpadded host.
                old_width = math.ceil(paint_width)
                old_height = reserved_height
                old_top = math.floor(240 * 0.8 - old_height / 2 + 0.5)
                self.assertAlmostEqual(
                    sample["osd"]["x"] + sample["paint"]["x"] + sample["view"]["x"],
                    (800 - old_width) / 2 + (old_width - paint_width) / 2,
                )
                self.assertAlmostEqual(
                    sample["osd"]["y"] + sample["paint"]["y"] + sample["view"]["y"],
                    old_top + (old_height - paint_height) / 2,
                )
                radius = paint_height / 2
                self.assertAlmostEqual(sample["radius"], radius)
                self.assertEqual(sample["borderWidth"], 1)
                self.assertEqual(sample["host"]["height"], 38)
                self.assertEqual(sample["zone"], 38 if primary else 0)
                self.assertEqual(
                    sample["frame"], {"x": 0, "y": 0, "width": 800, "height": 38}
                )
                self.assertTrue(sample["input"])
                for name in ("left", "right", "clock", "corner"):
                    self.assertEqual(sample[name], samples[0][name])
                    self.assertAlmostEqual(
                        sample[name]["y"] + sample[name]["height"] / 2, 19
                    )
                self.assertAlmostEqual(
                    sample["clock"]["x"] + sample["clock"]["width"] / 2, 400
                )
                self.assertEqual(sample["attached"], primary and index in (1, 2, 7))
                self.assertEqual(sample["standalone"], primary and index in (3, 4))
                self.assertEqual(sample["bottom"], index == 3)
                self.assertEqual(sample["top"], index != 3)
                self.assertEqual(
                    sample["osdVisible"], primary and index in (1, 2, 3, 4, 7)
                )
                self.assertEqual(
                    sample["osd"],
                    {
                        "x": left,
                        "y": top,
                        "width": width,
                        "height": height,
                    },
                )
                self.assertTrue(sample["osdInputEmpty"])
                self.assertTrue(sample["osdKeyboardNone"])
                self.assertTrue(sample["osdOverlay"])
                self.assertFalse(sample["osdFocusable"])
                self.assertEqual(sample["osdZone"], 0)
                self.assertEqual(
                    sample["osdHostCreations"],
                    1 if index < 2 else 2 if index < 9 else 3,
                )
                self.assertEqual(
                    sample["osdNamespace"],
                    "harmony-osd-static" if index < 2 or index >= 9 else "harmony-osd",
                )
                self.assertEqual(sample["requestedMapping"], index != 10)
                with Image.open(root / f"surface{index}.png") as image:
                    image = image.convert("RGBA")
                    alpha = image.getpixel((1, 1))[3]
                    self.assertIn(alpha, (127, 128))
                    reveal_height = height if sample["osdVisible"] else 0
                    paint_center_x = left + width / 2
                    paint_center_y = top + height / 2
                    # Every extension pixel: none may paint outside the OSD.
                    foreground_pixels = 0
                    for y in range(38, image.height):
                        for x in range(image.width):
                            value = image.getpixel((x, y))[3]
                            if (
                                left <= x + 0.5 < left + width
                                and y >= sample["osd"]["y"]
                                and y < sample["osd"]["y"] + reveal_height
                            ):
                                # Distance from a pixel center to the rounded edge.
                                # Check the entire shape, not a square-corner proxy.
                                dx = max(
                                    abs(x + 0.5 - paint_center_x)
                                    - (paint_width / 2 - radius),
                                    0,
                                )
                                dy = max(
                                    abs(y + 0.5 - paint_center_y)
                                    - (paint_height / 2 - radius),
                                    0,
                                )
                                distance = math.hypot(dx, dy) - radius
                                if distance > 1:
                                    self.assertEqual(value, 0, (index, x, y))
                                elif distance >= -2:
                                    # Fractional positions leave an antialiased edge.
                                    self.assertLessEqual(value, 192, (index, x, y))
                                else:
                                    self.assertGreaterEqual(value, 191, (index, x, y))
                                foreground_pixels += value > 192
                            else:
                                self.assertEqual(value, 0, (index, x, y))
                    if primary and index in (1, 2, 3, 4, 7):
                        self.assertGreater(foreground_pixels, 0)
                    else:
                        self.assertEqual(foreground_pixels, 0)
                    if reveal_height and sample["attached"]:
                        self.assertEqual(
                            image.getpixel((int(paint_center_x), top - 1))[3], 0
                        )
                        self.assertIn(
                            image.getpixel(
                                (int(paint_center_x), math.ceil(paint_center_y - paint_height / 2) + 2)
                            )[3],
                            (191, 192),
                        )
            if preview:
                # Composite captured production pixels over a flat backdrop.
                # This demonstrates geometry and fill, not compositor blur.
                sheet = Image.new("RGBA", (832, 584), "#4b545b")
                draw = ImageDraw.Draw(sheet)
                draw.text(
                    (16, 12),
                    "OFFSCREEN PRODUCTION PAINT - no compositor blur",
                    fill="white",
                )
                for row, (index, label) in enumerate(
                    ((1, "Opened"), (2, "Updated level"))
                ):
                    y = 40 + row * 268
                    draw.text((16, y), label, fill="white")
                    with Image.open(root / f"surface{index}.png") as image:
                        sheet.alpha_composite(image.convert("RGBA"), (16, y + 18))
                sheet.convert("RGB").save(preview)

    def production_property(self, name):
        source = (PANEL / "PanelInstance.qml").read_text()
        return next(
            line.strip()
            for line in source.splitlines()
            if re.search(rf"property \w+ {name}:", line)
        )

    def test_native_reservation_input_and_popover_contract(self):
        source = (PANEL / "PanelInstance.qml").read_text()
        self.assertIn("readonly property bool barVisible: presentationVisible", source)
        self.assertIn("OsdPlacement.fullscreen(", source)
        self.assertIn(
            "WlrLayershell.layer: root.osdFullscreen ? WlrLayer.Bottom : WlrLayer.Top",
            source,
        )
        self.assertNotIn("FullscreenState", (PANEL / "PanelShell.qml").read_text())
        self.assertIn(
            "implicitHeight: root.barHeight",
            source,
        )
        self.assertIn(
            "exclusiveZone: root.services.primaryPanel === true ? root.barHeight : 0",
            source,
        )
        self.assertIn("exclusionMode: ExclusionMode.Normal", source)
        self.assertIn("panelHeight: root.barHeight", source)
        self.assertNotIn("OsdPresentation {", source)
        self.assertEqual(source.count("OsdSurface {"), 2)
        self.assertIn(
            "sourceComponent: root.animationsEnabled ? animatedOsd : staticOsd", source
        )
        self.assertIn('surfaceNamespace: "harmony-osd-static"', source)
        standalone = (PANEL / "OsdSurface.qml").read_text()
        self.assertEqual(standalone.count("OsdPresentation {"), 1)
        self.assertIn(
            "visible: presentation.selected && presentation.mapped", standalone
        )
        self.assertIn(
            "margins.top: Placement.top(screen ? screen.height : 0, implicitHeight - 2 * Style.osdSurfacePadding) - Style.osdSurfacePadding",
            standalone,
        )
        self.assertIn("exclusionMode: ExclusionMode.Ignore", standalone)
        self.assertIn("WlrLayershell.layer: WlrLayer.Overlay", standalone)
        self.assertIn(
            "implicitHeight: Math.ceil(Math.max(Style.osdHeight, Style.osdMutedHeight) * sizeScale) + 2 * Style.osdSurfacePadding", standalone
        )
        self.assertIn(
            "implicitWidth: Math.ceil(Math.max(Style.osdWidth, Style.osdMutedWidth) * sizeScale) + 2 * Style.osdSurfacePadding", standalone
        )
        self.assertIn("sizeScale: root.sizeScale", standalone)
        self.assertIn(
            "readonly property real sizeScale: Style.osdSizeScale * Placement.sizeBoost(root.devicePixelRatio, Style.osdReferenceScale, Style.osdMaxSizeBoost)",
            standalone,
        )
        self.assertIn("x: (parent.width - width) / 2", standalone)
        self.assertIn("y: (parent.height - height) / 2", standalone)
        self.assertIn("mask: Region {}", standalone)
        self.assertIn("focusable: false", standalone)
        self.assertIn("WlrLayershell.keyboardFocus: WlrKeyboardFocus.None", standalone)
        self.assertIn("exclusiveZone: 0", standalone)
        self.assertIn("popupGrab.requestFocus(popup, explicitRequest);", source)
        self.assertIn("NativeFocusHandoff {", source)
        self.assertIn(
            "windows: [sharedPopup, connectivityPopup].concat(root.coordinator.bars)",
            source,
        )
        handoff = (PANEL / "NativeFocusHandoff.qml").read_text()
        self.assertIn("grab.windows = [window];", handoff)
        self.assertIn("grab.windows = Qt.binding(() => root.windows);", handoff)

    def test_compositor_motion_matches_actual_dmenu_rule(self):
        source = (Path.home() / ".config/hypr/looknfeel.lua").read_text()

        def rule(name):
            return re.search(
                rf'hl.layer_rule\(\{{\s*name\s*=\s*"{name}",.*?\n\}}\)',
                source,
                re.DOTALL,
            ).group()

        for name in ("qs-dmenu", "harmony-osd"):
            self.assertRegex(rule(name), r'animation\s*=\s*"fade"')
            self.assertRegex(rule(name), r"no_anim\s*=\s*false")
        for name in ("harmony-osd", "harmony-osd-static"):
            self.assertNotIn("xray", rule(name))
            self.assertRegex(rule(name), r"blur\s*=\s*true")
            self.assertRegex(rule(name), r"ignore_alpha\s*=\s*0[,\s]")
        self.assertRegex(rule("harmony-osd-static"), r"no_anim\s*=\s*true")


if __name__ == "__main__":
    unittest.main()

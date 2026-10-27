"""Rasterize the production panel with synthetic services, offscreen only."""

import json
import os
import shutil
import subprocess
import tempfile
import unittest
from itertools import pairwise
from pathlib import Path

from PIL import Image, ImageChops

SOURCE = """
import QtQuick
import Quickshell
import Quickshell.Io
import "." as Panel
import "."
import "components/PanelStyle.js" as Style
import "InputLevel.js" as InputLevel
import "assets/icons" as Icons
Scope {
    id: root
    property bool animationsEnabled: false
    Panel.PopupCoordinator { id: globalCoordinator }
    property var coordinator: globalCoordinator
    property var popup: fixturePopup
    QtObject {
        id: fixturePopup
        property bool opened: false
        function close() { opened = false; }
    }
    property var services: serviceData
    property var screen: ({name: "controls-screen"})
    property bool ownsPopup: false
    // Production's default (panel.studyLayout absent); one render sets false.
    property bool desktopStudyEnabled: true
    signal captureRequested(string mode, var screen)
    property int edgeInset: 12
    readonly property int barHeight: 38
    property Component contentComponent: buttons
    QtObject {
        id: serviceData
        property var settings: ({snapshot: {panel: {launcherButton: false}}})
        property var trayItems: []
        property var clock: ({date: new Date(2026, 8, 30, 12, 34)})
        property var dndState: ({enabled: true, actionBusy: false, errorText: ""})
        property var idleState: ({enabled: false, actionBusy: false, errorText: ""})
        property var vpnState: ({snapshot: null, errorText: "", available: false, canToggle: false, actionBusy: false})
        property var bluetoothState: ({snapshot: null})
        property var captureState: null
        property var recordingState: null
        property var notificationState: null
        property var notificationCalls: []
        property var notificationList: ({toggle: (screen, keyboard) => notificationCalls = notificationCalls.concat([{screen: screen.name, keyboard: keyboard, popupVisible: root.coordinator.visible}])})
        property var networkState: ({snapshot: {available: true, connected: true, kind: "ethernet", signal: 100}})
        property var batteryState: ({snapshot: {ready: true, present: true, percentage: 1, state: "FullyCharged", onBattery: false, holdSnapshot: {known: true, holding: true}}})
        property var bluetoothActions: ({errorText: "", failure: ""})
        property var networkActions: ({errorText: ""})
        property var batteryActions: ({errorText: ""})
        property var powerProfiles: ({profiles: [], activeProfile: ""})
        property var audioStreams: ({recordingRows: [], playbackRows: [], errorText: ""})
        property var audioInput: ({node: {audio: {volume: 1}}, microphone: true, available: true, muted: false, deviceName: "Fixture", deviceRows: [], actionError: ""})
        property var audioOutput: ({node: {audio: {volume: 1}}, microphone: false, available: true, muted: false, deviceName: "Fixture", deviceRows: [], actionError: ""})
    }
    FloatingWindow {
        id: panel
        implicitWidth: TEST_WIDTH; implicitHeight: 38
        color: "#1c1917"
        Item {
        id: canvas
        anchors.fill: parent
        // Opaque capture background makes the raster threshold include coverage.
        Rectangle { anchors.fill: parent; color: "black" }
        Item { id: frame; width: parent.width; height: 38 }
        Item { id: leftContent; property var item: null }
        // Extracted verbatim from PanelInstance: production placement and row.
        PRODUCTION_LOADER
        PRODUCTION_CENTER
        PRODUCTION_CORNER
        }
    }
    PRODUCTION_BUTTONS
    FileView { id: output; path: Quickshell.env("TEST_OUTPUT"); preload: false }
    function named(item, name) {
        if (item.objectName === name) return item;
        for (const child of item.children || []) {
            const match = named(child, name);
            if (match) return match;
        }
        return null;
    }
    Timer {
        interval: 50; running: true
        onTriggered: {
            const row = named(canvas, "panelRightContent").item;
            const names = ["panelTray", "panelLauncher", "panelControls", "vpn", "bluetooth", "network", "microphone", "speaker", "battery"];
            const modules = {};
            names.forEach(name => modules[name] = named(row, name));
            SETUP
        }
    }
    Timer {
        interval: 500; running: true
        onTriggered: {
            const loader = named(canvas, "panelRightContent");
            const row = loader.item;
            const visible = row.children.filter(c => c.visible && c.width > 0);
            const geometry = item => {
                const point = item.mapToItem(canvas, 0, 0);
                return {name: item.objectName, x: point.x, y: point.y, width: item.width, height: item.height,
                    visible: item.visible, layoutBounds: item.layoutBounds, opticalBounds: item.opticalBounds,
                    iconCenterX: item.iconCenterX, visibleContentRight: item.visibleContentRight,
                    pointerRightInset: item.pointerRightInset};
            };
            const result = {width: canvas.width, height: canvas.height,
                notificationCalls: serviceData.notificationCalls,
                controlsHint: named(row, "panelControls").hint,
                controlsAttention: named(row, "controlsAttention").active,
                modules: visible.map(geometry), label: geometry(named(canvas, "batteryPercentage")),
                batteryIcon: geometry(named(canvas, "batteryIcon")),
                backdrops: visible.filter(c => c.objectName === "microphone" || c.objectName === "speaker").map(c => geometry(named(c, "muteBackdrop"))),
                clock: geometry(named(canvas, "panelClock")),
                corner: geometry(named(canvas, "panelCornerIndicators")),
                dots: ["panelRecordingIndicator", "panelDndIndicator", "panelAwakeIndicator"].map(name => named(canvas, name)).filter(item => item !== null).map(geometry),
                recordingExtension: geometry(named(canvas, "panelRecording"))};
            canvas.grabToImage(image => {
                if (!image.saveToFile(Quickshell.env("TEST_IMAGE"))) throw new Error("Capture failed");
                output.setText(JSON.stringify(result));
                Qt.quit();
            });
        }
    }
}
"""


def render_panel(root, setup="", width=800):
    panel = Path(__file__).resolve().parents[1]
    production = (panel / "PanelInstance.qml").read_text()
    loader = production[
        production.index(
            "        Loader {\n            id: content"
        ) : production.index("        ClockButton {")
    ]
    corner = production[
        production.index("        CornerIndicators {") : production.index(
            "\n    }\n\n    Component {", production.index("        CornerIndicators {")
        )
    ]
    center = production[
        production.index("        ClockButton {") : production.index(
            "        CornerIndicators {"
        )
    ]
    buttons = production[
        production.index("    Component {\n        id: buttons") : production.rindex(
            "\n}"
        )
    ]
    source = (
        SOURCE.replace("PRODUCTION_LOADER", loader)
        .replace("PRODUCTION_CENTER", center)
        .replace("PRODUCTION_CORNER", corner)
        .replace("PRODUCTION_BUTTONS", buttons)
        .replace("SETUP", setup)
        .replace("TEST_WIDTH", str(width))
    )
    config = root / "qml"
    config.mkdir()
    for path in panel.iterdir():
        if path.name not in ("shell.qml", "InputLevelMonitor.qml") and (
            path.suffix in (".qml", ".js") or path.name in ("components", "assets")
        ):
            (config / path.name).symlink_to(path)
    # Synthetic JS audio nodes must never instantiate a native capture monitor.
    (config / "InputLevelMonitor.qml").write_text('''import QtQuick
QtObject {
    property var node: null
    property bool enabled: false
    readonly property bool known: false
    readonly property real level: 0
}
''')
    (config / "shell.qml").write_text(source)
    runtime = root / "runtime"
    runtime.mkdir(mode=0o700)
    env = os.environ | {
        "QT_QPA_PLATFORM": "offscreen",
        "QT_QUICK_BACKEND": "rhi",
        "QSG_RHI_BACKEND": "opengl",
        "XDG_RUNTIME_DIR": str(runtime),
        "XDG_CACHE_HOME": str(root / "cache"),
        "XDG_STATE_HOME": str(root / "state"),
        "TEST_OUTPUT": str(root / "result.json"),
        "TEST_IMAGE": str(root / "row.png"),
        "HARMONY_NATIVE_WIRELESS_CONTROLS": "1",
        "HARMONY_PANEL_PRIMARY": "0",
        "HARMONY_CALENDAR_EVENTS": "1",
        "HARMONY_RESIZE_PROBE_HIDDEN": "0",
    }
    env.pop("WAYLAND_DISPLAY", None)
    try:
        run = subprocess.run(
            ["quickshell", "--path", str(config)],
            env=env,
            capture_output=True,
            text=True,
            timeout=15,
            check=False,
        )
    except subprocess.TimeoutExpired as error:
        raise AssertionError(str(error.stdout) + str(error.stderr)) from error
    if run.returncode or not (root / "result.json").exists():
        raise AssertionError(run.stdout + run.stderr)
    if (
        "ReferenceError" in run.stdout
        or "TypeError" in run.stdout
        or "Unable to assign" in run.stdout
    ):
        raise AssertionError(run.stdout + run.stderr)
    return json.loads((root / "result.json").read_text()), Image.open(
        root / "row.png"
    ).convert("RGB")


def ink(image, start, end):
    pixels = [
        (x, y)
        for x in range(round(start), round(end))
        for y in range(image.height)
        if max(image.getpixel((x, y))) > 32
    ]
    return min(x for x, _ in pixels), max(x for x, _ in pixels)


class BarSpacingTests(unittest.TestCase):
    def test_tray_presence_preserves_every_other_position_in_both_layouts(self):
        for study in (True, False):
            for launcher in (True, False):
                setup = (f'root.desktopStudyEnabled = {str(study).lower()}; '
                         'serviceData.settings = {snapshot: {panel: {launcherButton: '
                         + str(launcher).lower() + '}}}; ')
                with self.subTest(study=study, launcher=launcher):
                    off, _ = self.render(setup, width=1536)
                    on, _ = self.render(setup + 'services.trayItems = [{id: "fixture", status: 0}];', width=1536)
                    self.assertEqual(on["modules"][1:], off["modules"])
                    tray, following = on["modules"][:2]
                    self.assertEqual(tray["name"], "panelTray")
                    self.assertEqual(tray["width"], 38)
                    self.assertEqual(tray["height"], 28)
                    self.assertEqual(following["x"] + following["iconCenterX"] - tray["x"] - tray["iconCenterX"], 38)
                    self.assertEqual(on["corner"], off["corner"])
                    self.assertEqual(on["clock"], off["clock"])
                    self.assertTrue(on["clock"]["visible"])
                    self.assertGreaterEqual(tray["x"] - on["clock"]["x"] - on["clock"]["width"], 8)

    def test_launcher_opt_in_preserves_existing_positions_and_clock_clearance(self):
        off, _ = self.render(width=1536)
        on, _ = self.render(
            'serviceData.settings = {snapshot: {panel: {launcherButton: true}}};',
            width=1536,
        )
        self.assertEqual([m["name"] for m in on["modules"]],
                         ["panelLauncher"] + [m["name"] for m in off["modules"]])
        self.assertEqual(on["modules"][1:], off["modules"])
        launcher, controls = on["modules"][:2]
        self.assertEqual(controls["x"] + controls["iconCenterX"]
                         - launcher["x"] - launcher["iconCenterX"], 38)
        clock = on["clock"]
        self.assertTrue(clock["visible"])
        self.assertEqual(clock["x"] + clock["width"] / 2, 768)
        self.assertLessEqual(clock["x"] + clock["width"] + 8, launcher["x"])
        self.assertEqual(on["corner"], off["corner"])

    def test_study_row_reserves_connectivity_and_clock_collision(self):
        for width in (800, 600):
            with self.subTest(width=width):
                result, _ = self.render(width=width)
                modules = result["modules"]
                self.assertEqual([m["name"] for m in modules],
                    ["panelControls", "vpn", "bluetooth", "network", "microphone", "speaker", "battery"])
                centers = [m["x"] + m["iconCenterX"] for m in modules]
                self.assertEqual([b - a for a, b in pairwise(centers)], [38] * 6)
                clock = result["clock"]
                self.assertTrue(modules[0]["visible"])
                self.assertEqual(clock["visible"], clock["x"] + clock["width"] + 8 <= modules[0]["x"])

    def render(self, setup="", capture=None, width=800):
        with tempfile.TemporaryDirectory(
            prefix="bar-spacing-", dir="/tmp/opencode"
        ) as directory:
            result, image = render_panel(Path(directory), setup, width)
            extension = result["recordingExtension"]
            self.assertEqual(extension["y"], 0)
            self.assertEqual(extension["height"], 38)
            self.assertEqual(extension["x"] + extension["width"], width)
            trailing = max(result["modules"], key=lambda m: m["x"] + m["width"])
            for module in result["modules"]:
                if module is trailing and module["name"] == "battery":
                    self.assertEqual(
                        extension["x"], module["x"] + module["visibleContentRight"] + 2
                    )
                    if extension["visible"]:
                        self.assertEqual(
                            module["x"] + module["width"] - module["pointerRightInset"],
                            extension["x"],
                        )
                else:
                    self.assertLessEqual(module["x"] + module["width"], extension["x"])
            if capture:
                shutil.copy2(Path(directory) / "row.png", capture)
            return result, image

    def test_production_row(self):
        result, image = self.render(capture=os.environ.get("BAR_SPACING_CAPTURE"))
        modules = result["modules"]
        bounds = [ink(image, m["x"], m["x"] + m["width"]) for m in modules[:-1]]
        label = result["label"]
        bounds.append(ink(image, modules[-1]["x"], label["x"]))
        bounds.append(ink(image, label["x"], label["x"] + label["width"]))
        corner = result["corner"]
        bounds.append(ink(image, corner["x"], corner["x"] + corner["width"]))
        gaps = [right[0] - left[1] - 1 for left, right in pairwise(bounds)]
        print(
            "ROW widths",
            [m["width"] for m in modules],
            "INK",
            bounds,
            "GAPS",
            gaps,
            "EDGE",
            image.width - bounds[-1][1] - 1,
        )
        self.assertEqual(
            [m["name"] for m in modules],
            ["panelControls", "vpn", "bluetooth", "network", "microphone", "speaker", "battery"],
        )
        self.assertEqual([m["width"] for m in modules], [38, 38, 38, 38, 38, 38, 78])
        # Mochiy at 14px ink height; .925-width Ethernet and battery stay unchanged.
        # Tailscale and Bluetooth now share CustomIcon's 7px unknown ink,
        # replacing the font's 6px ink at the same unchanged slot centres.
        self.assertEqual(gaps, [28, 31, 28, 26, 24, 18, 8, 7])
        centers = [m["x"] + m["iconCenterX"] for m in modules]
        self.assertEqual([b - a for a, b in pairwise(centers)], [38] * 6)
        battery = result["batteryIcon"]
        self.assertEqual(battery["x"] + battery["width"] / 2, centers[-1])
        self.assertNotEqual(centers[-1], modules[-1]["x"] + modules[-1]["width"] / 2)
        print(
            "ANCHOR centers",
            centers,
            "ACTUAL INK centers",
            [(a + b + 1) / 2 for a, b in bounds[: len(modules)]],
        )
        self.assertEqual(image.width - bounds[-1][1] - 1, 11)
        self.assertEqual(result["dots"][0]["x"] + 2.5, result["width"] - 14)
        controls, clock = modules[0], result["clock"]
        self.assertTrue(controls["visible"] and clock["visible"])
        self.assertEqual(clock["x"] + clock["width"] / 2, result["width"] / 2)
        self.assertGreater(controls["x"], clock["x"] + clock["width"])

    def test_legacy_layout_keeps_five_module_row(self):
        # panel.studyLayout false is the rollback until 0.6c retires it.
        result, image = self.render("root.desktopStudyEnabled = false;")
        modules = result["modules"]
        self.assertEqual(
            [m["name"] for m in modules],
            ["panelControls", "network", "microphone", "speaker", "battery"],
        )
        self.assertEqual([m["width"] for m in modules], [38, 38, 38, 38, 78])
        bounds = [ink(image, m["x"], m["x"] + m["width"]) for m in modules[:-1]]
        label = result["label"]
        bounds.append(ink(image, modules[-1]["x"], label["x"]))
        bounds.append(ink(image, label["x"], label["x"] + label["width"]))
        corner = result["corner"]
        bounds.append(ink(image, corner["x"], corner["x"] + corner["width"]))
        self.assertEqual(
            [right[0] - left[1] - 1 for left, right in pairwise(bounds)],
            [25, 26, 24, 18, 8, 7],
        )
        centers = [m["x"] + m["iconCenterX"] for m in modules]
        self.assertEqual([b - a for a, b in pairwise(centers)], [38] * 4)
        controls, clock = modules[0], result["clock"]
        self.assertTrue(controls["visible"] and clock["visible"])

    def test_controls_notification_plumbing_routes_same_screen_and_modality(self):
        result, _ = self.render(
            'services.notificationState = {ready: true, unseen: 5}; '
            'root.coordinator.owner = root; root.popup.opened = true; '
            'modules.panelControls.notificationsRequested(false); '
            'root.coordinator.owner = root; root.popup.opened = true; '
            'modules.panelControls.notificationsRequested(true);'
        )
        self.assertEqual(result["notificationCalls"], [
            {"screen": "controls-screen", "keyboard": False, "popupVisible": False},
            {"screen": "controls-screen", "keyboard": True, "popupVisible": False},
        ])
        self.assertTrue(result["controlsAttention"])
        self.assertTrue(result["controlsHint"].endswith(" · 5 missed notifications"))

    def test_states_hidden_modules_reordering_and_corner_clearance(self):
        baseline, baseline_image = self.render()
        original = {m["name"]: m for m in baseline["modules"]}
        scenarios = {
            "controls-attention": 'services.notificationState = {ready: true, unseen: 5};',
            "controls-attention-dela": 'modules.panelControls.harmonySymbol = "dela"; modules.panelControls.notificationController = {ready: true, unseen: 5};',
            "controls-attention-heavy": 'Icons.IconStyle.heavy = true; modules.panelControls.notificationController = {ready: true, unseen: 5};',
            "heavy": "Icons.IconStyle.heavy = true;",
            "heavy-roundtrip": "Icons.IconStyle.heavy = true; Icons.IconStyle.heavy = false;",
            "heavy-muted": "Icons.IconStyle.heavy = true; modules.microphone.controller = Object.assign({}, services.audioInput, {muted: true}); modules.speaker.controller = Object.assign({}, services.audioOutput, {muted: true});",
            "heavy-unknown": "Icons.IconStyle.heavy = true; modules.network.snapshot = null; modules.speaker.controller = Object.assign({}, services.audioOutput, {available: false});",
            "heavy-waybar": 'Icons.IconStyle.heavy = true; modules.panelControls.connectivityEnabled = false; row.children.forEach(c => {if (c.iconProfile !== undefined) c.iconProfile = "waybar";});',
            "symbol-dela": 'modules.panelControls.harmonySymbol = "dela";',
            "symbol-roundtrip": 'modules.panelControls.harmonySymbol = "dela"; modules.panelControls.harmonySymbol = "mochiy";',
            "low": "modules.speaker.controller = Object.assign({}, services.audioOutput, {node: {audio: {volume: 0.2}}});",
            "zero": "modules.speaker.controller = Object.assign({}, services.audioOutput, {node: {audio: {volume: 0}}});",
            "muted": "modules.microphone.controller = Object.assign({}, services.audioInput, {muted: true}); modules.speaker.controller = Object.assign({}, services.audioOutput, {muted: true});",
            "wifi": 'modules.network.snapshot = {available: true, connected: true, kind: "wifi", signal: 100};',
            "unknown": "modules.network.snapshot = null; modules.speaker.controller = Object.assign({}, services.audioOutput, {available: false});",
            "dots-hidden": 'services.dndState = {enabled: false, actionBusy: false, errorText: ""};',
            "three-dots": 'services.idleState = {enabled: true, actionBusy: false, errorText: ""}; named(canvas, "panelCornerIndicators").controller = {indicatorVisible: true, active: true, errorText: "", stop: function() {}};',
            "recording-short-percentage": 'modules.battery.snapshot = Object.assign({}, services.batteryState.snapshot, {percentage: 0.09}); named(canvas, "panelCornerIndicators").controller = {indicatorVisible: true, active: true, errorText: "", stop: function() {}};',
            "recording-battery-error": 'modules.battery.errorText = "Battery action failed"; services.idleState = {enabled: true, actionBusy: false, errorText: ""}; named(canvas, "panelCornerIndicators").controller = {indicatorVisible: true, active: true, errorText: "", stop: function() {}};',
            "battery-hidden": "modules.battery.visible = false;",
            "battery-hidden-muted": "modules.battery.visible = false; modules.speaker.controller = Object.assign({}, services.audioOutput, {muted: true});",
            "network-hidden": "modules.network.visible = false;",
            "tray-empty": "services.trayItems = [];",
            "percentage-short": "modules.battery.snapshot = Object.assign({}, services.batteryState.snapshot, {percentage: 0.09});",
            "charging": 'modules.battery.snapshot = Object.assign({}, services.batteryState.snapshot, {state: "Charging"});',
            "reordered-controls": "const controls = modules.panelControls; controls.parent = canvas; controls.parent = row;",
            "reordered-mic-last": "const mic = modules.microphone; mic.parent = canvas; mic.parent = row; mic.controller = Object.assign({}, services.audioInput, {muted: true});",
            "reordered-mic-last-dots-hidden": 'const mic = modules.microphone; mic.parent = canvas; mic.parent = row; mic.controller = Object.assign({}, services.audioInput, {muted: true}); services.dndState = {enabled: false, actionBusy: false, errorText: ""};',
            "legacy": 'named(canvas, "panelControls").connectivityEnabled = false; row.children.forEach(c => {if (c.iconProfile !== undefined) c.iconProfile = "waybar";});',
            "edge-zero": "root.edgeInset = 0;",
            "edge-wide": "root.edgeInset = 64;",
        }
        for name, setup in scenarios.items():
            with self.subTest(name=name):
                result, image = self.render(setup)
                if name == "heavy-roundtrip":
                    # Separate Qt processes can differ by one channel-rounding
                    # step. Same-engine byte-exact rollback is covered in QML.
                    difference = ImageChops.difference(image, baseline_image)
                    self.assertLessEqual(
                        max(high for _, high in difference.getextrema()), 1
                    )
                modules = result["modules"]
                if name in {"symbol-dela", "symbol-roundtrip"}:
                    controls = modules[0]
                    pixels = [
                        (x, y)
                        for x in range(
                            round(controls["x"]),
                            round(controls["x"] + controls["width"]),
                        )
                        for y in range(image.height)
                        if max(image.getpixel((x, y))) > 32
                    ]
                    xs, ys = zip(*pixels)
                    self.assertEqual(
                        max(xs) - min(xs) + 1, 18 if name == "symbol-dela" else 14
                    )
                    self.assertEqual(max(ys) - min(ys) + 1, 14)
                    self.assertEqual(
                        (min(xs) + max(xs) + 1) / 2,
                        controls["x"] + controls["iconCenterX"],
                    )
                    self.assertEqual(
                        (min(ys) + max(ys) + 1) / 2,
                        controls["y"] + controls["height"] / 2,
                    )
                for left, right in pairwise(modules):
                    self.assertEqual(
                        right["x"]
                        + right["iconCenterX"]
                        - (left["x"] + left["iconCenterX"]),
                        # Attached percentage occupies its own trailing space if reordered.
                        38 + (left["width"] - 38 if left["name"] == "battery" else 0),
                    )
                for module in modules:
                    if module["name"] != "battery":
                        optical = module["opticalBounds"]
                        self.assertEqual(
                            module["iconCenterX"],
                            optical["x"] + optical["width"] / 2,
                        )
                    if module["name"] in original:
                        self.assertEqual(
                            module["width"], original[module["name"]]["width"]
                        )
                        self.assertEqual(
                            module["layoutBounds"]["width"],
                            original[module["name"]]["layoutBounds"]["width"],
                        )
                if name in {
                    "controls-attention",
                    "controls-attention-dela",
                    "controls-attention-heavy",
                    "symbol-dela",
                    "symbol-roundtrip",
                    "low",
                    "zero",
                    "muted",
                    "wifi",
                    "unknown",
                    "dots-hidden",
                    "three-dots",
                    "recording-short-percentage",
                    "percentage-short",
                    "charging",
                }:
                    self.assertEqual(
                        [m["x"] for m in modules], [m["x"] for m in baseline["modules"]]
                    )
                # The clock never moves; it hides when the right group reaches
                # it (the seven-module row at a 64px inset, at this width).
                clock = result["clock"]
                self.assertEqual(
                    {key: value for key, value in clock.items() if key != "visible"},
                    {key: value for key, value in baseline["clock"].items() if key != "visible"},
                )
                self.assertEqual(
                    clock["visible"], clock["x"] + clock["width"] + 8 <= modules[0]["x"]
                )
                self.assertEqual(clock["visible"], name != "edge-wide")
                for backdrop in result["backdrops"]:
                    self.assertEqual((backdrop["width"], backdrop["height"]), (28, 28))
                corner = result["corner"]
                self.assertEqual(
                    corner["x"],
                    max(
                        761 if name == "edge-wide" else 779,
                        min(result["width"] - 16, result["recordingExtension"]["x"]),
                    ),
                )
                self.assertEqual(corner["width"], 14)
                collision = name in {"battery-hidden", "battery-hidden-muted", "reordered-controls", "reordered-mic-last", "reordered-mic-last-dots-hidden"}
                self.assertEqual(
                    corner["x"] + corner["width"] / 2,
                    768 if name == "edge-wide" else 788 if collision else 786,
                    "original center is 14px from the default edge unless trailing content collides",
                )
                self.assertGreaterEqual(
                    result["width"] - corner["x"] - corner["width"], 2
                )
                if name.endswith("dots-hidden"):
                    self.assertEqual(corner["height"], 0)
                last = modules[-1]
                last_ink = ink(
                    image, last["x"], min(corner["x"], last["x"] + last["width"])
                )
                self.assertGreaterEqual(corner["x"] - last_ink[1] - 1, 2)
                if name == "recording-battery-error":
                    self.assertEqual(corner["x"] + 7, result["width"] - 14)
                    self.assertAlmostEqual(
                        result["recordingExtension"]["x"], last_ink[1] + 3, delta=1
                    )
                if not name.endswith("dots-hidden"):
                    dot_ink = ink(image, corner["x"], corner["x"] + corner["width"])
                    self.assertGreaterEqual(
                        dot_ink[0], result["recordingExtension"]["x"]
                    )
                    self.assertGreater(dot_ink[0], last_ink[1])
                if name == "three-dots":
                    self.assertEqual(
                        [dot["x"] + dot["width"] / 2 for dot in result["dots"]],
                        [result["width"] - 14, result["width"] - 17.5, result["width"] - 10.5],
                    )
                    for x, y, color in [
                        (786, 15, (240, 112, 131)),
                        (782, 22, (178, 143, 232)),
                        (789, 22, (149, 190, 106)),
                    ]:
                        self.assertEqual(image.getpixel((x, y)), color)
                if name == "recording-short-percentage":
                    self.assertEqual(
                        [dot["x"] + dot["width"] / 2 for dot in result["dots"]],
                        [result["width"] - 14] * 2,
                    )
                if name in {"three-dots", "recording-short-percentage", "recording-battery-error"}:
                    target = result["recordingExtension"]
                    self.assertEqual(target["x"], last["x"] + last["visibleContentRight"] + 2)
                    self.assertEqual(target["x"] + target["width"], result["width"])
                    self.assertEqual((target["y"], target["height"]), (0, 38))
                if name in {"low", "zero"}:
                    speaker = original["speaker"]
                    before = ink(
                        baseline_image, speaker["x"], speaker["x"] + speaker["width"]
                    )
                    after = ink(image, speaker["x"], speaker["x"] + speaker["width"])
                    self.assertEqual(
                        after[0], before[0], "speaker body remains anchored"
                    )
                    self.assertLess(after[1], before[1])
                    plug = ink(image, original["battery"]["x"], baseline["label"]["x"])
                    gap = plug[0] - after[1] - 1
                    self.assertEqual(gap, 24 if name == "low" else 27)
                    print(
                        name,
                        "speaker→plug",
                        gap,
                        "speaker actual ink center",
                        (after[0] + after[1] + 1) / 2,
                        "stable anchor",
                        speaker["x"] + speaker["iconCenterX"],
                    )

    def test_optical_gap_rollback(self):
        result, image = self.render("row.centerPitch = 0;")
        modules = result["modules"]
        # Optical-gap mode reserves the widest 23px symbol plus two 11px pads.
        self.assertEqual([m["width"] for m in modules], [45, 36, 36, 39, 36, 40, 81])
        for left, right in pairwise(modules):
            self.assertEqual(
                right["x"]
                + right["opticalBounds"]["x"]
                - (
                    left["x"]
                    + left["opticalBounds"]["x"]
                    + left["opticalBounds"]["width"]
                ),
                22,
            )
        centers = [m["x"] + m["iconCenterX"] for m in modules]
        print("ROLLBACK anchor pitches", [b - a for a, b in pairwise(centers)])
        speaker, battery = modules[-2:]
        speaker_ink = ink(image, speaker["x"], speaker["x"] + speaker["width"])
        plug_ink = ink(image, battery["x"], result["label"]["x"])
        self.assertEqual(plug_ink[0] - speaker_ink[1] - 1, 22)

    def test_clock_hides_on_collision_without_hiding_right_controls(self):
        for setup, width in (
            ("leftContent.item = leftContent; leftContent.width = 400;", 800),
            ("", 420),
        ):
            with self.subTest(setup=setup):
                result, _ = self.render(setup, width=width)
                controls, clock = result["modules"][0], result["clock"]
                self.assertEqual(controls["name"], "panelControls")
                self.assertTrue(controls["visible"])
                self.assertFalse(clock["visible"])
                self.assertEqual(clock["x"] + clock["width"] / 2, result["width"] / 2)


if __name__ == "__main__":
    unittest.main()

"""Exercise copied popup lifecycle code offscreen, without desktop/services."""

import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from focus_fixture import install_focus_handoff

PANEL = Path(__file__).resolve().parents[1]


class PopupAnimationTests(unittest.TestCase):
    def test_session_focus_waits_for_mapping_and_releases_on_close(self):
        self.run_fixture("SessionFocusFixture.qml", "SESSION_FOCUS_RESULTS 13 0 0")

    def test_focus_grab_request_order_and_membership(self):
        self.run_fixture("PopupFocusFixture.qml", "FOCUS_RESULTS 4 0 0")

    def test_offscreen_popup_lifecycle(self):
        self.run_fixture("PopupAnimationFixture.qml", "POPUP_RESULTS 23 0 0")

    def test_keyboard_opening_flag_reaches_reset_once(self):
        self.run_fixture("PopupAnimationFixture.qml", "POPUP_RESULTS 23 0 0")

    def test_tray_dropdown_ownership_mask_and_connectivity_children(self):
        self.run_fixture("TrayPopupFixture.qml", "TRAY_POPUP_RESULTS 15 0 0")

    def test_native_window_popup_raster(self):
        self.run_fixture(
            "PopupRasterFixture.qml", "POPUP_RASTER_RESULTS 11 0 0", native=True
        )

    def test_production_motion_propagation_and_action_surface_cleanup(self):
        self.run_fixture("MotionPropagationFixture.qml", "MOTION_RESULTS 8 0 0")

    def run_fixture(self, fixture, expected, native=False):
        with tempfile.TemporaryDirectory(
            prefix="popup-animation-", dir="/tmp/opencode"
        ) as directory:
            root = Path(directory)
            shutil.copytree(PANEL / "components", root / "components")
            for name in ("PopupCoordinator.qml", "PopupPlacement.js"):
                shutil.copy2(PANEL / name, root / name)
            if fixture in (
                "PopupAnimationFixture.qml",
                "TrayPopupFixture.qml",
                "MotionPropagationFixture.qml",
                "SessionFocusFixture.qml",
                "TrayRoutingFixture.qml",
                "CalendarRoutingFixture.qml",
                "NetworkRoutingFixture.qml",
            ):
                shutil.copytree(PANEL / "assets", root / "assets")
                for path in PANEL.iterdir():
                    if path.suffix in {".qml", ".js"} and path.name != "shell.qml":
                        shutil.copy2(path, root / path.name)
                # Synthetic audio nodes cannot load the native capture monitor.
                (root / "InputLevelMonitor.qml").write_text("""import QtQuick
QtObject {
    property var node: null
    property bool enabled: false
    readonly property bool known: false
    readonly property real level: 0
}
""")
            for name in ("PanelPopover.qml", "ConnectivityPopover.qml"):
                source = (PANEL / name).read_text()
                # Lifecycle uses an Item host and real Regions. Raster coverage
                # uses QQuickWindow and inert region metadata, never a desktop.
                # Both retain production lifecycle, frames and fade bindings.
                source = source.replace("PanelWindow {", "FakePanelWindow {")
                source = source.replace("    anchors {", "    windowAnchors {")
                source = source.replace(
                    "panelWindow.anchors", "panelWindow.windowAnchors"
                )
                source = re.sub(
                    r"    WlrLayershell\.(namespace|layer):.*\n", "", source
                )
                source = source.replace(
                    "WlrLayershell.keyboardFocus:", "property int keyboardFocus:"
                )
                if native:
                    source = source.replace("import Quickshell.Wayland\n", "")
                    source = source.replace("import Quickshell\n", "")
                    source = source.replace("Region {", "TestRegion {")
                    source = source.replace("Intersection.Intersect", "1")
                    source = source.replace("ExclusionMode.Normal", "0")
                    source = source.replace("WlrKeyboardFocus.OnDemand", "1")
                    source = source.replace("WlrKeyboardFocus.None", "0")
                (root / name).write_text(source)
            install_focus_handoff(root)
            window = """
import QtQuick
import Quickshell
Item {
    id: root
    property var screen: null
    property real exclusiveZone: 0
    property int exclusionMode: 0
    property bool focusable: false
    readonly property real devicePixelRatio: 1
    property color color
    property Region mask
    readonly property Item contentItem: root
    component Margins: QtObject {
        property real top: 0; property real bottom: 0
        property real left: 0; property real right: 0
    }
    property Margins margins: Margins {}
    component WindowAnchors: QtObject {
        property bool top: false; property bool bottom: false
        property bool left: false; property bool right: false
    }
    property WindowAnchors windowAnchors: WindowAnchors {}
    width: implicitWidth
    height: implicitHeight
}
"""
            if native:
                window = window.replace("import Quickshell\n", "")
                window = window.replace("    readonly property real devicePixelRatio: 1\n", "")
                window = window.replace("property Region mask", "property Item mask")
                window = window.replace(
                    "Item {\n    id: root", "Window {\n    id: root"
                )
                window = window.replace("    property var screen: null\n", "")
                window = window.replace("    property color color\n", "")
                window = window.replace(
                    "    readonly property Item contentItem: root\n", ""
                )
                window = window.replace(
                    "    width: implicitWidth",
                    "    property real implicitWidth: 0\n    property real implicitHeight: 0\n    width: implicitWidth",
                )
            (root / "FakePanelWindow.qml").write_text(window)
            if fixture in ("MotionPropagationFixture.qml", "SessionFocusFixture.qml", "TrayRoutingFixture.qml", "CalendarRoutingFixture.qml", "NetworkRoutingFixture.qml"):
                # Keep production bindings, loaders, menu factories and lifecycle;
                # replace only platform surfaces/grabs, never connect to Wayland.
                for name in (
                    "PanelInstance.qml",
                    "SessionSurface.qml",
                    "ReminderSurface.qml",
                    "CaptureSurface.qml",
                    "OsdSurface.qml",
                    "NotificationSurface.qml",
                ):
                    source = (root / name).read_text()
                    source = source.replace("PanelWindow {", "FakePanelWindow {")
                    source = source.replace("HyprlandFocusGrab {", "FakeFocusGrab {")
                    if name in ("SessionSurface.qml", "ReminderSurface.qml"):
                        source = source.replace(
                            "WlrLayershell.namespace:", "property string layerNamespace:"
                        )
                    source = re.sub(r"\banchors \{", "windowAnchors {", source)
                    source = source.replace(
                        "anchors.top: true", "windowAnchors.top: true"
                    )
                    if name == "SessionSurface.qml":
                        source = (
                            source.replace(
                                "WlrLayershell.keyboardFocus:",
                                "property int keyboardFocus:",
                            )
                            .replace(
                                "id: root",
                                "id: root\n    readonly property alias testGrab: focusHandoff.nativeGrab",
                                1,
                            )
                        )
                    source = re.sub(
                        r"^\s*WlrLayershell\..*\n", "\n", source, flags=re.MULTILINE
                    )
                    if name == "PanelInstance.qml":
                        source = source.replace(
                            "id: root",
                            "id: root\n    readonly property alias testGrab: popupGrab.nativeGrab",
                            1,
                        )
                    (root / name).write_text(source)
                (root / "FakeFocusGrab.qml").write_text(
                    "import QtQuick\nQtObject { property var windows: []; property bool active: false; signal cleared }"
                )
            if fixture == "SessionFocusFixture.qml":
                source = (PANEL / "SessionRouting.qml").read_text()
                (root / "SessionRouting.qml").write_text(
                    source.replace("import Quickshell.Io", "import QtQml")
                    .replace("IpcHandler {", "QtObject {")
                    .replace('target: "session"', 'property string target: "session"')
                )
                (root / "FakeScope.qml").write_text(
                    "import QtQml\nQtObject { default property list<QtObject> objects }"
                )
                window_path = root / "FakePanelWindow.qml"
                window_path.write_text(
                    window_path.read_text().replace("import Quickshell\n", "")
                    .replace("property Region mask", "property TestRegion mask")
                )
                surface_path = root / "SessionSurface.qml"
                source = surface_path.read_text()
                for module in ("Quickshell", "Quickshell.Wayland", "Quickshell.Hyprland"):
                    source = source.replace(f"import {module}\n", "")
                surface_path.write_text(
                    source.replace("Scope {", "FakeScope {")
                    .replace("Region {", "TestRegion {")
                    .replace("ExclusionMode.Ignore", "0")
                    .replace("WlrKeyboardFocus.None", "0")
                    .replace("WlrKeyboardFocus.OnDemand", "1")
                    .replace("target: Quickshell", "target: fakeQuickshell")
                    .replace("Quickshell.screens", "fakeQuickshell.screens")
                    .replace("id: root\n", "id: root\n    property QtObject fakeQuickshell: QtObject { property var screens: [] }\n", 1)
                )
            (root / "TestRegion.qml").write_text(
                "import QtQuick\nQtObject { default property list<QtObject> regions; property Item item; property int intersection: 0 }"
                if fixture == "SessionFocusFixture.qml"
                else "import QtQuick\nItem { property Item item; property int intersection: 0 }"
            )
            shutil.copy2(
                PANEL / "tests" / fixture,
                root / fixture,
            )
            if fixture in ("MotionPropagationFixture.qml", "SessionFocusFixture.qml", "TrayRoutingFixture.qml", "CalendarRoutingFixture.qml", "NetworkRoutingFixture.qml"):
                # Tooling sees the real source layout; staged inert hosts live
                # beside this copied fixture inside its private virtual root.
                target = root / fixture
                target.write_text(
                    target.read_text()
                    .replace('import ".."', 'import "."')
                    .replace('import "../components"', 'import "components"')
                )
                if fixture == "SessionFocusFixture.qml":
                    target.write_text(
                        target.read_text().replace("import Quickshell.Wayland\n", "")
                        .replace("WlrKeyboardFocus.None", "0")
                        .replace("WlrKeyboardFocus.OnDemand", "1")
                    )
            if fixture == "NetworkRoutingFixture.qml":
                source = (PANEL / "tests" / "NetworkPanelFixture.qml").read_text()
                (root / "NetworkPanelFixture.qml").write_text(
                    source.replace('import ".."', 'import "."')
                    .replace('import "../components"', 'import "components"')
                )
            if fixture == "PopupFocusFixture.qml":
                source = (PANEL / "PanelInstance.qml").read_text()
                method = re.search(
                    r"    function focusPopup\(popup, explicitRequest = true\) \{.*?\n    \}",
                    source,
                    re.DOTALL,
                ).group()
                target = root / fixture
                target.write_text(
                    target.read_text().replace('import ".."\n', "").replace("    // PRODUCTION_FOCUS_METHOD", method)
                )
            if fixture == "TrayPopupFixture.qml":
                for name in ("VpnPanelFixture.qml", "TailscaleFixture.js"):
                    shutil.copy2(PANEL / "tests" / name, root / name)
                target = root / "VpnPanelFixture.qml"
                target.write_text(
                    target.read_text()
                    .replace('import ".."', 'import "."')
                    .replace('import "../Vpn.js"', 'import "Vpn.js"')
                )
                source = (PANEL / "PanelInstance.qml").read_text()
                connections = re.search(
                    r"    Connections \{\n        target: sharedPopup.menu.*?\n    \}",
                    source,
                    re.DOTALL,
                ).group()
                target = root / fixture
                target.write_text(
                    target.read_text().replace(
                        "// PRODUCTION_MENU_CONNECTIONS", connections
                    )
                )
            (root / "shell.qml").write_text(
                'import QtQuick\nimport Quickshell\nimport "."\n'
                "Scope { Window { visible: true; width: 1000; height: 800; "
                f"{Path(fixture).stem} {{}} }} }}"
            )
            if native:
                (root / "shell.qml").write_text(
                    'import QtQuick\nimport "."\n'
                    "Window { visible: true; width: 1000; height: 800; "
                    f"{Path(fixture).stem} {{}} }}"
                )
                (root / "raster.py").write_text("""
import sys
from PySide6.QtCore import QObject, Slot, QUrl, qInstallMessageHandler
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine, qmlRegisterSingletonInstance
from PySide6.QtQuick import QQuickWindow

class PixelProbe(QObject):
    @Slot(QObject, int, int, result=int)
    def alpha(self, window, x, y):
        assert isinstance(window, QQuickWindow)
        image = window.grabWindow()
        assert not image.isNull()
        return image.pixelColor(x, y).alpha()

def log_message(kind, context, message):
    prefix = "WARN " if kind.value in (1, 2, 3) else ""
    print(prefix + message, flush=True)

app = QGuiApplication(sys.argv)
qInstallMessageHandler(log_message)
probe = PixelProbe()
qmlRegisterSingletonInstance(PixelProbe, "Raster", 1, 0, "PixelProbe", probe)
engine = QQmlApplicationEngine()
engine.quit.connect(app.quit)
engine.load(QUrl.fromLocalFile(sys.argv[1]))
if not engine.rootObjects():
    sys.exit(1)
sys.exit(app.exec())
""")
            (root / "runtime").mkdir(mode=0o700)
            env = {
                key: value
                for key, value in os.environ.items()
                if not key.startswith("HARMONY_")
                and key not in ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE")
            } | {
                "QT_QPA_PLATFORM": "offscreen",
                "QT_QUICK_BACKEND": "rhi",
                "QSG_RHI_BACKEND": "opengl",
                "XDG_RUNTIME_DIR": str(root / "runtime"),
                "XDG_CACHE_HOME": str(root / "cache"),
                "PYTHONDONTWRITEBYTECODE": "1",
            }
            env.pop("WAYLAND_DISPLAY", None)
            env.pop("HYPRLAND_INSTANCE_SIGNATURE", None)
            result = subprocess.run(
                ["/usr/lib/qt6/bin/qmltestrunner", "-input", str(root / fixture)]
                if fixture == "SessionFocusFixture.qml"
                else [sys.executable, str(root / "raster.py"), str(root / "shell.qml")]
                if native
                else ["quickshell", "--path", str(root)],
                env=env,
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                timeout=30,
                check=False,
            )
            self.assertEqual(result.returncode, 0, result.stdout)
            self.assertIn(expected, result.stdout)
            self.assertNotIn("QWARN", result.stdout)
            self.assertNotIn("QFATAL", result.stdout)
            self.assertNotIn("ERROR", result.stdout)
            self.assertNotIn("WARN", result.stdout)
            return result.stdout


if __name__ == "__main__":
    unittest.main()

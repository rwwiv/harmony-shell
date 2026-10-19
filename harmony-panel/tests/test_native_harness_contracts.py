"""Offline checks for native-fixture readiness, without starting native hosts."""

import os
import re
import subprocess
import tempfile
import unittest
from pathlib import Path

from test_bar_visibility_native import ipc_returns, stage_fixture


class NativeHarnessContractsTests(unittest.TestCase):
    def test_notification_popup_stacking_uses_supported_qml_array_operations(self):
        panel = Path(__file__).resolve().parents[1]
        source = (panel / "NotificationSurface.qml").read_text()
        binding = re.search(r"^    readonly property bool popupAbove: (.+)$", source, re.MULTILINE)
        self.assertIsNotNone(binding)
        fixture = f'''import QtQuick
import QtTest
Item {{
    id: root
    property var panelInstance: ({{popup:null, childPopup:null}})
    property var services: ({{}})
    property var screen: ({{name: "current"}})
    readonly property bool popupAbove: {binding[1]}
    TestCase {{
        name: "NotificationPopupStacking"
        when: windowShown
        function init() {{
            root.panelInstance = {{popup: {{visible: false, screen: root.screen}}, childPopup: null}};
            root.services = {{notificationSurfaces: [{{window: null}}]}};
        }}
        function test_only_visible_same_screen_popups_cover_news() {{
            verify(!root.popupAbove);
            root.panelInstance = {{popup: {{visible: true, screen: root.screen}}, childPopup: null}};
            verify(root.popupAbove);
            root.panelInstance = {{popup: null, childPopup: {{visible: true, screen: {{name: "other"}}}}}};
            verify(!root.popupAbove);
            root.services = {{notificationSurfaces: [{{window: {{visible: true, screen: root.screen}}}}]}};
            verify(root.popupAbove);
        }}
        function test_missing_optional_windows_and_surfaces_are_empty() {{
            root.panelInstance = {{popup: null, childPopup: null}};
            root.services = {{}};
            verify(!root.popupAbove);
        }}
    }}
}}
'''
        env = {key: value for key, value in os.environ.items()
               if not key.startswith("HARMONY_") and key not in
               {"WAYLAND_DISPLAY", "DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE"}}
        env.update(QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software")
        with tempfile.TemporaryDirectory(prefix="notification-rectangles-", dir="/tmp/opencode") as directory:
            path = Path(directory) / "tst_Rectangles.qml"
            path.write_text(fixture)
            result = subprocess.run(["/usr/lib/qt6/bin/qmltestrunner", "-input", str(path)],
                                    env=env, capture_output=True, text=True, timeout=15)
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, 0, output)
        self.assertIn("4 passed, 0 failed, 0 skipped", output)
        self.assertNotIn("QWARN", output)

    def test_notification_unmapped_geometry_admits_first_card_with_window_scale(self):
        panel = Path(__file__).resolve().parents[1]
        source = (panel / "NotificationSurface.qml").read_text()

        def binding(name, fallback):
            match = re.search(rf"^\s*(?:readonly property real )?{name}:\s*(.+)$", source, re.MULTILINE)
            return match[1] if match else fallback

        # Native default before mapping is 100, not the eventual anchored height.
        # v0.3.2 proxywindow.hpp:217-220; proxywindow.cpp:389-391, read only.
        width = binding("implicitWidth", "100")
        height = binding("implicitHeight", "100")
        boost = binding("boost", "1")
        top = binding("newsTop", "50")
        available = binding("availableHeight", "0")
        fixture = f'''import QtQuick
import QtTest
import "{panel.as_uri()}" as Panel
import "{panel.as_uri()}/OsdPlacement.js" as Placement
import "{panel.as_uri()}/components/PanelStyle.js" as Style
Item {{
    id: root
    property var screen: output
    property real devicePixelRatio: 4 / 3
    property var panelInstance: ({{popup: {{reservedHeight: 38, edgeOffset: 12}}}})
    readonly property real boost: {boost}
    readonly property real newsTop: {top}
    implicitWidth: {width}
    implicitHeight: {height}
    width: implicitWidth
    height: implicitHeight
    QtObject {{
        id: output
        property string name: "fixture"
        property int width: 1920
        property int height: 1080
        property real devicePixelRatio: 2
    }}
    QtObject {{ id: routing; property var notificationScreen: null }}
    QtObject {{
        id: backend
        property var entries: [{{key:1, received:1, appName:"Fixture", summary:"First card", body:"", members:[true], urgency:1, expireTimeout:5000, count:1, actions:[], hints:{{}}}}]
        property var restored: null
        property var drawnIds: []
        property bool listOpen: false
        property bool frozen: false
        property bool yielded: false
        property var fullscreen: null
    }}
    Panel.BandRegistry {{
        id: registry
        controller: backend
        route: routing
        screen: output
        screens: [output]
        focusedScreen: "fixture"
        sizeBoost: root.boost
        animationsEnabled: false
        y: root.newsTop
        availableHeight: {available}
    }}
    TestCase {{
        name: "NotificationHostContract"
        when: windowShown
        function test_unmapped_host_admits_first_card() {{
            compare(registry.slots.length, 1);
            compare(backend.drawnIds.join(","), "1");
            fuzzyCompare(root.boost, Placement.sizeBoost(root.devicePixelRatio, Style.osdReferenceScale, Style.osdMaxSizeBoost), 0.00001);
            verify(registry.availableHeight > registry.height);
        }}
    }}
}}
'''
        env = {key: value for key, value in os.environ.items() if not key.startswith("HARMONY_") and key not in {"WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE"}}
        env.update(QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="rhi", QSG_RHI_BACKEND="opengl")
        with tempfile.TemporaryDirectory(prefix="notification-host-contract-", dir="/tmp/opencode") as directory:
            path = Path(directory) / "tst_HostContract.qml"
            path.write_text(fixture)
            result = subprocess.run(["/usr/lib/qt6/bin/qmltestrunner", "-input", str(path)], env=env, capture_output=True, text=True, timeout=15)
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, 0, output)
        self.assertIn("3 passed, 0 failed, 0 skipped", output)
        self.assertNotIn("QWARN", output)

    def test_bar_fixture_resolves_asset_and_component_imports(self):
        panel = Path(__file__).resolve().parents[1]
        with tempfile.TemporaryDirectory(prefix="bar-fixture-", dir="/tmp/opencode") as directory:
            config = Path(directory)
            stage_fixture(config, panel)
            for name in ("assets/icons/HeavyArtwork.js", "assets/symbols/HarmonyOutlines.js", "components/PopupCommand.qml", "PanelInstance.qml"):
                with self.subTest(name=name):
                    self.assertEqual((config / name).read_bytes(), (panel / name).read_bytes())
            self.assertFalse((config / "shell.qml").exists())

    def test_socket_error_with_zero_exit_is_not_a_ready_response(self):
        result = subprocess.CompletedProcess([], 0, stdout="ERROR quickshell.ipc: Socket Error QLocalSocket::PeerClosedError\n", stderr="")
        self.assertFalse(ipc_returns(result, "true"))

    def test_only_successful_expected_value_is_ready(self):
        for returncode, output, ready in [(0, "true\n", True), (0, "false\n", False), (1, "true\n", False), (0, "", False)]:
            with self.subTest(returncode=returncode, output=output):
                result = subprocess.CompletedProcess([], returncode, stdout=output, stderr="")
                self.assertEqual(ipc_returns(result, "true"), ready)


if __name__ == "__main__":
    unittest.main()

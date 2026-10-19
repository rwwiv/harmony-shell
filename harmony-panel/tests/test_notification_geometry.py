"""Exercise production admission bindings without a native window or services."""

import os
from pathlib import Path
import re
import subprocess
import tempfile
import unittest


PANEL = Path(__file__).resolve().parents[1]


class NotificationGeometryTests(unittest.TestCase):
    def test_backing_geometry_does_not_evict_card_or_move_column(self):
        source = (PANEL / "NotificationSurface.qml").read_text()
        registry = source.split("    BandRegistry {", 1)[1].split("    // Each input slot", 1)[0]
        bindings = {}
        for name in ("x", "y", "availableHeight", "dismissAnimation"):
            match = re.search(rf"^        {name}: (.+)$", registry, re.MULTILINE)
            self.assertIsNotNone(match, f"missing production {name} binding")
            bindings[name] = match[1]
        top = re.search(r"^    readonly property real newsTop: (.+)$", source, re.MULTILINE)
        self.assertIsNotNone(top, "missing production newsTop binding")
        list_source = (PANEL / "NotificationListSurface.qml").read_text().split("        Content {", 1)[1]
        for name in ("x", "y"):
            match = re.search(rf"^            {name}: (.+)$", list_source, re.MULTILINE)
            self.assertIsNotNone(match, f"missing notification list {name} binding")
            bindings["list_" + name] = match[1]
        fixture = '''import QtQuick
import QtTest
import "." as Panel
import "components/PanelStyle.js" as Style
import "NotificationFrame.js" as Frame

TestCase {
    id: tests
    name: "NotificationGeometry"
    when: windowShown
    width: 1000
    height: 960
    QtObject {
        id: fixtureScreen
        property string name: "fixture"
    }
    QtObject {
        id: fixtureRoute
        property var notificationScreen: fixtureScreen
    }
    QtObject {
        id: fixtureServices
        property var settings: QtObject {
            property var snapshot: ({appearance: {notificationDismissAnimation: "slide"}})
        }
    }
    QtObject {
        id: fixtureController
        property var entries: []
        property var restored: null
        property var drawnIds: []
        property bool frozen: false
        property bool yielded: false
        property var fullscreen: null
        property bool listOpen: false
        property var dndState: ({enabled: false})
    }
    Item {
        id: root
        implicitWidth: 1536
        implicitHeight: 960
        width: implicitWidth
        height: implicitHeight
        property var panelInstance: ({popup: {reservedHeight: 38, edgeOffset: 12}})
        property alias services: fixtureServices
        property real newsTop: TOP_BINDING
        Panel.BandRegistry {
            id: stack
            screen: fixtureScreen
            screens: [fixtureScreen]
            focusedScreen: "fixture"
            controller: fixtureController
            route: fixtureRoute
            animationsEnabled: false
            dismissAnimation: DISMISS_BINDING
            x: X_BINDING
            y: Y_BINDING
            availableHeight: HEIGHT_BINDING
        }
    }
    Item {
        id: host
        width: root.implicitWidth
        property real devicePixelRatio: 2
        property var panel: root.panelInstance
        Item {
            id: history
            width: 300
            x: HISTORY_X
            y: HISTORY_Y
        }
    }
    function test_zero_and_default_backing_sizes_preserve_admitted_card() {
        failOnWarning(/.*/);
        fixtureController.entries = [{key: 1, received: 1, members: [true],
            appName: "Fixture", summary: "Sticky critical", body: "", plainBody: "",
            urgency: 2, expireTimeout: 0, count: 1, actions: [], hints: {}}];
        compare(stack.slots.length, 1);
        const card = stack.slots[0].card;
        compare(stack.edgeInset, 24);
        compare(stack.y, 62);
        compare(history.x, 1536 - history.width - 24);
        compare(history.y, stack.y);
        const expectedX = 1536 - stack.width - 24;
        for (const size of [0, 500, 960]) {
            root.width = size;
            root.height = size;
            stack.refresh();
            compare(stack.availableHeight, 890);
            compare(stack.x, expectedX);
            compare(stack.slots.length, 1);
            compare(stack.slots[0].card, card);
            verify(!stack.slots[0].hidden);
        }
        // Logical screen changes still resize admission and column placement.
        root.implicitWidth = 1280;
        root.implicitHeight = 720;
        compare(stack.availableHeight, 650);
        compare(stack.x, 1280 - stack.width - 24);
        compare(history.x, 1280 - history.width - 24);
        host.panel = null;
        compare(history.y, 24);
        compare(stack.slots[0].card, card);
        root.implicitHeight = 40;
        compare(stack.availableHeight, 0);
        compare(stack.slots.length, 0);
        compare(stack.dismissAnimation, "slide");
        fixtureServices.settings.snapshot = {appearance: {notificationDismissAnimation: "fade"}};
        compare(stack.dismissAnimation, "fade");
        fixtureServices.settings.snapshot = {appearance: {notificationDismissAnimation: "slide"}};
        compare(stack.dismissAnimation, "slide");
    }
}
'''
        for marker, value in (("X_BINDING", bindings["x"]), ("Y_BINDING", bindings["y"]),
                              ("HEIGHT_BINDING", bindings["availableHeight"]),
                              ("DISMISS_BINDING", bindings["dismissAnimation"]), ("TOP_BINDING", top[1]),
                              ("HISTORY_X", bindings["list_x"]), ("HISTORY_Y", bindings["list_y"])):
            fixture = fixture.replace(marker, value)
        # Keep this diagnostic's fixtures outside the reboot-volatile temp tree.
        state = Path.home() / ".local/state/harmony-panel/probes/notification-native/runs"
        state.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(prefix="geometry-", dir=state) as directory:
            root = Path(directory)
            for path in PANEL.iterdir():
                if path.suffix in (".qml", ".js"):
                    (root / path.name).symlink_to(path)
            (root / "components").symlink_to(PANEL / "components")
            qml = root / "tst_NotificationGeometry.qml"
            qml.write_text(fixture)
            env = {key: value for key, value in os.environ.items()
                   if not key.startswith("HARMONY_")
                   and key not in ("WAYLAND_DISPLAY", "WAYLAND_SOCKET", "HYPRLAND_INSTANCE_SIGNATURE")}
            env |= {"QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software",
                    "PYTHONDONTWRITEBYTECODE": "1"}
            result = subprocess.run(
                ["dbus-run-session", "/usr/lib/qt6/bin/qmltestrunner", "-input", str(qml)],
                env=env, capture_output=True, text=True, timeout=20,
            )
            output = result.stdout + result.stderr
            self.assertEqual(result.returncode, 0, output)
            self.assertIn("Totals: 3 passed, 0 failed", output)


if __name__ == "__main__":
    unittest.main()

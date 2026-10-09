"""Fixed root/child hosts, ownership and clipping, never mapped onto desktop."""

import os
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path


class ConnectivityNativeTests(unittest.TestCase):
    def test_child_input_mask_tracks_floating_surfaces_offscreen(self):
        panel = Path(__file__).resolve().parents[1]
        source = (panel / "ConnectivityPopover.qml").read_text()
        mask = re.search(r"    mask: (Region \{.*\n    \})\n\}", source, re.DOTALL)
        self.assertIsNotNone(mask)
        qml = """import QtQuick
import Quickshell
Scope {
    id: root
    property int width: 360
    property int height: 600
    property bool opened: true
    property Region mask: PRODUCTION_MASK
    Item {
        id: frame
        x: 8; y: 16; width: 344; height: 200
        property Item dropdownSurface: null
        property Item textMenuSurface: null
    }
    Item { id: dropdown; x: 20; y: 220; width: 300; height: 120 }
    Item { id: textMenu; x: 20; y: 350; width: 180; height: 60 }
    function check(ok, name) {
        if (!ok) throw new Error(name);
    }
    function containsItem(item) {
        return Array.from(root.mask.regions).some(region =>
            region.item === item && region.intersection === Intersection.Combine);
    }
    Timer {
        interval: 1; running: true
        onTriggered: {
          try {
            root.check(root.mask.item === frame, "frame geometry");
            root.check(root.mask.intersection === Intersection.Combine, "frame union");
            frame.dropdownSurface = dropdown;
            root.check(root.containsItem(dropdown), "dropdown union");
            // This surface extends below the frame and must not be clickthrough.
            root.check(dropdown.y >= frame.y + frame.height, "dropdown below frame");
            frame.textMenuSurface = textMenu;
            root.check(root.containsItem(textMenu), "text menu union");
            frame.dropdownSurface = null;
            root.check(!root.containsItem(dropdown), "closed dropdown removed");
            root.check(root.containsItem(textMenu), "text menu remains");
            const bounds = Array.from(root.mask.regions).filter(region =>
                region.intersection === Intersection.Intersect);
            root.check(bounds.length === 1, "one intersection");
            root.check(bounds[0].width === root.width, "bounded width");
            root.check(bounds[0].height === root.height, "bounded height");
            root.width = 280;
            root.check(bounds[0].width === 280, "resized bounds");
            root.opened = false;
            root.check(bounds[0].width === 0 && bounds[0].height === 0, "closed bounds");
            console.log("CONNECTIVITY_MASK_PASS");
          } catch (error) {
            console.error("FAILED", error.message);
          } finally {
            Qt.quit();
          }
        }
    }
}
""".replace("PRODUCTION_MASK", mask.group(1))
        with tempfile.TemporaryDirectory(
            prefix="qs-connectivity-mask-", dir="/tmp/opencode"
        ) as directory:
            root = Path(directory)
            fixture = root / "shell.qml"
            fixture.write_text(qml)
            (root / "runtime").mkdir(mode=0o700)
            env = os.environ | {
                "QT_QPA_PLATFORM": "offscreen",
                "QT_QUICK_BACKEND": "software",
                "XDG_RUNTIME_DIR": str(root / "runtime"),
                "XDG_CACHE_HOME": str(root / "cache"),
                "XDG_STATE_HOME": str(root / "state"),
            }
            env.pop("WAYLAND_DISPLAY", None)
            result = subprocess.run(
                ["quickshell", "--path", str(root)],
                env=env,
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                timeout=15,
                check=False,
            )
            self.assertEqual(result.returncode, 0, result.stdout)
            self.assertIn("CONNECTIVITY_MASK_PASS", result.stdout)
            for marker in ("WARN", "ERROR", "FAILED"):
                self.assertNotIn(marker, result.stdout)

    def test_child_navigation_keeps_native_hosts_and_clipped_viewport(self):
        display = os.environ.get("WAYLAND_DISPLAY")
        runtime = os.environ.get("XDG_RUNTIME_DIR")
        if not display or not runtime:
            self.skipTest("Unmapped native host requires Wayland")
        panel = Path(__file__).resolve().parents[1]
        with tempfile.TemporaryDirectory(
            prefix="qs-connectivity-", dir="/tmp/opencode"
        ) as directory:
            root = Path(directory)
            for path in panel.iterdir():
                if path.suffix in {".qml", ".js"} and path.name != "shell.qml":
                    shutil.copy2(path, root / path.name)
            shutil.copytree(panel / "components", root / "components")
            shutil.copytree(panel / "assets", root / "assets")
            (root / "runtime").mkdir(mode=0o700)
            # Production Process wiring, fake helper only: no BlueZ writes.
            (root / "bluetooth_power.py").write_text(
                'import sys\nassert sys.argv[1:] == ["hci0", "on"]\n'
            )
            (root / "shell.qml").write_text("""
import QtQuick
import Quickshell
import "." as Panel
Scope {
    id: root
    property int step: 0
    property real nativeHeight: 0
    property var originalMenu: null
    property real childHeight: 0
    property real rootMargin: 0
    PanelWindow { id: bar; visible: false; implicitWidth: 1000; implicitHeight: 36 }
    Panel.PanelPopover {
        id: popup
        panelWindow: bar
        childPopup: childPopup
        contentComponent: Panel.LegacyControlsMenu {
            bluetoothController: bluetooth
            vpnController: vpn
        }
    }
    Panel.ConnectivityPopover {
        id: childPopup
        parentPopup: popup
        mappingEnabled: false
    }
    Connections {
        target: popup.menu
        function onDetailsRequested(destination, origin) {
            childPopup.open(destination === "bluetooth" ? btDetails : tsDetails, origin);
        }
    }
    Component { id: btDetails; Panel.BluetoothMenu { bluetoothState: ({status: "Connected", devices: Array(80).fill({name: "Fake device", status: "Connected"}), adapterRows: []}) } }
    Component { id: tsDetails; Panel.VpnMenu {} }
    Panel.PopupCoordinator { id: coordinator }
    QtObject { id: host; property var popup; property var bar }
    Component.onCompleted: { host.popup = popup; host.bar = bar; }
    Panel.BluetoothPowerControl {
        id: bluetooth
        snapshot: ({adapters: [{id: "hci0", name: "Fake", state: "on", devices: Array(80).fill({name: "Fake device", state: "connected"})}]})
        onPowerRequested: { console.error("UNEXPECTED ACTION"); Qt.quit(); }
    }
    Panel.BluetoothState {
        id: fakePower
        snapshot: ({adapters: [{id: "hci0", name: "Fake", state: "off", devices: []}]})
    }
    QtObject {
        id: vpn
        property var snapshot: null
        property bool available: false
        property bool actionBusy: false
        property bool canToggle: false
        property string errorText: ""
    }
    function find(item, name) {
        if (item.objectName === name) return item;
        for (const child of item.children) {
            const found = find(child, name);
            if (found) return found;
        }
        return null;
    }
    function layout(item) {
        for (const child of item.children) layout(child);
        if (typeof item.forceLayout === "function") item.forceLayout();
    }
    function check(ok, name) {
        if (!ok) { console.error("FAILED", name); Qt.quit(); }
    }
    Timer {
        interval: 80; running: true; repeat: true
        onTriggered: {
            root.layout(popup.contentItem);
            root.layout(childPopup.contentItem);
            root.check(!popup.visible && !bar.visible && !childPopup.visible, "unmapped");
            if (root.step === 0) {
                fakePower.toggle();
                root.nativeHeight = popup.height;
                root.originalMenu = popup.menu;
                root.childHeight = childPopup.height;
                root.rootMargin = popup.margins.right;
                popup.menu.openDetails("bluetooth");
            } else if (root.step === 1) {
                if (!fakePower.delivered) return;
                root.check(fakePower.actionBusy && fakePower.enabled === false, "helper waits for confirmation");
                fakePower.snapshot = ({adapters: [{id: "hci0", name: "Fake", state: "on", devices: []}]});
                root.check(!fakePower.actionBusy && fakePower.enabled === true, "helper readback");
                root.check(childPopup.opened, "child opened");
                const viewport = root.find(childPopup.contentItem, "popupViewport");
                root.check(viewport.clip && viewport.contentHeight > viewport.height, "clipped details");
                viewport.contentY = 100;
                childPopup.close(true);
                root.check(!childPopup.opened, "child dismissed");
                root.check(childPopup.origin.focus, "origin focus restored");
                popup.menu.openDetails("vpn");
            } else if (root.step === 2) {
                root.check(childPopup.opened && childPopup.menu.choosingExit === false, "Tailscale details");
                root.check(popup.menu === root.originalMenu && popup.height === root.nativeHeight, "stable host");
                root.check(childPopup.height === root.childHeight && popup.margins.right === root.rootMargin, "stationary root and fixed child");
                root.check(childPopup.mask.item === childPopup.frame && childPopup.frame.width <= childPopup.width && childPopup.frame.y + childPopup.frame.height <= childPopup.height, "bounded frame input mask");
                childPopup.menu.advanced = true;
                childPopup.menu.choosingExit = true;
            } else {
                root.check(childPopup.height === root.childHeight && popup.height === root.nativeHeight, "disclosure never resizes native hosts");
                popup.close();
                root.check(!childPopup.opened, "root close closes child");
                popup.menu.openDetails("bluetooth");
                coordinator.registerHost(host);
                coordinator.owner = host;
                coordinator.unregisterHost(host);
                root.check(!childPopup.opened && coordinator.owner === null, "screen removal closes group");
                console.log("CONNECTIVITY_NATIVE_PASS");
                Qt.quit();
            }
            root.step++;
        }
    }
}
""")
            env = os.environ | {
                "QT_QPA_PLATFORM": "wayland",
                "QT_QUICK_BACKEND": "software",
                "WAYLAND_DISPLAY": str(Path(runtime) / display),
                "XDG_RUNTIME_DIR": str(root / "runtime"),
                "XDG_CACHE_HOME": str(root / "cache"),
                "XDG_STATE_HOME": str(root / "state"),
            }
            result = subprocess.run(
                ["quickshell", "--path", str(root)],
                check=False,
                env=env,
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                timeout=15,
            )
            self.assertEqual(result.returncode, 0, result.stdout)
            self.assertIn("CONNECTIVITY_NATIVE_PASS", result.stdout)
            for marker in ("FAILED", "UNEXPECTED ACTION", "ERROR", "WARN"):
                self.assertNotIn(marker, result.stdout)

"""Render production wireless components with inert controllers on local wallpaper."""

import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path


def main():
    destination = Path(sys.argv[1]).resolve()
    if destination.exists():
        raise FileExistsError(destination)
    focused = "--wifi" in sys.argv[2:]
    lists = "--lists" in sys.argv[2:]
    panel = Path(__file__).resolve().parents[1]
    wallpaper = Path.home() / ".config/omarchy/current/background"
    settings = json.loads(
        (Path.home() / ".config/harmony-panel/settings.json").read_text()
    )
    popup = settings.get("appearance", {}).get("popup", {})
    with tempfile.TemporaryDirectory(
        prefix="wireless-preview-", dir="/tmp/opencode"
    ) as directory:
        root = Path(directory)
        (root / "Panel").symlink_to(panel)
        source = """pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "Panel"
import "Panel/components"
import "Panel/components/PopupPalette.js" as Palette
TestCase {
    id: testCase
    name: "WirelessPreview"
    when: windowShown
    visible: true
    width: 816; height: 1496
    component FakeController: QtObject {
        property bool bluetooth: false
        property var snapshot: ({adapters: [{path: "/adapter", name: "wlan0", powered: true, scanning: false}], entries: bluetooth ? [
            {path: "/headphones", adapter: "/adapter", name: "Headphones", connected: true, saved: true, trusted: true},
            {path: "/keyboard", adapter: "/adapter", name: "Keyboard", connected: false, saved: true, trusted: true},
            {path: "/gamepad", adapter: "/adapter", name: "Gamepad", connected: false, saved: true, trusted: false},
            {path: "/speaker", adapter: "/adapter", name: "Living room speaker", connected: false, saved: false},
            {path: "/travel", adapter: "/adapter", name: "Travel keyboard", connected: false, saved: false}
        ] : [
            {path: "/home", adapter: "/adapter", name: "Home network", connected: true, saved: true, security: "psk", signal: 92},
            {path: "/studio", adapter: "/adapter", name: "Studio", connected: false, saved: true, security: "psk", signal: 74},
            {path: "/hotspot", adapter: "/adapter", name: "Travel hotspot", connected: false, saved: true, security: "psk", available: false},
            {path: "/guest", adapter: "/adapter", name: "Guest network", connected: false, saved: false, security: "psk", signal: 74},
            {path: "/library", adapter: "/adapter", name: "Library", connected: false, saved: false, security: "open", signal: 58}
        ]})
        property bool ready: true
        property bool busy: false
        property bool discovering: false
        property string errorText: ""
        property var prompt: null
        property int requestId: 0
        property string lease: ""
        function acquire() { lease = "preview"; return lease; }
        function release(owner) { prompt = null; lease = ""; }
        function cancel(owner) { prompt = null; busy = false; discovering = false; }
        function request(action, target, value, owner) {
            requestId++;
            if (action === "scan") { discovering = bluetooth; return; }
            busy = true;
            prompt = {lease: owner, requestId: requestId, id: "sample", kind: bluetooth ? "RequestConfirmation" : "RequestPassphrase", display: false, code: bluetooth ? "123456" : ""};
        }
    }
    Rectangle {
        id: canvas
        anchors.fill: parent
        color: "#201e1b"
        Text {
            x: 24; y: 20
            text: "Wireless · actions in context"
            color: "#e0e0e0"; font.pixelSize: 24
        }
        Text {
            x: 24; y: 58
            text: "Implemented components · synthetic state · local wallpaper"
            color: "#aaaaaa"; font.pixelSize: 13
        }
        Repeater {
            model: ["Wi-Fi · current row collapsed", "Saved networks · direct actions", "Join network · local password", "Current network · local confirmation", "Bluetooth · saved devices", "Pair device · local code"]
            delegate: Item {
                id: cell
                required property int index
                required property string modelData
                x: 24 + (index % 2) * 396
                y: 96 + Math.floor(index / 2) * 452
                width: 372; height: 432
                FakeController { id: fake; bluetooth: cell.index >= 4 }
                Text {
                    text: cell.modelData
                    color: "#e0e0e0"; font.pixelSize: 14
                }
                Image {
                    y: 32; width: parent.width; height: 400
                    source: WALLPAPER
                    fillMode: Image.PreserveAspectCrop
                }
                PanelPopupFrame {
                    objectName: "previewFrame" + cell.index
                    x: 6; y: 44; width: 360; height: Math.min(384, implicitHeight)
                    contentComponent: cell.index >= 4 ? bluetoothMenu : wifiMenu
                }
                Component {
                    id: wifiMenu
                    NetworkMenu {
                        controller: fake
                        networkState: ({name: "192.0.2.24", status: "Home network", signalText: "92%", kind: "wifi", connected: true, available: true, signal: 92, details: [{label: "IPv4", value: "192.0.2.24", monospace: true}, {label: "Interface", value: "wlan0"}, {label: "SSID", value: "Home network"}]})
                    }
                }
                Component {
                    id: bluetoothMenu
                    BluetoothMenu {
                        controller: fake
                        bluetoothState: ({status: "On · 1 connected", power: "on", available: true})
                    }
                }
            }
        }
        Text {
            x: 24; y: 1470
            text: "Actual QML · no radio operations · no compositor blur"
            color: "#aaaaaa"; font.pixelSize: 12
        }
    }
    function test_capture() {
        let palette = Object.assign({}, Palette.defaults());
        const overrides = POPUP;
        for (const group of Object.keys(overrides))
            palette[group] = Object.assign({}, palette[group], overrides[group]);
        PopupStyle.palette = palette;
        for (let i = 0; i < 6; ++i) {
            const frame = findChild(canvas, "previewFrame" + i);
            frame.menu.reset();
            const wireless = findChild(frame.menu, "wirelessControls");
            if (i === 1) wireless.showSaved = true;
            if (i === 2 || i === 5) {
                wireless.showAvailable = true;
                wireless.request(i === 5 ? "pair" : "connect", i === 5 ? "/travel" : "/guest", null);
            }
            if (i === 3) wireless.ask("forget", wireless.entries[0], null, null);
            frame.menu.forceActiveFocus();
        }
        wait(200);
        grabImage(canvas).save(DESTINATION);
    }
}
"""
        if lists:
            source = source.replace('width: 816; height: 1496', 'width: 816; height: 552')
            source = source.replace('model: ["Wi-Fi · current row collapsed", "Saved networks · direct actions", "Join network · local password", "Current network · local confirmation", "Bluetooth · saved devices", "Pair device · local code"]', 'model: ["Saved networks", "Join network"]')
            source = source.replace('y: 1470', 'y: 530')
            source = source.replace('i < 6', 'i < 2')
            source = source.replace('if (i === 1) wireless.showSaved = true;', '''
            const extra = [];
            for (let n = 0; n < 8; ++n)
                extra.push({path: "/sample" + n, adapter: "/adapter", name: ["Office", "Airport", "Home", "Guest"][n % 4] + " " + (n + 1), connected: false, saved: i === 0, available: n % 3 !== 0, security: "psk", signal: 60 - n});
            wireless.controller.snapshot = Object.assign({}, wireless.controller.snapshot, {entries: wireless.entries.concat(extra)});
            wireless.showSaved = i === 0;
            wireless.showAvailable = i === 1;
            ''')
            source = source.replace('wait(200);', '''wait(200);
        for (let i = 0; i < 2; ++i) {
            const frame = findChild(canvas, "previewFrame" + i);
            const card = findChild(frame, "wirelessCard-" + (i === 0 ? "/studio" : "/guest"));
            const viewport = findChild(frame, "popupViewport");
            console.log("list", i, "row height", card.height, "frame", frame.width, frame.height, "viewport", viewport.height, "content", viewport.contentHeight);
            verify(frame.height <= 384);
            verify(viewport.contentHeight > viewport.height);
        }''')
        elif focused:
            source = source.replace('width: 816; height: 1496', 'width: 408; height: 820')
            source = source.replace('model: ["Wi-Fi · current row collapsed", "Saved networks · direct actions", "Join network · local password", "Current network · local confirmation", "Bluetooth · saved devices", "Pair device · local code"]', 'model: ["Current network · expanded details"]')
            source = source.replace('width: 372; height: 432', 'width: 372; height: 692')
            source = source.replace('height: 400', 'height: 660')
            source = source.replace('Math.min(384, implicitHeight)', 'Math.min(644, implicitHeight)')
            source = source.replace('y: 1470', 'y: 794')
            source = source.replace('i < 6', 'i < 1')
            source = source.replace('if (i === 1) wireless.showSaved = true;', 'wireless.selectedPath = "/home";')
        source = source.replace("DESTINATION", json.dumps(str(destination)))
        source = source.replace("WALLPAPER", json.dumps(wallpaper.resolve().as_uri()))
        source = source.replace("POPUP", json.dumps(popup))
        (root / "tst_preview.qml").write_text(source)
        env = os.environ | {
            "QT_QPA_PLATFORM": "offscreen",
            "QT_QUICK_BACKEND": "rhi",
            "QSG_RHI_BACKEND": "opengl",
        }
        env.pop("WAYLAND_DISPLAY", None)
        subprocess.run(
            ["/usr/lib/qt6/bin/qmltestrunner", "-input", str(root / "tst_preview.qml")],
            env=env,
            timeout=20,
            check=True,
        )
        if not destination.is_file() or destination.stat().st_size == 0:
            raise RuntimeError("Preview image was not saved")


if __name__ == "__main__":
    main()

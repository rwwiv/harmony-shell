import ".."
import "../PopupPlacement.js" as Placement
import "../components"
import QtQuick
import QtTest
import "TailscaleFixture.js" as Tailscale

TestCase {
    id: testCase

    function snapshot(state, devices) {
        return {
            "adapters": [
                {
                    "id": "hci0",
                    "name": "Adapter",
                    "state": state,
                    "devices": devices || []
                }
            ]
        };
    }

    function fixture() {
        const bluetooth = createTemporaryObject(controllerFactory, testCase, {
            "snapshot": snapshot("off")
        });
        const vpn = createTemporaryObject(vpnFactory, testCase);
        const menu = createTemporaryObject(menuFactory, testCase, {
            "bluetoothController": bluetooth,
            "vpnController": vpn,
            "dndEnabled": false,
            "inhibited": true
        });
        powerSpy.target = bluetooth;
        powerSpy.clear();
        detailsSpy.target = menu;
        detailsSpy.clear();
        wait(0);
        return {
            "bluetooth": bluetooth,
            "vpn": vpn,
            "menu": menu,
            "tile": findChild(menu, "bluetoothTile"),
            "vpnTile": findChild(menu, "vpnTile")
        };
    }

    function test_power_request_waits_for_confirmed_readback() {
        const f = fixture();
        const width = f.tile.width;
        const height = f.tile.height;
        mouseClick(f.tile.mainButton);
        compare(powerSpy.count, 1);
        compare(powerSpy.signalArguments[0][0], "hci0");
        compare(powerSpy.signalArguments[0][1], true);
        verify(f.bluetooth.actionBusy);
        verify(!f.tile.mainButton.enabled);
        verify(f.tile.detailsButton.enabled);
        verify(findChild(f.tile, "requestProgress").visible);
        verify(!f.tile.mainButton.inverted);
        mouseClick(f.tile.mainButton);
        compare(powerSpy.count, 1);
        f.bluetooth.requestFinished("");
        verify(f.bluetooth.actionBusy);
        f.bluetooth.snapshot = snapshot("enabling");
        compare(f.bluetooth.enabled, false);
        f.bluetooth.snapshot = snapshot("on");
        verify(!f.bluetooth.actionBusy);
        verify(f.tile.mainButton.inverted);
        compare(f.tile.width, width);
        compare(f.tile.height, height);
    }

    function test_error_persists_and_details_work_during_pending_and_off() {
        const f = fixture();
        mouseClick(f.tile.mainButton);
        mouseClick(f.tile.detailsButton);
        compare(detailsSpy.signalArguments[0][0], "bluetooth");
        compare(detailsSpy.signalArguments[0][1], f.tile.detailsButton);
        f.bluetooth.requestFinished("Permission denied");
        compare(f.bluetooth.enabled, false);
        compare(findChild(f.menu, "connectivityError"), null);
        verify(f.tile.description.includes("Permission denied"));
        f.menu.dndError = "DND failed";
        f.menu.idleError = "Idle failed";
        compare(findChild(f.menu, "connectivityError"), null);
        verify(findChild(f.menu, "dndError").text.includes("DND failed"));
        verify(findChild(f.menu, "idleError").text.includes("Idle failed"));
        f.bluetooth.snapshot = snapshot("off");
        compare(f.bluetooth.errorText, "Permission denied");
        mouseClick(f.tile.detailsButton);
        compare(detailsSpy.count, 2);
    }

    function test_transitions_and_errors_do_not_duplicate_child_feedback() {
        const f = fixture();
        compare(findChild(f.menu, "connectivityError"), null);
        mouseClick(f.tile.mainButton);
        verify(findChild(f.tile, "requestProgress").visible);
        compare(findChild(f.menu, "connectivityError"), null);
        f.vpn.actionBusy = true;
        f.vpn.snapshot = Tailscale.snapshot("connecting");
        verify(findChild(f.vpnTile, "requestProgress").visible);
        compare(findChild(f.menu, "connectivityError"), null);
        f.vpn.errorText = "Connection not confirmed";
        f.vpn.actionError = "Connection not confirmed";
        compare(findChild(f.menu, "connectivityError"), null);
        compare(f.vpnTile.description, "Connection not confirmed");
    }

    function test_unavailable_vpn_does_not_confirm_stale_connectivity_or_allow_writes() {
        const f = fixture();
        f.vpn.snapshot = Tailscale.snapshot("connected");
        f.vpn.canToggle = true;
        f.vpn.available = false;
        f.vpn.errorText = "Invalid Tailscale response";
        compare(f.vpnTile.modeEnabled, null);
        verify(!f.vpnTile.mainButton.enabled);
        verify(!f.vpnTile.mainButton.inverted);
        verify(!f.vpnTile.description.includes("Invalid"));
        mouseClick(f.vpnTile.mainButton);
        compare(f.vpn.calls, 0);
    }

    function test_timeout_disappearance_blocked_and_multiple_adapters() {
        const f = fixture();
        f.bluetooth.confirmationTimeout = 10;
        f.bluetooth.toggle();
        tryCompare(f.bluetooth, "actionBusy", false);
        verify(f.bluetooth.errorText.includes("not confirmed"));
        f.bluetooth.confirmationTimeout = 6000;
        f.bluetooth.toggle();
        f.bluetooth.snapshot = {
            "adapters": []
        };
        verify(!f.bluetooth.actionBusy);
        verify(f.bluetooth.errorText.includes("disappeared"));
        compare(f.bluetooth.enabled, null);
        f.bluetooth.snapshot = snapshot("blocked");
        verify(!f.bluetooth.canToggle);
        verify(f.tile.detailsButton.enabled);
        f.bluetooth.snapshot = {
            "adapters": snapshot("on").adapters.concat([
                {
                    "id": "hci1",
                    "state": "off"
                }
            ])
        };
        verify(!f.bluetooth.canToggle);
    }

    function test_unavailable_main_never_falls_back_to_details() {
        const f = fixture();
        mouseClick(f.vpnTile.mainButton);
        compare(detailsSpy.count, 0);
        compare(f.vpn.calls, 0);
        f.vpn.canToggle = true;
        wait(30);
        mouseClick(f.vpnTile.mainButton);
        compare(f.vpn.calls, 1);
        compare(detailsSpy.count, 0);
        f.vpn.actionBusy = true;
        verify(!f.vpnTile.mainButton.enabled);
        mouseClick(f.vpnTile.detailsButton);
        compare(detailsSpy.signalArguments[0][0], "vpn");
        compare(f.vpn.calls, 1);
    }

    function test_geometry_focus_and_stable_frame_navigation() {
        const f = fixture();
        for (const tile of [f.tile, f.vpnTile]) {
            compare(tile.width, 160);
            compare(tile.height, 48);
            compare(tile.detailsButton.width, 40);
            const label = findChild(tile.mainButton, "toggleLabel");
            verify(label.width >= label.implicitWidth);
            tile.text = "An extremely long translated connectivity label";
            compare(tile.height, 48);
            compare(label.elide, Text.ElideRight);
        }
        const frame = createTemporaryObject(frameFactory, testCase);
        const menu = frame.menu;
        menu.bluetoothController = f.bluetooth;
        menu.vpnController = f.vpn;
        const viewport = findChild(frame, "popupViewport");
        const host = frame.parent;
        wait(30);
        const oldHeight = menu.implicitHeight;
        menu.openDetails("bluetooth");
        wait(0);
        compare(findChild(menu, "connectivityBack"), null);
        f.bluetooth.snapshot = snapshot("on", Array(30).fill({
            "name": "Long fake device",
            "state": "connected"
        }));
        wait(0);
        verify(viewport.clip);
        compare(menu.implicitHeight, oldHeight);
        verify(findChild(menu, "bluetoothTile").visible);
        compare(frame.parent, host);
        compare(frame.width, 360);
    }

    function test_child_placement_flips_and_clamps() {
        compare(Placement.childLeft(1920, 1500, 376, 376), 1112);
        compare(Placement.childLeft(1920, 20, 376, 376), 408);
        compare(Placement.childLeft(800, 400, 376, 376), 12);
        const narrow = Placement.childLeft(500, 100, 376, 376);
        verify(narrow >= 0 && narrow + 376 <= 500);
        compare(Placement.childLeft(300, 0, 300, 300), 0);
    }

    function test_connectivity_errors_preserve_bar_artwork_and_accessible_status() {
        const f = fixture();
        const button = createTemporaryObject(buttonFactory, testCase, {
            "bluetoothController": f.bluetooth,
            "vpnController": f.vpn
        });
        verify(waitForRendering(button));
        const image = grabImage(button.loadedContent);
        const width = button.width;
        button.bluetoothActionError = "Launcher failed";
        f.bluetooth.snapshot = snapshot("blocked");
        f.vpn.errorText = "Permission denied";
        const snap = Tailscale.snapshot();
        snap.health = true;
        f.vpn.snapshot = snap;
        verify(button.hint.includes("Launcher failed"));
        verify(button.Accessible.description.includes("Permission denied"));
        verify(waitForRendering(button));
        verify(image.equals(grabImage(button.loadedContent)));
        compare(findChild(button, "connectivityAttention"), null);
        compare(findChild(button, "activeIndicator"), null);
        compare(button.width, width);
        button.dndEnabled = true;
        compare(findChild(button, "activeIndicator"), null);
        button.connectivityEnabled = false;
        compare(findChild(button, "activeIndicator"), null);
        compare(button.width, width);
    }

    name: "Connectivity"
    visible: true
    when: windowShown
    width: 440
    height: 600

    Component {
        id: controllerFactory

        BluetoothPowerControl {}
    }

    Component {
        id: vpnFactory

        QtObject {
            property var snapshot: Tailscale.snapshot("disconnected")
            property bool actionBusy: false
            property bool available: true
            property bool canToggle: false
            property string errorText: ""
            property string actionError: ""
            property int calls: 0

            function toggle() {
                calls++;
            }
        }
    }

    Component {
        id: menuFactory

        LegacyControlsMenu {}
    }

    Component {
        id: buttonFactory

        ControlsButton {}
    }

    Component {
        id: frameFactory

        PanelPopupFrame {
            id: fakeFrame

            property int dismissals: 0

            width: 360
            height: Math.min(240, implicitHeight)
            Keys.onEscapePressed: dismissals++

            contentComponent: LegacyControlsMenu {}
        }
    }

    SignalSpy {
        id: powerSpy

        signalName: "powerRequested"
    }

    SignalSpy {
        id: detailsSpy

        signalName: "detailsRequested"
    }
}

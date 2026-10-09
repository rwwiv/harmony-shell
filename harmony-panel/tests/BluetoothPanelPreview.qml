pragma ComponentBehavior: Bound
import QtQuick
import "../assets/icons" as Icons
import QtQuick.Controls
import "../components" as Shared
import "../Settings.js" as Settings

Rectangle {
    required property string settingsJson
    width: 1488
    // Keep the offscreen RHI viewport fixed while pairing changes panel height.
    height: 560
    color: "#151413"
    Component.onCompleted: {
        const parsed = Settings.parse(settingsJson);
        if (parsed.error)
            throw new Error("Invalid preview palette");
        Shared.PopupStyle.palette = parsed.snapshot.appearance.popup;
        Shared.PopupStyle.roundedCorners = parsed.snapshot.appearance.roundedCorners;
        Icons.IconStyle.heavy = parsed.snapshot.appearance.heavy;
        overview.backend.snapshot = Object.assign({}, overview.backend.snapshot, {
            entries: overview.backend.snapshot.entries.map(e => e.connected ? Object.assign({}, e, {
                    battery: 0
                }) : e).concat(["Keyboard", "Studio mouse", "Desk speaker"].map((name, index) => ({
                        path: "/device/saved-" + index,
                        adapter: "/adapter/one",
                        name: name,
                        saved: true,
                        connected: index < 2,
                        trusted: true,
                        blocked: false
                    })))
        });
        overview.panel.reset();
        off.backend.snapshot = Object.assign({}, off.backend.snapshot, {
            adapters: off.backend.snapshot.adapters.map(a => Object.assign({}, a, {
                    powered: false
                }))
        });
        off.panel.reset();
        overflow.backend.snapshot = overview.backend.snapshot;
        overflow.panel.reset();
        overflow.panel.actions.savedExpanded = false;
        pairing.panel.reset();
        pairing.panel.actions.showAvailable = true;
        pairing.panel.actions.request("pair", "/device/nearby", null);
        pairing.backend.prompt = pairing.backend.promptFor("RequestConfirmation");
    }
    Label {
        x: 16
        y: 12
        text: "Bluetooth"
        color: "#e0e0e0"
        font.pixelSize: 15
    }
    Label {
        x: 752
        y: 12
        text: "Pair device · confirmation"
        color: "#e0e0e0"
        font.pixelSize: 15
    }
    BluetoothPanelFixture {
        id: overview
        x: 16
        y: 40
    }
    Label {
        x: 1120
        y: 12
        text: "Bluetooth off"
        color: "#e0e0e0"
        font.pixelSize: 15
    }
    BluetoothPanelFixture {
        id: off
        x: 1120
        y: 40
    }
    BluetoothPanelFixture {
        id: pairing
        x: 752
        y: 40
    }
    Label {
        x: 384
        y: 12
        text: "Saved collapsed"
        color: "#e0e0e0"
        font.pixelSize: 15
    }
    BluetoothPanelFixture {
        id: overflow
        x: 384
        y: 40
    }
}

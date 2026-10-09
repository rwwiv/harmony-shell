pragma ComponentBehavior: Bound
import QtQuick
import "../assets/icons" as Icons
import QtQuick.Controls
import "../components"
import "../Settings.js" as Settings

Rectangle {
    id: preview
    required property string settingsJson
    Component.onCompleted: {
        const parsed = Settings.parse(settingsJson);
        if (parsed.error)
            throw new Error("Invalid preview palette");
        PopupStyle.palette = parsed.snapshot.appearance.popup;
        PopupStyle.roundedCorners = parsed.snapshot.appearance.roundedCorners;
        Icons.IconStyle.heavy = parsed.snapshot.appearance.heavy;
    }
    width: 1128
    readonly property real firstRowHeight: Math.max(connected.height, joining.height, picker.height)
    height: firstRowHeight + Math.max(observerFailure.height, wirelessFailure.height, poweredOff.height) + 64
    color: "#151413"
    component Example: Column {
        id: example
        required property string caption
        required property string stage
        width: 360
        y: 16
        spacing: 12
        Label {
            text: example.caption
            color: "#e0e0e0"
            font.pixelSize: 15
        }
        NetworkPanelFixture {
            id: fixture
            panel.animationsEnabled: false
        }
        Component.onCompleted: {
            const snapshot = JSON.parse(JSON.stringify(fixture.backend.snapshot));
            snapshot.entries[1].name = "New studio";
            snapshot.entries[1].security = "psk";
            if (stage === "off") {
                snapshot.adapters[0].powered = false;
                snapshot.entries = [];
            }
            fixture.backend.snapshot = snapshot;
            fixture.panel.reset();
            if (stage === "observer-failure")
                fixture.panel.networkState = Object.assign({}, fixture.panel.networkState, {
                    available: false
                });
            if (stage === "wireless-failure")
                fixture.backend.ready = false;
            if (stage === "picker" || stage === "joining") {
                fixture.panel.chooseNetwork();
                fixture.backend.ack();
            }
            if (stage === "joining") {
                fixture.panel.actions.connectEntry("/network/guest");
                fixture.backend.prompt = fixture.backend.promptFor("preview", "New studio");
            }
        }
    }
    Example {
        id: connected
        x: 16
        caption: "Connected · Ethernet + Wi-Fi"
        stage: "connected"
    }
    Example {
        id: picker
        x: 384
        caption: "Choose network · wlan0"
        stage: "picker"
    }
    Example {
        id: joining
        x: 752
        caption: "Join a network · inline password"
        stage: "joining"
    }
    Example {
        id: observerFailure
        x: 16
        y: preview.firstRowHeight + 48
        caption: "Network observation failed · Unknown"
        stage: "observer-failure"
    }
    Example {
        id: wirelessFailure
        x: 384
        y: preview.firstRowHeight + 48
        caption: "Wi-Fi observation failed · Unknown"
        stage: "wireless-failure"
    }
    Example {
        id: poweredOff
        x: 752
        y: preview.firstRowHeight + 48
        caption: "Confirmed Wi-Fi Off"
        stage: "off"
    }
}

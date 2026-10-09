import QtQuick
import "../assets/icons" as Icons
import QtQuick.Controls
import ".."
import "../components"
import "../Settings.js" as Settings
import "TailscaleFixture.js" as Tailscale

Rectangle {
    required property string settingsJson
    Component.onCompleted: {
        const parsed = Settings.parse(settingsJson);
        if (parsed.error)
            throw new Error("Invalid preview palette");
        PopupStyle.palette = parsed.snapshot.appearance.popup;
        PopupStyle.roundedCorners = parsed.snapshot.appearance.roundedCorners;
        Icons.IconStyle.heavy = parsed.snapshot.appearance.heavy;
    }
    width: 1864
    height: Math.max(normal.height, options.height, unknown.height, routingOff.height, clientOff.height) + 32
    color: "#151413"
    component Example: Column {
        id: example
        required property string caption
        property alias menu: menu
        property alias fixture: fixture
        width: 360
        spacing: 12
        Label {
            text: example.caption
            color: "#e0e0e0"
            font.pixelSize: 15
        }
        Item {
            width: parent.width
            height: menu.implicitHeight + 32
            PopupSurface {
                anchors.fill: parent
                radius: menu.popupRadius
            }
            VpnPanelFixture {
                id: fixture
                snapshot: {
                    const snap = Tailscale.snapshot();
                    snap.ips.push("fd7a:115c:a1e0::c501:4685");
                    return snap;
                }
            }
            VpnMenu {
                id: menu
                x: 16
                y: 16
                width: parent.width - 32
                controller: fixture
                animationsEnabled: false
            }
        }
    }
    Example {
        id: normal
        x: 16
        y: 16
        caption: "Connected · observed state"
    }
    Example {
        id: options
        x: 384
        y: 16
        caption: "More options"
        menu.advanced: true
    }
    Example {
        id: unknown
        x: 752
        y: 16
        caption: "Unavailable · unknown preferences"
        menu.advanced: true
        fixture.available: false
    }
    Example {
        id: routingOff
        x: 1120
        y: 16
        caption: "Connected · routing disabled"
        Component.onCompleted: {
            const snap = JSON.parse(JSON.stringify(fixture.snapshot));
            snap.exitNode = "";
            fixture.snapshot = snap;
        }
    }
    Example {
        id: clientOff
        x: 1488
        y: 16
        caption: "Client off · routing controls hidden"
        Component.onCompleted: {
            const snap = JSON.parse(JSON.stringify(fixture.snapshot));
            snap.exitNode = "";
            snap.tailscale = "disconnected";
            fixture.snapshot = snap;
        }
    }
}

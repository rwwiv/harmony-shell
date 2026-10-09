import QtQuick
import QtQuick.Controls
import ".."
import "../components"
import "../assets/icons" as Icons
import "../Settings.js" as Settings
import "TailscaleFixture.js" as Tailscale

Rectangle {
    id: root
    required property string settingsJson
    width: 1304
    height: Math.max(normal.height, narrow.height, enlarged.height, missing.height) + 32
    color: "#151413"
    Component.onCompleted: {
        const parsed = Settings.parse(settingsJson);
        if (parsed.error)
            throw new Error("Invalid preview palette");
        PopupStyle.palette = parsed.snapshot.appearance.popup;
        PopupStyle.roundedCorners = parsed.snapshot.appearance.roundedCorners;
        Icons.IconStyle.heavy = parsed.snapshot.appearance.heavy;
    }
    component Example: Column {
        id: example
        required property string caption
        property bool multiple: false
        property bool missing: false
        property bool enlarged: false
        spacing: 12
        Label {
            width: parent.width
            text: example.caption
            wrapMode: Text.Wrap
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
                    snap.tailnet = "_grafana_dev";
                    snap.ips = example.missing ? [] : example.multiple ? ["100.64.0.1", "100.64.0.123", "fd7a:115c:a1e0:ab12:abcd:1234:5678:9999", "fd7a:115c:a1e0:ab12:abcd:1234:5678:8888"] : ["100.64.0.1", "fd7a:115c:a1e0::c501:4685"];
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
                Component.onCompleted: {
                    if (example.enlarged)
                        enlargeAddresses(contentItem);
                }
                function enlargeAddresses(item) {
                    if (["vpnIPv4", "vpnIPv6"].includes(item.objectName))
                        item.font.pixelSize = 22;
                    for (const child of item.children)
                        enlargeAddresses(child);
                }
            }
        }
    }
    Example {
        id: normal
        x: 16
        y: 16
        width: 360
        caption: "Native scale · connection details"
    }
    Example {
        id: narrow
        x: 392
        y: 16
        width: 272
        caption: "Narrow · multiple addresses"
        multiple: true
    }
    Example {
        id: enlarged
        x: 680
        y: 16
        width: 336
        caption: "22px addresses · wrapping"
        multiple: true
        enlarged: true
    }
    Example {
        id: missing
        x: 1032
        y: 16
        width: 256
        caption: "Missing addresses"
        missing: true
    }
}

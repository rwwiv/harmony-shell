pragma ComponentBehavior: Bound
import QtQuick
import ".."
import "../components"
import "../assets/icons" as Icons
import "../Settings.js" as Settings
import "TailscaleFixture.js" as Tailscale

Rectangle {
    id: root
    required property string settingsJson
    width: examples.width + 32
    height: examples.height + 32
    color: "#151413"
    Component.onCompleted: {
        const parsed = Settings.parse(settingsJson);
        if (parsed.error)
            throw new Error("Invalid preview palette");
        PopupStyle.palette = parsed.snapshot.appearance.popup;
        PopupStyle.roundedCorners = parsed.snapshot.appearance.roundedCorners;
        Icons.IconStyle.heavy = parsed.snapshot.appearance.heavy;
    }
    Row {
        id: examples
        x: 16
        y: 16
        spacing: 16
        Repeater {
            model: [
                {
                    caption: "Normal · collapsed",
                    expanded: false,
                    state: "connected",
                    width: 360
                },
                {
                    caption: "Connection details · expanded",
                    expanded: true,
                    state: "connected",
                    width: 360
                },
                {
                    caption: "Unknown · expanded",
                    expanded: true,
                    state: "unknown",
                    width: 360
                },
                {
                    caption: "Client Off · collapsed",
                    expanded: false,
                    state: "off",
                    width: 360
                },
                {
                    caption: "Narrow · long multiple addresses",
                    expanded: true,
                    state: "long",
                    width: 272
                },
                {
                    caption: "22px addresses · expanded",
                    expanded: true,
                    state: "enlarged",
                    width: 336
                }
            ]
            Column {
                id: example
                required property var modelData
                width: modelData.width
                spacing: 12
                Text {
                    width: parent.width
                    text: example.modelData.caption
                    textFormat: Text.PlainText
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
                        available: example.modelData.state !== "unknown"
                        snapshot: {
                            const snap = Tailscale.snapshot();
                            snap.tailnet = "_grafana_dev";
                            snap.ips = ["100.64.0.1", "fd7a:115c:a1e0::c501:4685"];
                            if (["long", "enlarged"].includes(example.modelData.state))
                                snap.ips = ["100.64.0.1", "100.64.0.123", "fd7a:115c:a1e0:ab12:abcd:1234:5678:9999", "fd7a:115c:a1e0:ab12:abcd:1234:5678:8888"];
                            if (example.modelData.state === "off") {
                                snap.tailscale = "disconnected";
                                snap.exitNode = "";
                            }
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
                        detailsExpanded: example.modelData.expanded
                        Component.onCompleted: {
                            if (example.modelData.state === "enlarged")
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
        }
    }
}

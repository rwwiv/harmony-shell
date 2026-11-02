pragma ComponentBehavior: Bound

import QtQuick
import "assets/icons" as Icons
import QtQuick.Shapes
import "Network.js" as Network

Item {
    id: root
    property var networkState: Network.view(null)
    property string iconProfile: "ripple"
    property color color: "#e0e0e0"
    property real outlineWidth: 0.75
    // Set to 3 to compare the lighter contact pattern.
    property int ethernetContacts: 4
    property bool ethernetFlipped: true
    property real ethernetWidthScale: 0.925
    readonly property bool custom: iconProfile === "ripple" && !!networkState.available
    readonly property int waves: !networkState.connected ? 0 : networkState.signal === null ? 3 : networkState.signal < 34 ? 1 : networkState.signal < 67 ? 2 : 3
    implicitWidth: 20
    implicitHeight: 18
    // Union of 18px Wi-Fi bands and bounded native glyphs, in both profiles.
    readonly property rect layoutBounds: Qt.rect((width - 18) / 2, (height - 16) / 2, 18, 16)
    readonly property rect opticalBounds: Qt.rect((width - 18) / 2, (height - 16) / 2, 17, 16)
    readonly property rect headerOpticalBounds: Icons.IconStyle.heavy ? Qt.rect(1, 1, 18, 15) : iconProfile === "ripple" ? Qt.rect(1.515, 1, 16.97, 15) : Qt.rect(0, 0, 0, 0)

    GlyphIcon {
        verticalInkCentered: true
        anchors.centerIn: parent
        width: 16
        height: 16
        visible: !Icons.IconStyle.heavy && root.iconProfile !== "ripple"
        text: Network.glyph(root.networkState)
        // This font's unknown-strength Wi-Fi raster sits 1px above its tight metrics.
        anchors.verticalCenterOffset: text === "󰖩" ? 1 : 0
        // Wi-Fi has a shallow ink box; retain the reference presets unchanged.
        fontSize: root.iconProfile === "waybar" && root.networkState.available && (!root.networkState.connected || (root.networkState.kind !== "ethernet" && root.networkState.kind !== "other")) ? 19 : 16
        color: root.color
    }
    CustomIcon {
        anchors.centerIn: parent
        width: 18
        height: 18
        visible: !Icons.IconStyle.heavy && root.iconProfile === "ripple" && !root.networkState.available
        kind: "unknown"
        color: root.color
    }
    Shape {
        anchors.centerIn: parent
        width: 20
        height: 18
        visible: !Icons.IconStyle.heavy && root.custom && root.networkState.kind !== "ethernet" && root.networkState.kind !== "other"
        anchors.verticalCenterOffset: -2
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: root.color
            strokeWidth: root.waves >= 3 ? 0 : root.outlineWidth
            fillColor: root.waves >= 3 ? root.color : "transparent"
            PathSvg {
                path: root.waves >= 3 ? "M 1.515,7.515 A 12,12 0 0 1 18.485,7.515 L 16.718,9.282 A 9.5,9.5 0 0 0 3.282,9.282 Z" : "M 2.049,7.519 A 11.625,11.625 0 0 1 17.951,7.519 L 16.712,8.757 A 9.875,9.875 0 0 0 3.288,8.757 Z"
            }
        }
        ShapePath {
            strokeColor: root.color
            strokeWidth: root.waves >= 2 ? 0 : root.outlineWidth
            fillColor: root.waves >= 2 ? root.color : "transparent"
            PathSvg {
                path: root.waves >= 2 ? "M 4.343,10.343 A 8,8 0 0 1 15.657,10.343 L 13.889,12.111 A 5.5,5.5 0 0 0 6.111,12.111 Z" : "M 4.880,10.350 A 7.625,7.625 0 0 1 15.120,10.350 L 13.881,11.589 A 5.875,5.875 0 0 0 6.119,11.589 Z"
            }
        }
        ShapePath {
            strokeColor: root.color
            strokeWidth: root.waves >= 1 ? 0 : root.outlineWidth
            fillColor: root.waves >= 1 ? root.color : "transparent"
            PathSvg {
                path: root.waves >= 1 ? "M 7.172,13.172 A 4,4 0 0 1 12.828,13.172 L 10,17 Z" : "M 7.674,13.220 A 3.625,3.625 0 0 1 12.326,13.220 L 10.000,16.369 Z"
            }
        }
    }
    Shape {
        anchors.centerIn: parent
        width: 20
        height: 18
        visible: !Icons.IconStyle.heavy && root.custom && (root.networkState.kind === "ethernet" || root.networkState.kind === "other")
        rotation: root.ethernetFlipped ? 180 : 0
        transform: Scale {
            origin.x: 10
            origin.y: 9
            xScale: root.ethernetWidthScale
        }
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: "transparent"
            strokeWidth: 0
            fillColor: root.networkState.connected ? root.color : "#888888"
            fillRule: ShapePath.OddEvenFill
            PathSvg {
                // Short enclosed contacts sit high above the wider latch step.
                path: "M 3,2.5 H 17 V 12.5 H 13.5 V 15.5 H 6.5 V 12.5 H 3 Z " + (root.ethernetContacts === 4 ? "M 4.5,4 H 6.5 V 8.5 H 4.5 Z M 7.5,4 H 9.5 V 8.5 H 7.5 Z M 10.5,4 H 12.5 V 8.5 H 10.5 Z M 13.5,4 H 15.5 V 8.5 H 13.5 Z" : "M 5,4 H 7 V 8.5 H 5 Z M 9,4 H 11 V 8.5 H 9 Z M 13,4 H 15 V 8.5 H 13 Z")
            }
        }
    }
    HeavyIcon {
        anchors.centerIn: parent
        visible: Icons.IconStyle.heavy
        kind: !root.networkState.available ? "unknown" : root.networkState.kind === "ethernet" || root.networkState.kind === "other" ? (root.networkState.connected ? "ethernet" : "ethernet-disconnected") : "wifi-" + root.waves
        color: root.color
    }
}

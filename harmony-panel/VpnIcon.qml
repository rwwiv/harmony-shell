pragma ComponentBehavior: Bound

import QtQuick
import "assets/icons" as Icons
import QtQuick.Shapes
import QtQuick.Effects
import "Vpn.js" as Vpn

Item {
    id: root
    property var vpnState: Vpn.view(null)
    property string iconProfile: "ripple"
    property color color: "#e0e0e0"
    // Compatibility setting; status artwork always changes immediately.
    property bool animationsEnabled: true
    readonly property bool unknown: !vpnState.connected && !!vpnState.partial
    readonly property bool off: !vpnState.connected && !vpnState.partial
    implicitWidth: 20
    implicitHeight: 18
    // Shield, round-capped off slash, and bounded native glyph union.
    readonly property rect layoutBounds: Qt.rect((width - 16) / 2, (height - 16) / 2, 16, 16)
    readonly property rect opticalBounds: Qt.rect((width - 14) / 2, (height - 16) / 2, 14, 16)
    readonly property rect headerOpticalBounds: Icons.IconStyle.heavy ? Qt.rect(1.5, 1, 16.5, 16.5) : iconProfile === "ripple" ? Qt.rect(3.25, 2, 13.5, 14) : Qt.rect(0, 0, 0, 0)

    GlyphIcon {
        verticalInkCentered: true
        anchors.centerIn: parent
        width: 16
        height: 16
        visible: !Icons.IconStyle.heavy && root.iconProfile !== "ripple"
        // Use the same shield in both known states, with an explicit off slash.
        text: root.unknown || root.iconProfile === "ripple" ? "?" : root.iconProfile === "waybar" ? Vpn.glyph({
            connected: true
        }) : Vpn.glyph(root.vpnState)
        color: root.color
    }
    CustomIcon {
        anchors.centerIn: parent
        width: 18
        height: 18
        visible: !Icons.IconStyle.heavy && root.iconProfile === "ripple" && root.unknown
        kind: "unknown"
        color: root.color
    }
    Shape {
        x: Math.round((root.width - width) / 2)
        y: Math.round((root.height - height) / 2)
        width: 20
        height: 18
        visible: !Icons.IconStyle.heavy && root.iconProfile === "ripple" && !root.unknown
        preferredRendererType: Shape.CurveRenderer
        layer.enabled: root.off
        layer.textureSize: Qt.size(80, 72)
        layer.effect: MultiEffect {
            autoPaddingEnabled: false
            maskEnabled: true
            maskInverted: true
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
            maskSource: slashHalo
        }
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: root.color
            fillRule: ShapePath.OddEvenFill
            PathSvg {
                // A 2px rim with a transparent interior, no connected checkmark.
                path: "M 10,2 L 16,4 V 8 C 16,11.5 13.5,14 10,16 C 6.5,14 4,11.5 4,8 V 4 Z M 10,4 L 6,5.5 V 8 C 6,10.5 7.5,12.5 10,14 C 12.5,12.5 14,10.5 14,8 V 5.5 Z"
            }
        }
    }
    Shape {
        id: slashHalo
        anchors.centerIn: parent
        width: 20
        height: 18
        visible: false
        layer.enabled: root.off && root.iconProfile === "ripple"
        layer.textureSize: Qt.size(80, 72)
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: "white"
            strokeWidth: 3.5
            capStyle: ShapePath.RoundCap
            fillColor: "transparent"
            PathSvg {
                path: "M 4,3 L 16,15"
            }
        }
    }
    Shape {
        objectName: "vpnOffSlash"
        x: Math.round((root.width - width) / 2)
        y: Math.round((root.height - height) / 2)
        width: 20
        height: 18
        visible: !Icons.IconStyle.heavy && root.off && (root.iconProfile === "waybar" || root.iconProfile === "ripple")
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: root.color
            strokeWidth: root.iconProfile === "ripple" ? 1.5 : 1.25
            capStyle: ShapePath.RoundCap
            fillColor: "transparent"
            PathSvg {
                path: root.iconProfile === "ripple" ? "M 4,3 L 16,15" : "M 3.5,2.5 L 16.5,15.5"
            }
        }
    }
    HeavyIcon {
        anchors.centerIn: parent
        visible: Icons.IconStyle.heavy
        kind: root.unknown ? "unknown" : root.off ? "tailscale-off" : "tailscale-connected"
        color: root.color
    }
}

pragma ComponentBehavior: Bound

import QtQuick
import "assets/icons" as Icons
import QtQuick.Shapes
import QtQuick.Effects
import "Battery.js" as Battery

Item {
    id: root
    property bool available: false
    property real percentage: 0
    property bool charging: false
    property bool holding: false
    property string iconProfile: "ripple"
    property real fontScale: 1
    property color color: "#e0e0e0"
    property color fillColor: color
    readonly property bool showPlug: available && holding && !charging
    readonly property bool ripple: iconProfile === "ripple"
    readonly property rect headerOpticalBounds: Icons.IconStyle.heavy || ripple ? Qt.rect((width - 26) / 2 + 2, (height - 18) / 2 + 3, 24, 12) : Qt.rect(0, 0, 0, 0)
    // Compact terminal bolt from the approved Android 16 preview (see STYLE.md).
    // Only the left shoulder overlaps the body; the halo shares this silhouette.
    readonly property string boltPath: "M 23.5,4.75 L 22.9,8 H 26 L 21.1,13.25 L 21.7,10 H 18.5 Z"
    // Purpose-drawn upright 5×9px plug: two prongs, solid body and short cable.
    readonly property string plugPath: "M 20,7 H 20.75 V 4.5 H 22 V 7 H 23 V 4.5 H 24.25 V 7 H 25 V 9 Q 25,11 23.125,11 V 13.5 H 21.875 V 11 Q 20,11 20,9 Z"
    readonly property bool showBadge: available && (charging || showPlug)
    readonly property string badgePath: showPlug ? plugPath : boltPath
    implicitWidth: 16
    implicitHeight: 16
    Accessible.ignored: true

    GlyphIcon {
        objectName: "batteryGlyph"
        verticalInkCentered: true
        anchors.fill: parent
        visible: !Icons.IconStyle.heavy && !root.ripple
        text: Battery.glyph(root.available, root.percentage, root.charging, root.holding)
        fontSize: 16 * root.fontScale
        fontFamily: "JetBrainsMono Nerd Font"
        color: root.color
    }

    Item {
        visible: !Icons.IconStyle.heavy && root.ripple
        width: 26
        height: 18
        x: (root.width - width) / 2
        y: (root.height - height) / 2
        scale: Math.min(1, root.width / 26, root.height / 18)

        Item {
            anchors.fill: parent
            layer.enabled: root.showBadge
            // Supersample the tiny mask for native and enlarged header artwork.
            layer.textureSize: Qt.size(width * 4, height * 4)
            layer.effect: MultiEffect {
                autoPaddingEnabled: false
                maskEnabled: true
                maskInverted: true
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
                maskSource: badgeHalo
            }
            Rectangle {
                objectName: "batteryOutline"
                x: 2
                y: 3
                width: 18
                height: 12
                radius: 1
                color: "transparent"
                border.color: root.color
                border.width: 1.5
            }
            Rectangle {
                x: 21
                y: 6
                width: 1.5
                height: 6
                visible: !root.showPlug
                color: root.color
            }
            Rectangle {
                objectName: "batteryFill"
                x: 5
                y: 6
                width: 12 * (Battery.fraction(root.percentage / 100) || 0)
                height: 6
                visible: root.available
                color: root.fillColor
            }
        }
        Shape {
            id: badgeHalo
            objectName: "batteryBadgeHalo"
            anchors.fill: parent
            visible: false
            layer.enabled: root.showBadge
            layer.textureSize: Qt.size(width * 4, height * 4)
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                // Subtract a 0.6px halo from the unchanged body and terminal.
                // This is alpha masking, never a panel-background-colored patch.
                strokeColor: "white"
                strokeWidth: 1.2
                joinStyle: ShapePath.RoundJoin
                fillColor: "white"
                PathSvg {
                    path: root.badgePath
                }
            }
        }
        Shape {
            objectName: "batteryCharging"
            anchors.fill: parent
            visible: root.available && root.charging
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: "transparent"
                strokeWidth: 0
                fillColor: root.color
                PathSvg {
                    path: root.boltPath
                }
            }
        }
        Shape {
            objectName: "batteryPlug"
            anchors.fill: parent
            visible: root.showPlug
            Accessible.ignored: true
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: "transparent"
                strokeWidth: 0
                fillColor: root.color
                PathSvg {
                    path: root.plugPath
                }
            }
        }
        Shape {
            objectName: "batteryUnknown"
            anchors.fill: parent
            visible: !root.available
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: root.color
                strokeWidth: 1
                capStyle: ShapePath.RoundCap
                fillColor: "transparent"
                PathSvg {
                    path: "M 9,7 C 9,5 13,5 13,7 C 13,8 11,8 11,9 M 11,11 L 11,11.1"
                }
            }
        }
    }
    HeavyIcon {
        x: (root.width - width) / 2
        y: (root.height - height) / 2
        visible: Icons.IconStyle.heavy
        scale: Math.min(1, root.width / 26, root.height / 18)
        kind: !root.available ? "battery-unknown" : root.charging ? "battery-charging" : root.showPlug ? "battery-hold" : "battery-level"
        level: Battery.fraction(root.percentage / 100) || 0
        color: root.color
        fillColor: root.fillColor
    }
}

pragma ComponentBehavior: Bound

import QtQuick
import "assets/icons" as Icons
import QtQuick.Effects
import QtQuick.Shapes

Item {
    id: root

    property var inhibited: null
    // Shared by bar and popup. Set to "slashed" to restore the crossed-out eye.
    property string inactiveStyle: "closed"
    property color color: "#e0e0e0"
    // Compatibility setting; status artwork always changes immediately.
    property bool animationsEnabled: true
    readonly property bool slashed: inhibited === false && inactiveStyle === "slashed"
    readonly property bool closed: inhibited === false && !slashed
    readonly property rect layoutBounds: Qt.rect((width - 18) / 2, (height - 18) / 2, 18, 18)
    readonly property rect headerOpticalBounds: Icons.IconStyle.heavy ? Qt.rect(0, 1, 18, 16) : Qt.rect(1, 1.5, 16, 14.5)

    implicitWidth: 18
    implicitHeight: 18

    Shape {
        anchors.centerIn: parent
        width: 18
        height: 18
        visible: !Icons.IconStyle.heavy && root.inhibited !== null && !root.closed
        preferredRendererType: Shape.CurveRenderer
        layer.enabled: root.slashed
        layer.textureSize: Qt.size(72, 72)

        ShapePath {
            strokeColor: "transparent"
            strokeWidth: 1.25
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            fillColor: root.color
            fillRule: ShapePath.OddEvenFill

            PathSvg {
                // Solid almond, transparent iris, solid pupil. Nested contours
                // keep the counter transparent on normal and inverse tiles.
                path: "M 1,9 Q 9,-2 17,9 Q 9,20 1,9 Z M 12,9 A 3,3 0 1,1 6,9 A 3,3 0 1,1 12,9 Z M 10.25,9 A 1.25,1.25 0 1,1 7.75,9 A 1.25,1.25 0 1,1 10.25,9 Z"
            }
        }

        layer.effect: MultiEffect {
            autoPaddingEnabled: false
            maskEnabled: true
            maskInverted: true
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
            maskSource: slashHalo
        }
    }

    Shape {
        id: slashHalo

        anchors.centerIn: parent
        width: 18
        height: 18
        visible: false
        layer.enabled: root.slashed
        layer.textureSize: Qt.size(72, 72)
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: "white"
            strokeWidth: 3.5
            capStyle: ShapePath.RoundCap
            fillColor: "transparent"

            PathSvg {
                path: "M 3,3 L 15,15"
            }
        }
    }

    Shape {
        anchors.centerIn: parent
        width: 18
        height: 18
        visible: !Icons.IconStyle.heavy && root.slashed
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: root.color
            strokeWidth: 1.5
            capStyle: ShapePath.RoundCap
            fillColor: "transparent"

            PathSvg {
                path: "M 3,3 L 15,15"
            }
        }
    }

    Shape {
        anchors.centerIn: parent
        width: 18
        height: 18
        visible: !Icons.IconStyle.heavy && root.closed
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: root.color
            strokeWidth: 2
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            fillColor: "transparent"

            PathSvg {
                // A lowered lid and three short lashes stay inside the native envelope.
                path: "M 2,7 Q 9,15 16,7 M 4.5,9.3 L 3,11.5 M 9,11 L 9,14 M 13.5,9.3 L 15,11.5"
            }
        }
    }
    Shape {
        anchors.centerIn: parent
        width: 18
        height: 18
        visible: !Icons.IconStyle.heavy && root.inhibited === null
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: root.color
            strokeWidth: 1.25
            capStyle: ShapePath.RoundCap
            fillColor: "transparent"
            PathSvg {
                path: "M 6.5,5 C 6.5,1.5 12,1.5 12,5 C 12,7 9,7 9,10 M 9,13.5 L 9,14"
            }
        }
    }
    HeavyIcon {
        anchors.centerIn: parent
        visible: Icons.IconStyle.heavy
        kind: root.inhibited === null ? "unknown" : root.inhibited ? "awake" : "idle"
        color: root.color
    }
}

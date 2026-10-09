pragma ComponentBehavior: Bound

import QtQuick
import "assets/icons" as Icons
import QtQuick.Shapes

Item {
    id: root
    property var dndEnabled: null
    property color color: "#e0e0e0"
    // Compatibility setting; status artwork always changes immediately.
    property bool animationsEnabled: true
    readonly property rect layoutBounds: Qt.rect((width - 18) / 2, (height - 18) / 2, 18, 18)
    readonly property rect headerOpticalBounds: Icons.IconStyle.heavy ? Qt.rect(1, 1, 16, 16) : Qt.rect(2, 1.5, 14, 14.5)
    implicitWidth: 18
    implicitHeight: 18
    Shape {
        anchors.centerIn: parent
        width: 18
        height: 18
        visible: !Icons.IconStyle.heavy && root.dndEnabled !== null
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: "transparent"
            fillColor: root.color
            PathSvg {
                // Symmetric circular crescent: outer radius 7, inner radius 6,
                // centers 3.5 apart, joined by tangent radius-0.65 round caps.
                // Rotated -45 degrees and normalized once to visible [2,16]
                // bounds. Reflection across x+y=18 exchanges identical horns.
                path: "M 5.328870,2.121758 A 7.594739,7.594739 0 1,0 15.878242,12.671130 A 0.705226,0.705226 0 0,0 15.000086,11.634309 A 6.509776,6.509776 0 0,1 6.365691,2.999914 A 0.705226,0.705226 0 0,0 5.328870,2.121758 Z"
            }
        }
    }
    Shape {
        anchors.centerIn: parent
        width: 18
        height: 18
        visible: !Icons.IconStyle.heavy && root.dndEnabled === null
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
        kind: root.dndEnabled === null ? "unknown" : "dnd"
        color: root.color
    }
}

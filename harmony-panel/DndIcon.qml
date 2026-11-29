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
    readonly property rect headerOpticalBounds: Icons.IconStyle.heavy ? Qt.rect(1, 1, 16, 16) : Qt.rect(2.75, 0.5, 12.75, 17)
    implicitWidth: 18
    implicitHeight: 18
    // "zzz": three sharp-edged Z's zig-zagging upward, each about 1.65x the
    // last and tilted, with a heavier stroke as they grow. Generated from
    // centers, sizes and tilts, then scaled to fill and center the 18px slot.
    Shape {
        anchors.centerIn: parent
        width: 18
        height: 18
        visible: !Icons.IconStyle.heavy && root.dndEnabled !== null
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: root.color
            strokeWidth: 1.265
            fillColor: "transparent"
            capStyle: ShapePath.SquareCap
            joinStyle: ShapePath.MiterJoin
            miterLimit: 2
            PathSvg {
                path: "M4.673 14.84 Q5.637 14.563 6.601 14.287 L5.226 16.768 Q6.19 16.491 7.154 16.215"
            }
        }
        ShapePath {
            strokeColor: root.color
            strokeWidth: 1.483
            fillColor: "transparent"
            capStyle: ShapePath.SquareCap
            joinStyle: ShapePath.MiterJoin
            miterLimit: 2
            PathSvg {
                path: "M11.131 9.295 Q12.772 9.526 14.412 9.757 L10.67 12.577 Q12.31 12.808 13.951 13.038"
            }
        }
        ShapePath {
            strokeColor: root.color
            strokeWidth: 1.744
            fillColor: "transparent"
            capStyle: ShapePath.SquareCap
            joinStyle: ShapePath.MiterJoin
            miterLimit: 2
            PathSvg {
                path: "M3.718 2.055 Q6.494 1.764 9.269 1.472 L4.302 7.606 Q7.077 7.314 9.852 7.023"
            }
        }
    }
    CustomIcon {
        anchors.centerIn: parent
        width: 18
        height: 18
        visible: !Icons.IconStyle.heavy && root.dndEnabled === null
        kind: "unknown"
        color: root.color
    }
    HeavyIcon {
        anchors.centerIn: parent
        visible: Icons.IconStyle.heavy
        kind: root.dndEnabled === null ? "unknown" : "dnd"
        color: root.color
    }
}

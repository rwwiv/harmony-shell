pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes

Item {
    id: root
    property color color: "#e0e0e0"
    implicitWidth: 20
    implicitHeight: 18
    readonly property rect layoutBounds: Qt.rect(2, 1, 16, 16)
    readonly property rect opticalBounds: Qt.rect(3, 2, 14, 14)
    readonly property rect headerOpticalBounds: opticalBounds
    // The dense linked contours need a smaller optical size than the more
    // open neighboring silhouettes; keep the layout envelope unchanged.
    Shape {
        anchors.centerIn: parent
        width: 20
        height: 18
        rotation: -45
        scale: 0.88
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: root.color
            PathSvg {
                path: "M 8,4 H 6 A 5,5 0 0 0 6,14 H 8 V 12 H 6 A 3,3 0 0 1 6,6 H 8 Z M 12,4 H 14 A 5,5 0 0 1 14,14 H 12 V 12 H 14 A 3,3 0 0 0 14,6 H 12 Z M 6,8 H 14 V 10 H 6 Z"
            }
        }
    }
}

import QtQuick
import "assets/icons" as Icons
import QtQuick.Shapes

Item {
    id: root
    property string mode: "balanced"
    property color color: "#e0e0e0"
    implicitWidth: 24
    implicitHeight: 24
    Accessible.ignored: true

    // Curve rendering stays sharp at header size and fractional display scales.
    Shape {
        visible: !Icons.IconStyle.heavy
        anchors.centerIn: parent
        width: 24
        height: 24
        scale: Math.min(root.width, root.height) / 24
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: root.color
            strokeWidth: 1.5
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg {
                path: root.mode === "power-saver" ? "M 5,18 C 1,8 11,5 20,3 C 21,13 16,21 5,18 M 3,21 L 15,9" : root.mode === "performance" ? "M 5,6 L 11,12 L 5,18 M 13,6 L 19,12 L 13,18" : ""
            }
        }
    }
    HeavyIcon {
        anchors.centerIn: parent
        visible: Icons.IconStyle.heavy
        scale: Math.min(root.width, root.height) / 24
        kind: root.mode
        color: root.color
    }
}

import QtQuick
import QtQuick.Shapes

// Dark style toggle art: Lucide sun (light) or moon (dark). Both paths are
// centered on (12, 12) in Lucide's 24px box, so swapping never shifts the
// icon. Controls uses the sun for brightness and the moon for Dark style.
Item {
    id: root
    // true: dark, false: light, null: unknown.
    property var dark: null
    property color color: "#e0e0e0"
    implicitWidth: 18
    implicitHeight: 18

    Shape {
        anchors.centerIn: parent
        width: 24
        height: 24
        // 24px Lucide art in the 18px slot the other toggle icons use.
        scale: root.width / 24
        visible: root.dark !== null
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: root.color
            // 1.5px at the 18px slot, like the other outline icons.
            strokeWidth: 2
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg {
                path: root.dark === true ? "M12 3a6 6 0 0 0 9 9 9 9 0 1 1-9-9Z" : "M12 8a4 4 0 1 0 0 8a4 4 0 1 0 0-8Z M12 2v2 M12 20v2 M4.93 4.93l1.41 1.41 M17.66 17.66l1.41 1.41 M2 12h2 M20 12h2 M6.34 17.66l-1.41 1.41 M19.07 4.93l-1.41 1.41"
            }
        }
    }
    CustomIcon {
        anchors.centerIn: parent
        width: 18
        height: 18
        visible: root.dark === null
        kind: "unknown"
        color: root.color
    }
}

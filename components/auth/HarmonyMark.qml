pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import "../assets/symbols/HarmonyOutlines.js" as Outlines

Item {
    id: root

    required property var style
    property bool missing: false
    property color color: style.foreground
    readonly property var outline: Outlines.mochiy
    readonly property real inkScale: Math.min(width / outline.width, height / outline.height)

    implicitWidth: missing ? fallback.implicitWidth : style.scaledMarkSize * outline.width / outline.height
    implicitHeight: style.scaledMarkSize
    Accessible.role: Accessible.StaticText
    Accessible.name: "Harmony"

    // The imported immutable Mochiy outline retains its existing OFL notices
    // alongside the artwork. No symbol font is loaded at runtime.
    Shape {
        visible: !root.missing
        x: (root.width - root.outline.width * root.inkScale) / 2
        y: (root.height - root.outline.height * root.inkScale) / 2
        width: root.outline.width
        height: root.outline.height
        scale: root.inkScale
        transformOrigin: Item.TopLeft

        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: root.color
            fillRule: ShapePath.WindingFill

            PathSvg {
                path: root.outline.path
            }
        }
    }

    Text {
        id: fallback
        anchors.centerIn: parent
        visible: root.missing
        text: "Harmony"
        font.family: root.style.fontFamily
        textFormat: Text.PlainText
        font.pixelSize: root.style.subjectSize
        color: root.style.secondary
        Accessible.ignored: true
    }
}

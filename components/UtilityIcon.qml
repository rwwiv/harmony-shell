import QtQuick
import "AudioIcons.js" as AudioIcons

Item {
    id: root
    property string profile: "ripple"
    property string kind: "down"
    property string fontFamily: AudioIcons.fontFamily(profile)
    property string text: AudioIcons.utility(kind, profile)
    property var fontAxes: AudioIcons.axes(profile)
    property color color: "#e0e0e0"
    readonly property bool custom: profile === "ripple"
    readonly property string resolvedFontFamily: custom ? "QML vector" : glyph.resolvedFontFamily
    implicitWidth: 16
    implicitHeight: 16
    Accessible.ignored: true

    GlyphIcon {
        id: glyph
        objectName: "utilityGlyph"
        anchors.fill: parent
        visible: !root.custom
        text: root.text
        fontFamily: root.fontFamily
        fontAxes: root.fontAxes
        color: root.color
    }
    CustomIcon {
        objectName: "utilityVector"
        anchors.fill: parent
        visible: root.custom
        kind: root.kind
        color: root.color
    }
}

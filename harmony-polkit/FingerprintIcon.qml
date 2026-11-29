import QtQuick
import QtQuick.Effects
import "../harmony-panel/components"

Item {
    id: root
    property color color: PopupStyle.foreground
    readonly property int status: artwork.status
    readonly property bool softwareRendering: GraphicsInfo.api === GraphicsInfo.Software
    implicitWidth: 112
    implicitHeight: 112
    Accessible.ignored: true

    Image {
        id: artwork
        anchors.fill: parent
        source: "assets/fingerprint-loop.png"
        sourceSize: Qt.size(Math.ceil(root.width * 4), Math.ceil(root.height * 4))
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
        visible: false
        onStatusChanged: if (status === Image.Error)
            console.warn("harmony-polkit: fingerprint artwork failed to load: " + source)
    }
    MultiEffect {
        anchors.fill: artwork
        source: artwork
        visible: artwork.status === Image.Ready && !root.softwareRendering
        autoPaddingEnabled: false
        colorization: 1
        colorizationColor: root.color
    }
    GlyphIcon {
        anchors.fill: parent
        visible: artwork.status === Image.Error || root.softwareRendering
        text: "\uDB80\uDE37"
        color: root.color
        verticalInkCentered: true
    }
}

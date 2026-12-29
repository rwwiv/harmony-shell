pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import "components" as Shared

Item {
    id: root
    default property alias glyph: ink.data
    property rect inkBox: Qt.rect(0, 0, width, height)
    property bool active: false
    property bool uncertain: false

    Item {
        id: ink
        objectName: "attentionInk"
        anchors.fill: parent
        layer.enabled: root.active
        layer.textureSize: Qt.size(width * 4, height * 4)
        layer.effect: MultiEffect {
            autoPaddingEnabled: false
            maskEnabled: true
            maskInverted: true
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
            maskSource: halo
        }
    }
    Item {
        id: halo
        objectName: "attentionHalo"
        anchors.fill: parent
        visible: false
        layer.enabled: root.active
        layer.textureSize: Qt.size(width * 4, height * 4)
        Rectangle {
            x: root.inkBox.x + root.inkBox.width - width / 2
            y: root.inkBox.y - height / 2
            width: 6.2
            height: width
            radius: width / 2
            color: "white"
        }
    }
    Rectangle {
        objectName: "attentionDot"
        x: root.inkBox.x + root.inkBox.width - width / 2
        y: root.inkBox.y - height / 2
        width: 5
        height: width
        radius: 2.5
        color: root.uncertain ? "transparent" : Shared.PopupStyle.attention
        border.width: root.uncertain ? 1.5 : 0
        border.color: Shared.PopupStyle.attention
        visible: root.active
        Accessible.ignored: true
    }
}

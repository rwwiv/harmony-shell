pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic as Controls

Controls.ItemDelegate {
    id: root
    required property var style
    property string label: ""
    property string detail: ""
    property bool selected: false
    property bool keyboardCurrent: false
    implicitWidth: style.px(240)
    implicitHeight: style.px(detail ? 56 : 40)
    padding: style.spaceRelated
    hoverEnabled: true
    focusPolicy: Qt.NoFocus
    Accessible.name: label + (detail ? ", " + detail : "")
    Accessible.checkable: true
    Accessible.checked: selected
    contentItem: RowLayout {
        spacing: root.style.spaceRelated
        ColumnLayout {
            spacing: root.style.px(2)
            Layout.fillWidth: true
            Text {
                text: root.label
                font.family: root.style.fontFamily
                textFormat: Text.PlainText
                font.pixelSize: root.style.contentSize
                color: root.style.foreground
                Layout.fillWidth: true
                elide: Text.ElideRight
            }
            Text {
                visible: root.detail !== ""
                text: root.detail
                font.family: root.style.fontFamily
                textFormat: Text.PlainText
                font.pixelSize: root.style.quietSize
                color: root.style.secondary
                Layout.fillWidth: true
                elide: Text.ElideRight
            }
        }
        AuthIcon {
            style: root.style
            kind: "check"
            color: root.style.foreground
            opacity: root.selected ? 1 : 0
        }
    }
    background: Rectangle {
        radius: root.style.corner
        color: root.down ? root.style.pressed : root.hovered ? root.style.hover : root.selected ? root.style.field : "transparent"
        border.width: root.keyboardCurrent ? root.style.focusWidth : 0
        border.color: root.style.focus
    }
}

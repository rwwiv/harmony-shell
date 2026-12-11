pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic as Controls

Controls.Slider {
    id: control
    required property var style
    signal dismissRequested
    Layout.fillWidth: true
    implicitHeight: style.px(40)
    snapMode: Controls.Slider.SnapAlways
    wheelEnabled: false
    padding: style.spaceRelated
    Keys.onEscapePressed: event => {
        dismissRequested();
        event.accepted = true;
    }
    background: Rectangle {
        x: control.leftPadding + thumb.width / 2
        y: control.topPadding + (control.availableHeight - height) / 2
        width: control.availableWidth - thumb.width
        implicitHeight: control.style.px(4)
        radius: control.style.px(2)
        color: control.style.field
        scale: control.mirrored ? -1 : 1
        Rectangle {
            width: control.position * parent.width
            height: parent.height
            radius: parent.radius
            color: control.style.secondary
        }
    }
    handle: Rectangle {
        id: thumb
        x: control.leftPadding + control.visualPosition * (control.availableWidth - width)
        y: control.topPadding + (control.availableHeight - height) / 2
        implicitWidth: control.style.px(14)
        implicitHeight: control.style.px(14)
        radius: control.style.px(7)
        color: control.style.foreground
        Rectangle {
            anchors.fill: parent
            anchors.margins: -control.style.px(3)
            color: "transparent"
            radius: parent.radius + control.style.px(3)
            border.width: control.style.focusWidth
            border.color: control.style.focus
            visible: control.visualFocus
        }
    }
}

pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic as Controls

Controls.Button {
    id: root
    required property var style
    property string iconName: ""
    property bool quiet: true
    property bool selected: false
    property color contentColor: style.foreground
    property color disabledContentColor: style.disabled
    property int labelAlignment: Text.AlignHCenter
    readonly property real labelCenterY: contentItem.y + buttonLabel.y + buttonLabel.height / 2
    readonly property real labelInkTop: contentItem.y + buttonLabel.y + buttonLabel.baselineOffset + labelMetrics.tightBoundingRect.y
    readonly property real labelInkBottom: labelInkTop + labelMetrics.tightBoundingRect.height
    implicitWidth: Math.max(style.px(32), implicitContentWidth + leftPadding + rightPadding)
    implicitHeight: style.px(32)
    leftPadding: style.spaceRelated
    rightPadding: style.spaceRelated
    topPadding: style.spaceAttached
    bottomPadding: style.spaceAttached
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    Accessible.name: text || iconName
    TextMetrics {
        id: labelMetrics
        font: buttonLabel.font
        text: buttonLabel.text
    }
    contentItem: RowLayout {
        spacing: root.style.spaceRelated
        AuthIcon {
            style: root.style
            visible: root.iconName !== ""
            kind: root.iconName
            color: root.enabled ? root.contentColor : root.disabledContentColor
            Layout.alignment: Qt.AlignVCenter
        }
        Text {
            id: buttonLabel
            visible: root.text !== ""
            text: root.text
            font.family: root.style.fontFamily
            textFormat: Text.PlainText
            color: root.enabled ? root.contentColor : root.disabledContentColor
            font.pixelSize: root.style.quietSize
            horizontalAlignment: root.labelAlignment
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            elide: Text.ElideRight
            clip: true
        }
    }
    background: Rectangle {
        radius: root.style.corner
        // Keep the hover hue at zero alpha so the fade never passes through black.
        color: root.down ? root.style.pressed : root.hovered ? root.style.hover : (!root.quiet || root.selected) ? root.style.field : Qt.rgba(root.style.hover.r, root.style.hover.g, root.style.hover.b, 0)
        Behavior on color {
            enabled: root.style.motionEnabled
            ColorAnimation {
                duration: root.style.hoverDuration
                easing.type: Easing.OutCubic
            }
        }
        Rectangle {
            anchors.fill: parent
            anchors.margins: -root.style.px(3)
            radius: parent.radius + root.style.px(3)
            color: "transparent"
            border.width: root.style.focusWidth
            border.color: root.style.focus
            visible: root.visualFocus && root.enabled
        }
    }
}

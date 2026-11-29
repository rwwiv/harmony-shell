import QtQuick
import QtQuick.Controls.Basic as Controls
import "PanelStyle.js" as Style

Controls.TabButton {
    id: root
    property string secondaryText: ""
    property real cornerScale: PopupStyle.cornerScale
    property bool animationsEnabled: true
    readonly property alias label: title
    implicitWidth: Math.max(Style.popupTabMinWidth, contentItem.implicitWidth + leftPadding + rightPadding)
    implicitHeight: Math.max(Style.popupCommandHeight, contentItem.implicitHeight + topPadding + bottomPadding)
    leftPadding: Style.popupCommandInset
    rightPadding: Style.popupCommandInset
    topPadding: Style.popupCommandVerticalInset
    bottomPadding: Style.popupCommandVerticalInset + Style.popupTabIndicatorHeight
    hoverEnabled: true
    font.pixelSize: Style.primarySize
    Accessible.role: Accessible.PageTab
    Accessible.name: text
    Accessible.description: secondaryText
    Accessible.selectable: true
    Accessible.selected: checked
    TapHandler {
        onPressedChanged: if (pressed && root.enabled)
            root.focusReason = Qt.MouseFocusReason
    }
    function activate(event) {
        event.accepted = true;
        if (!event.isAutoRepeat && enabled) {
            checked = true;
            clicked();
        }
    }
    Keys.onReturnPressed: event => activate(event)
    Keys.onEnterPressed: event => activate(event)
    PointerMotion {
        id: motion
        animationsEnabled: root.animationsEnabled
        interactive: root.enabled
        visualFocus: root.visualFocus
        hovered: root.hovered
        pressed: root.down
    }
    background: Rectangle {
        objectName: "tabBackground"
        radius: Style.popupInnerRadius * root.cornerScale
        color: !root.enabled ? "transparent" : root.visualFocus ? PopupStyle.buttonColor(true, root.down, true, root.hovered, Math.max(0.8, PopupStyle.buttonFillOpacity)) : motion.mix("transparent", PopupStyle.buttonHover, PopupStyle.buttonPressed)
        Rectangle {
            objectName: "tabSelection"
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: root.leftPadding
            anchors.rightMargin: root.rightPadding
            height: Style.popupTabIndicatorHeight
            radius: height / 2 * root.cornerScale
            visible: root.checked
            color: root.enabled ? PopupStyle.foreground : PopupStyle.disabledText
        }
    }
    contentItem: Item {
        implicitWidth: Math.max(title.implicitWidth, subtitle.visible ? subtitle.implicitWidth : 0)
        implicitHeight: title.implicitHeight + (subtitle.visible ? Style.popupTitleSubtitleGap + subtitle.implicitHeight : 0)
        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            spacing: Style.popupTitleSubtitleGap
            Text {
                id: title
                objectName: "tabLabel"
                width: parent.width
                text: root.text
                textFormat: Text.PlainText
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter
                font: root.font
                color: root.enabled ? PopupStyle.foreground : PopupStyle.disabledText
            }
            Text {
                id: subtitle
                objectName: "tabStatus"
                width: parent.width
                visible: text.length > 0
                text: root.secondaryText
                textFormat: Text.PlainText
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter
                font.family: root.font.family
                font.pixelSize: Style.secondarySize
                color: root.enabled ? PopupStyle.secondary : PopupStyle.disabledText
            }
        }
    }
}

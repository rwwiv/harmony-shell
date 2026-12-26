pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic as Controls
import "PanelStyle.js" as Style

// Content only. The host owns framing, focus restoration and action admission.
Column {
    id: root

    required property string question
    required property string confirmText
    property var adwaita: null
    property bool animationsEnabled: true
    property bool confirmEnabled: true
    property bool pending: false
    property bool guarded: false
    property real minimumButtonHeight: 44
    readonly property alias cancelButton: cancelAction
    signal cancelRequested(int reason)
    signal confirmRequested(int reason)

    spacing: Style.spaceGroup
    topPadding: Style.smallSpacing
    bottomPadding: topPadding
    Keys.onEscapePressed: root.cancelRequested(Qt.TabFocusReason)

    PopupFocusGroup {
        members: [cancelAction, confirmAction]
        axis: "horizontal"
        wrap: true
        onlyStop: true
        tabWalk: true
    }

    Controls.Label {
        objectName: "confirmationQuestion"
        width: parent.width
        text: root.question
        textFormat: Text.PlainText
        font.family: PopupStyle.fontFamily
        font.pixelSize: Style.popupTitleSize
        color: root.adwaita?.foreground ?? PopupStyle.foreground
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
    }

    Row {
        width: parent.width
        spacing: Style.innerInset
        readonly property real buttonHeight: Math.max(cancelAction.implicitHeight, confirmAction.implicitHeight)

        DecisionButton {
            id: cancelAction
            objectName: "confirmationCancel"
            text: qsTr("Cancel")
            width: Math.max(0, (parent.width - parent.spacing) / 2)
            height: parent.buttonHeight
            onClicked: if (!root.pending) root.cancelRequested(activationReason)
        }

        DecisionButton {
            id: confirmAction
            objectName: "confirmationConfirm"
            text: root.confirmText
            width: cancelAction.width
            height: parent.buttonHeight
            enabled: root.confirmEnabled
            destructive: true
            onClicked: if (enabled && !root.pending && !root.guarded) root.confirmRequested(activationReason)
        }
    }

    component DecisionButton: PopupCommand {
        id: button
        property bool destructive: false
        readonly property int activationReason: focusReason === Qt.MouseFocusReason ? Qt.MouseFocusReason : Qt.TabFocusReason
        readonly property color danger: adwaita?.destructive ?? PopupStyle.error
        adwaita: root.adwaita
        animationsEnabled: root.animationsEnabled
        activeFocusOnTab: true
        minimumTargetHeight: root.minimumButtonHeight
        paintRadius: Style.innerInset
        leftPadding: root.width < 232 ? Style.spaceRelated : Style.innerInset
        rightPadding: leftPadding
        pending: root.pending || destructive && root.guarded
        Keys.forwardTo: [root]
        onKeyboardActivated: focusReason = Qt.TabFocusReason
        label.color: !enabled ? adwaita?.disabled ?? PopupStyle.disabledText
            : destructive ? adwaita ? "#ffffff" : PopupStyle.palette.surface.color : textColor

        background: Rectangle {
            radius: button.adwaita ? Style.innerInset : button.paintRadius * button.cornerScale
            border.width: button.adwaita ? 0 : 1
            border.color: Qt.tint(color, PopupStyle.buttonEdge)
            color: {
                if (button.destructive && button.enabled) {
                    const hover = button.adwaita ? Qt.tint(button.danger, "#1affffff") : PopupStyle.emphasize(button.danger, 1.08);
                    const press = button.adwaita ? Qt.tint(button.danger, "#33000006") : PopupStyle.emphasize(button.danger, 1.16);
                    return button.visualFocus && !button.adwaita ? hover : button.pointerMotion.mix(button.danger, hover, press);
                }
                if (button.adwaita)
                    return button.adwaitaButtonFill;
                if (!button.enabled || button.pending || button.visualFocus)
                    return PopupStyle.buttonColor(button.enabled, button.down, button.visualFocus, button.hovered, 1);
                return button.pointerMotion.mix(PopupStyle.buttonColor(true, false, false, false, 1),
                    PopupStyle.buttonColor(true, false, false, true, 1), PopupStyle.buttonColor(true, true, false, false, 1));
            }
            PopupFocusRing {
                active: button.enabled && button.visualFocus
                targetRadius: parent.radius
                ringColor: button.adwaita?.focus ?? PopupStyle.focusRingColor
            }
        }
    }
}

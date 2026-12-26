pragma ComponentBehavior: Bound

import QtQuick
import "components"
import "components/PanelStyle.js" as Style

Item {
    id: root
    required property string question
    required property string confirmText
    property var adwaita: null
    property bool animationsEnabled: true
    property bool confirmEnabled: true
    property bool guarded: false
    signal canceled(int reason)
    signal confirmed(int reason)

    function focusCancel(reason) {
        controls.cancelButton.forceActiveFocus(reason);
    }

    // Consume the dismissing press and release rather than passing them through
    // to either action menu behind this monitor-wide input surface.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onClicked: root.canceled(Qt.MouseFocusReason)
    }
    PopupSurface {
        id: frame
        objectName: "sessionConfirmationFrame"
        adwaita: root.adwaita
        color: adwaita?.dialog ?? PopupStyle.sessionSurface
        anchors.centerIn: parent
        width: Math.min(Style.sessionConfirmationWidth, Math.max(0, parent.width - 2 * Style.popupShadowPadding))
        height: controls.implicitHeight + 2 * Style.innerInset
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }
        PopupConfirmation {
            id: controls
            width: Math.max(0, parent.width - 2 * Style.sessionOuterInset)
            anchors.centerIn: parent
            adwaita: root.adwaita
            animationsEnabled: root.animationsEnabled
            question: root.question
            confirmText: root.confirmText
            confirmEnabled: root.confirmEnabled
            guarded: root.guarded
            onCancelRequested: reason => root.canceled(reason)
            onConfirmRequested: reason => root.confirmed(reason)
        }
    }
}

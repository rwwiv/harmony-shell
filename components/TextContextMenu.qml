import QtQuick
import QtQuick.Controls.Basic as Controls
import "PanelStyle.js" as Style

// Item-only, like FloatingDropdown: no independent native window or focus grab.
Controls.Popup {
    id: root
    property bool animationsEnabled: true
    property var target: null
    property Item host: Controls.Overlay.overlay
    readonly property Item surface: visible ? background : null
    property point requestedPosition: Qt.point(0, 0)

    PopupHostReservation {
        popup: root
        host: root.host
        bounds: Qt.rect(root.x, root.y, root.width, root.height)
    }

    function openFor(label, position, popupHost) {
        target = label;
        host = popupHost;
        requestedPosition = label.mapToItem(host, position.x, position.y);
        open();
    }
    parent: host
    popupType: Controls.Popup.Item
    width: Math.min(160, host ? Math.max(0, host.width - Style.popupShadowPadding * 2) : 160)
    implicitHeight: actions.implicitHeight + 2 * Style.compactSpacing
    x: Math.max(Style.popupShadowPadding, Math.min(requestedPosition.x, (host ? host.width : width) - width - Style.popupShadowPadding))
    y: Math.max(Style.popupShadowPadding, Math.min(requestedPosition.y, (host ? host.height : height) - height - Style.popupShadowPadding))
    padding: 0
    verticalPadding: Style.compactSpacing
    focus: true
    modal: false
    dim: false
    closePolicy: Controls.Popup.CloseOnEscape | Controls.Popup.CloseOnPressOutside
    background: PopupSurface { color: PopupStyle.smallPopupSurface }
    onAboutToShow: {
        entrance.stop();
        opacity = animationsEnabled ? 0 : 1;
        if (animationsEnabled)
            entrance.start();
    }
    onAboutToHide: {
        entrance.stop();
        opacity = 1;
    }
    onAnimationsEnabledChanged: if (!animationsEnabled)
        entrance.complete()
    NumberAnimation {
        id: entrance
        target: root
        property: "opacity"
        to: 1
        duration: Style.popupMotionDuration
        easing.type: Easing.OutCubic
    }
    contentItem: Column {
        id: actions
        PopupActionRow {
            animationsEnabled: root.animationsEnabled
            objectName: "copyTextAction"
            cornerRadius: 0
            width: parent.width
            text: "Copy"
            enabled: root.target !== null && root.target.selectedText.length > 0
            onClicked: {
                root.target.copy();
                root.close();
            }
        }
        PopupActionRow {
            animationsEnabled: root.animationsEnabled
            objectName: "selectAllTextAction"
            cornerRadius: 0
            width: parent.width
            text: "Select all"
            enabled: root.target !== null && root.target.text.length > 0
            onClicked: {
                root.target.selectAll();
                root.close();
            }
        }
    }
    onClosed: {
        if (target && target.visible && target.enabled)
            target.forceActiveFocus(Qt.PopupFocusReason);
    }
}

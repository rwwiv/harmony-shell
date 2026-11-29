import QtQuick
import QtQuick.Controls.Basic as Controls
import QtQuick.Templates as Templates
import "PanelStyle.js" as Style

// Item-only popup: shares the parent's native window and its keyboard focus.
Controls.Popup {
    id: root
    required property Item trigger
    property Item host: Controls.Overlay.overlay
    property bool animationsEnabled: true
    // Directional choice reveals already animate paint through clipping.
    property bool entranceFadeEnabled: !((trigger as Templates.Control)?.visualFocus ?? false)
    property Item inputSurface: background
    readonly property Item surface: visible ? inputSurface : null
    property point triggerPosition: Qt.point(0, 0)
    readonly property real below: Math.max(0, (host ? host.height : 0) - triggerPosition.y - trigger.height - Style.smallSpacing - Style.popupShadowPadding)
    readonly property real above: Math.max(0, triggerPosition.y - Style.smallSpacing - Style.popupShadowPadding)
    readonly property bool flipped: below < implicitHeight && above > below
    readonly property real requestedX: Math.max(Style.popupShadowPadding, Math.min(triggerPosition.x, (host ? host.width : width) - width - Style.popupShadowPadding)) - triggerPosition.x
    readonly property real requestedY: flipped ? -height - Style.smallSpacing : trigger.height + Style.smallSpacing

    PopupHostReservation {
        popup: root
        host: root.host
        bounds: Qt.rect(root.triggerPosition.x + root.requestedX, root.triggerPosition.y + root.requestedY, root.width, root.height)
    }

    function updatePosition() {
        triggerPosition = trigger.mapToItem(host, 0, 0);
    }

    Connections {
        target: root.host
        function onWidthChanged() {
            root.updatePosition();
        }
        function onHeightChanged() {
            root.updatePosition();
        }
    }
    Connections {
        target: root.trigger
        function onXChanged() {
            root.updatePosition();
        }
        function onYChanged() {
            root.updatePosition();
        }
    }

    parent: trigger
    popupType: Controls.Popup.Item
    width: Math.min(trigger.width, host ? Math.max(0, host.width - Style.popupShadowPadding * 2) : trigger.width)
    height: Math.min(implicitHeight, flipped ? above : below)
    x: requestedX
    y: requestedY
    // Screen-space placement owns clamping; the native window is fitted later.
    margins: host && typeof host.registerPopup === "function" ? -1 : 0
    padding: 0
    verticalPadding: Style.compactSpacing
    focus: true
    modal: false
    dim: false
    closePolicy: Controls.Popup.CloseOnEscape | Controls.Popup.CloseOnPressOutsideParent
    background: PopupSurface { color: PopupStyle.smallPopupSurface }
    // Animate paint independently of Popup's focus/open lifecycle.
    onAboutToShow: {
        updatePosition();
        entrance.stop();
        opacity = animationsEnabled && entranceFadeEnabled ? 0 : 1;
        if (animationsEnabled && entranceFadeEnabled)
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
    onClosed: {
        if (trigger.visible && trigger.enabled)
            trigger.forceActiveFocus(Qt.PopupFocusReason);
    }
}

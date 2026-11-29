import QtQuick
import QtQuick.Controls.Basic as Controls
import QtQuick.Templates as Templates
import "PanelStyle.js" as Style

// Item-only tooltip. Never takes focus or returns it to its target.
Controls.Popup {
    id: root

    required property Item target
    property Item host: Controls.Overlay.overlay
    property Item anchorItem: target
    property Item clampItem: host
    property string text: ""
    property string descriptionPlainText: ""
    property string failurePlainText: ""
    // These opt-ins are scoped by the owning grid, never shared globally.
    property bool warm: false
    property bool immediate: false
    property alias descriptionLabel: descriptionLabel
    property alias failureLabel: failureLabel
    property bool textElided: false
    property bool hovered: (target as Templates.Control)?.hovered ?? false
    property bool pressed: (target as Templates.AbstractButton)?.down ?? false
    property bool keyboardFocus: (target as Templates.Control)?.visualFocus ?? false
    property bool quietFocus: false
    property bool suppressed: false
    property bool animationsEnabled: true
    property string placement: "above"
    property alias label: label
    readonly property string targetText: (target as Templates.AbstractButton)?.text ?? ""
    readonly property bool carriesText: targetText.length > 0
    readonly property bool eligible: text.length > 0 && (!carriesText || textElided)
    readonly property bool available: eligible && target.visible && target.enabled && !pressed && !suppressed
    property bool hoverReady: false
    property bool dismissed: false
    property rect anchorRect: Qt.rect(0, 0, 0, 0)
    property rect clampRect: Qt.rect(0, 0, 0, 0)
    readonly property real aboveY: anchorRect.y - height - Style.tooltipGap
    readonly property real belowY: anchorRect.y + anchorRect.height + Style.tooltipGap
    readonly property bool below: placement === "below" ? belowY + height <= host.height - Style.popupShadowPadding || aboveY < Style.popupShadowPadding : aboveY < Style.popupShadowPadding

    PopupHostReservation {
        popup: root
        host: root.host
        bounds: Qt.rect(root.x, root.y, root.width, root.height)
    }

    function updatePosition() {
        if (!host || !anchorItem || !clampItem)
            return;
        const anchor = anchorItem.mapToItem(host, 0, 0);
        const column = clampItem.mapToItem(host, 0, 0);
        anchorRect = Qt.rect(anchor.x, anchor.y, anchorItem.width, anchorItem.height);
        clampRect = Qt.rect(column.x, column.y, clampItem.width, clampItem.height);
    }

    onHoveredChanged: {
        hoverReady = false;
        dismissed = !hovered;
    }
    onPressedChanged: if (pressed) {
        dismissed = true;
        hoverReady = false;
    }
    onSuppressedChanged: if (suppressed)
        hoverReady = false
    onKeyboardFocusChanged: {
        if (!keyboardFocus) {
            dismissed = warm && hovered;
            hoverReady = false;
        } else if (!quietFocus) {
            dismissed = false;
            entrance.stop();
            opacity = 1;
        }
    }

    Connections {
        target: root.target
        function onActiveFocusChanged() {
            if (!root.target.activeFocus) {
                root.quietFocus = false;
                if (root.warm && root.hovered)
                    root.dismissed = true;
            }
        }
    }
    Connections {
        target: root.anchorItem
        function onXChanged() {
            root.updatePosition();
        }
        function onYChanged() {
            root.updatePosition();
        }
        function onWidthChanged() {
            root.updatePosition();
        }
        function onHeightChanged() {
            root.updatePosition();
        }
    }
    Connections {
        target: root.clampItem
        function onXChanged() {
            root.updatePosition();
        }
        function onYChanged() {
            root.updatePosition();
        }
        function onWidthChanged() {
            root.updatePosition();
        }
        function onHeightChanged() {
            root.updatePosition();
        }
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
    Timer {
        interval: Style.tooltipDelay
        running: root.available && root.hovered && !root.hoverReady && !root.dismissed
        onTriggered: root.hoverReady = true
    }

    parent: host
    popupType: Controls.Popup.Item
    visible: host !== null && available && (immediate || !dismissed && (hoverReady || hovered && warm || (keyboardFocus && !quietFocus)))
    width: Math.min(implicitWidth, 280, clampRect.width)
    x: Math.max(clampRect.x, Math.min(anchorRect.x + (anchorRect.width - width) / 2, clampRect.x + clampRect.width - width))
    y: below ? belowY : aboveY
    margins: 0
    horizontalPadding: Style.spaceRelated
    verticalPadding: Style.spaceAttached
    focus: false
    modal: false
    dim: false
    closePolicy: Controls.Popup.NoAutoClose
    background: PopupSurface {
        color: PopupStyle.smallPopupSurface
        radius: Style.popupInnerRadius * PopupStyle.cornerScale
    }
    contentItem: Item {
        implicitWidth: Math.max(label.implicitWidth, descriptionLabel.visible ? descriptionLabel.implicitWidth : 0, failureLabel.visible ? failureLabel.implicitWidth : 0)
        implicitHeight: lines.implicitHeight
        Column {
            id: lines
            width: parent.width
            Text {
                id: label
                objectName: "popupTooltipLabel"
                width: parent.width
                text: root.text
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                font.family: root.font.family
                font.pixelSize: Style.quietSize
                color: PopupStyle.foreground
            }
            Text {
                id: descriptionLabel
                width: parent.width
                visible: text.length > 0
                text: root.descriptionPlainText
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                font.family: root.font.family
                font.pixelSize: Style.quietSize
                color: PopupStyle.secondary
            }
            Text {
                id: failureLabel
                width: parent.width
                visible: text.length > 0
                text: root.failurePlainText
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                font.family: root.font.family
                font.pixelSize: Style.quietSize
                color: PopupStyle.error
            }
        }
    }
    Component.onCompleted: updatePosition()
    onAboutToShow: {
        updatePosition();
        entrance.stop();
        opacity = animationsEnabled && !warm && !immediate && !(keyboardFocus && !quietFocus) ? 0 : 1;
        if (opacity === 0)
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
        duration: Style.hoverMotionDuration
        easing.type: Easing.OutCubic
    }
}

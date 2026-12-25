import "PanelStyle.js" as Style
import QtQuick
import QtQuick.Controls.Basic as Controls

// Inherit the effective UI font through the standard Control API.
Controls.Button {
    id: root
    property var adwaita: null

    property bool disclosure: false
    property bool expanded: false
    property bool grouped: false
    property bool compact: false
    property bool circularHover: false
    property real cornerRadius: (tonal ? Style.popupButtonRadius : Style.popupInnerRadius) * PopupStyle.cornerScale
    property real borderWidth: !tonal || grouped ? 0 : 1
    // Resting treatment can be chosen independently of density.
    property bool tonal: !grouped && !compact
    readonly property bool nestedCommand: compact && tonal
    readonly property real paintInsetX: tonal || adwaita ? 0 : Math.min(0, Math.min(leftPadding, rightPadding) - Style.popupQuietFeedbackOutset)
    readonly property real paintInsetY: tonal ? 0 : Math.min(Style.popupQuietPaintInsetY, Math.max(0, Math.min(topPadding, bottomPadding) + Math.max(0, availableHeight - contentItem.implicitHeight) / 2 - 2))
    // Existing text-prefix selectors can reserve a stable check slot.
    property bool selectionIndicator: false
    property bool selectionIndicatorTrailing: false
    property bool selectionMarked: false
    property bool animationsEnabled: true
    // Lists may own keyboard focus while their rows remain outside the Tab chain.
    property bool keyboardHighlighted: false
    readonly property bool keyboardFocus: visualFocus || keyboardHighlighted
    property bool motionReady: false
    Component.onCompleted: Qt.callLater(() => {
        if (root)
            root.motionReady = true;
    })
    property real fillOpacity: PopupStyle.buttonFillOpacity
    property Component trailingComponent: null
    readonly property alias pointerMotion: rowPointerMotion
    property alias label: label
    readonly property color textColor: adwaita ? (enabled ? adwaita.foreground : adwaita.disabled) : !enabled ? PopupStyle.disabledText : tonal ? PopupStyle.foreground : keyboardFocus ? PopupStyle.quietHoverText : rowPointerMotion.mix(PopupStyle.foreground, PopupStyle.quietHoverText, PopupStyle.quietPressedText)

    implicitHeight: Math.max(tonal ? Style.popupButtonHeight : compact ? 24 : 36, contentItem.implicitHeight + topPadding + bottomPadding)
    implicitWidth: contentItem.implicitWidth + leftPadding + rightPadding
    padding: 0
    horizontalPadding: tonal ? Style.innerInset : 0
    verticalPadding: Style.smallSpacing
    flat: true
    hoverEnabled: true
    font.pixelSize: compact ? Style.secondarySize : Style.primarySize
    Accessible.name: text
    Accessible.checkable: disclosure || selectionIndicator
    Accessible.checked: selectionIndicator ? selectionMarked : disclosure && expanded
    Accessible.description: disclosure ? (expanded ? "Expanded" : "Collapsed") : ""

    TapHandler {
        // Pointer takeover must clear a keyboard cue even on an already-focused row.
        onPressedChanged: if (pressed && root.enabled)
            root.focusReason = Qt.MouseFocusReason
    }
    Keys.onReturnPressed: event => {
        event.accepted = true;
        if (!event.isAutoRepeat && enabled)
            clicked();
    }
    Keys.onEnterPressed: event => {
        event.accepted = true;
        if (!event.isAutoRepeat && enabled)
            clicked();
    }

    PointerMotion {
        id: rowPointerMotion
        animationsEnabled: root.animationsEnabled && root.motionReady
        interactive: root.enabled
        visualFocus: root.keyboardFocus
        hovered: root.hovered
        pressed: root.down
    }

    background: Rectangle {
        id: buttonBackground
        x: root.circularHover ? (root.width - width) / 2 : root.paintInsetX
        y: root.circularHover ? (root.height - height) / 2 : root.paintInsetY
        width: root.circularHover ? Math.min(root.width, root.height) : Math.max(0, root.width - 2 * root.paintInsetX)
        height: root.circularHover ? width : Math.max(0, root.height - 2 * root.paintInsetY)
        radius: root.circularHover ? width / 2 : root.cornerRadius
        border.width: root.enabled && root.keyboardFocus ? Math.max(1, root.borderWidth) : root.borderWidth
        border.color: root.enabled && root.keyboardFocus ? root.adwaita?.focus ?? PopupStyle.foreground : Qt.tint(buttonBackground.color, PopupStyle.buttonEdge)
        property color pointerFill: root.tonal ? rowPointerMotion.mix(PopupStyle.buttonColor(true, false, false, false, root.fillOpacity, root.nestedCommand), PopupStyle.buttonColor(true, false, false, true, root.fillOpacity, root.nestedCommand), PopupStyle.buttonColor(true, true, false, false, root.fillOpacity, root.nestedCommand)) : rowPointerMotion.mix("transparent", PopupStyle.hoverFill, PopupStyle.buttonPressed)
        // Quiet keyboard cues are immediate and subtler than the former hover fill.
        color: root.adwaita ? rowPointerMotion.mix("transparent", root.adwaita.hover, root.adwaita.pressed) : !root.enabled ? (root.tonal ? PopupStyle.buttonColor(false, false, false, false, root.fillOpacity) : "transparent") : root.keyboardFocus ? (root.tonal ? PopupStyle.buttonColor(true, root.down, true, root.hovered, Math.max(0.8, root.fillOpacity), root.nestedCommand) : PopupStyle.quietFocus) : pointerFill
    }

    contentItem: Item {
        implicitWidth: label.implicitWidth + (root.selectionIndicator ? 24 : 0) + (trailing.active ? trailing.width + Style.compactSpacing : 0)
        implicitHeight: Math.max(label.implicitHeight, trailing.height)

        Controls.Label {
            id: label

            x: root.selectionIndicator && !root.selectionIndicatorTrailing ? 24 : 0
            width: Math.max(0, parent.width - (root.selectionIndicator ? 24 : 0) - (trailing.active ? trailing.width + Style.compactSpacing : 0))
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            textFormat: Text.PlainText
            font: root.font
            color: root.textColor
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignLeft
        }

        Loader {
            id: trailing

            x: parent.width - width - (root.selectionIndicator && root.selectionIndicatorTrailing ? 24 : 0)
            anchors.verticalCenter: parent.verticalCenter
            active: root.trailingComponent !== null
            sourceComponent: root.trailingComponent
        }

        Controls.Label {
            id: selectionMark
            objectName: "selectionMark"
            visible: root.selectionIndicator
            width: 24
            x: root.selectionIndicatorTrailing ? parent.width - width : 0
            horizontalAlignment: Text.AlignHCenter
            anchors.verticalCenter: parent.verticalCenter
            text: root.adwaita ? "" : "✓"
            font: root.font
            color: root.textColor
            opacity: root.selectionMarked ? 1 : 0
            UtilityIcon {
                visible: !!root.adwaita
                anchors.centerIn: parent
                width: 16
                height: 16
                kind: "check"
                color: root.textColor
            }
            Behavior on opacity {
                enabled: root.motionReady && root.animationsEnabled && root.enabled
                onEnabledChanged: if (!enabled) {
                    selectionFade.complete();
                    selectionMark.opacity = Qt.binding(() => root.selectionMarked ? 1 : 0);
                }
                NumberAnimation {
                    id: selectionFade
                    duration: Style.stateMotionDuration
                    easing.type: Easing.OutCubic
                }
            }
        }
    }
}

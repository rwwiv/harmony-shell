import QtQuick
import QtQuick.Controls.Basic as Controls
import "PanelStyle.js" as Style

Controls.Button {
    id: root
    property real cornerScale: PopupStyle.cornerScale
    property real minimumTargetHeight: Style.popupCommandHeight
    property real paintVerticalInset: -1
    property real paintRadius: Style.popupInnerRadius
    property string secondaryText: ""
    property int horizontalAlignment: secondaryText.length ? Text.AlignLeft : Text.AlignHCenter
    property bool animationsEnabled: true
    property bool disclosure: false
    property bool expanded: false
    // Icon-only overflow commands opt in without changing flat mute controls.
    property bool circularHover: false
    property Component trailingComponent: null
    property alias label: label
    readonly property color textColor: !enabled ? PopupStyle.disabledText : !flat || checked ? PopupStyle.foreground : visualFocus ? PopupStyle.quietHoverText : pointerMotion.mix(PopupStyle.foreground, PopupStyle.quietHoverText, PopupStyle.quietPressedText)
    readonly property alias pointerMotion: pointerMotion
    // Navigation reserves divider space before the paint-only inset.
    property real backgroundTopInset: 0
    // Feedback owns breathing room; content padding must not move flat labels.
    readonly property real paintInsetX: flat ? Math.min(0, Math.min(leftPadding, rightPadding) - Style.popupQuietFeedbackOutset) : 0
    readonly property real paintInsetY: paintVerticalInset >= 0 ? paintVerticalInset : flat ? Math.min(Style.popupQuietPaintInsetY, Math.max(0, Math.min(topPadding, bottomPadding) - 2)) : 0
    signal keyboardActivated
    leftPadding: flat ? 0 : Style.popupCommandInset
    rightPadding: flat ? 0 : Style.popupCommandInset
    topPadding: Style.popupCommandVerticalInset
    bottomPadding: Style.popupCommandVerticalInset
    implicitWidth: 100
    implicitHeight: Math.max(minimumTargetHeight, contentItem.implicitHeight + topPadding + bottomPadding)
    hoverEnabled: true
    font.pixelSize: Style.primarySize
    Accessible.description: secondaryText
    Accessible.checkable: disclosure
    Accessible.checked: disclosure ? expanded : checked
    TapHandler {
        // A click on an already-focused button must still change input modality.
        // Passive grab observes the press without dispatching or delaying actions.
        onPressedChanged: if (pressed && root.enabled)
            root.focusReason = Qt.MouseFocusReason
    }
    Keys.onReturnPressed: event => {
        event.accepted = true;
        if (!event.isAutoRepeat && enabled) {
            keyboardActivated();
            clicked();
        }
    }
    Keys.onEnterPressed: event => {
        event.accepted = true;
        if (!event.isAutoRepeat && enabled) {
            keyboardActivated();
            clicked();
        }
    }
    PointerMotion {
        id: pointerMotion
        animationsEnabled: root.animationsEnabled
        interactive: root.enabled
        visualFocus: root.visualFocus || root.checked
        hovered: root.hovered
        pressed: root.down
    }
    background: QuietHighlight {
        objectName: "actionBackground"
        quietFeedback: root.flat && root.enabled && !root.checked && root.visualFocus
        blurClearance: Math.min(Math.abs(root.paintInsetX), root.paintInsetY)
        x: root.circularHover ? (root.width - width) / 2 : root.paintInsetX
        y: root.circularHover ? (root.height - height) / 2 : root.backgroundTopInset + root.paintInsetY
        width: root.circularHover ? Math.min(root.width, root.height) : Math.max(0, root.width - 2 * root.paintInsetX)
        height: root.circularHover ? width : Math.max(0, root.height - root.backgroundTopInset - 2 * root.paintInsetY)
        border.width: root.enabled && root.visualFocus ? 1 : 0
        border.color: PopupStyle.foreground
        radius: root.circularHover ? width / 2 : root.paintRadius * root.cornerScale
        color: root.flat && !root.enabled ? "transparent" : root.flat && !root.checked ? (root.visualFocus ? PopupStyle.quietFocus : pointerMotion.mix("transparent", PopupStyle.hoverFill, PopupStyle.buttonPressed)) : !root.enabled || root.visualFocus || root.checked ? PopupStyle.buttonColor(root.enabled, root.down, root.visualFocus || root.checked, root.hovered, root.visualFocus ? Math.max(0.8, PopupStyle.buttonFillOpacity) : PopupStyle.buttonFillOpacity) : pointerMotion.mix(PopupStyle.buttonFill, PopupStyle.buttonHover, PopupStyle.buttonPressed)
    }
    contentItem: Item {
        id: contents
        readonly property bool centeredGroup: trailing.active && root.horizontalAlignment === Text.AlignHCenter
        readonly property real trailingSpace: trailing.active ? centeredGroup ? trailing.width + Style.compactSpacing : Math.max(Style.popupTrailingActionWidth, trailing.width + Style.compactSpacing) : 0
        readonly property real textWidth: Math.max(0, width - trailingSpace)
        implicitWidth: textBlock.naturalWidth + trailingSpace
        implicitHeight: Math.max(textBlock.implicitHeight, trailing.height)
        Column {
            id: textBlock
            objectName: "actionTextBlock"
            anchors.verticalCenter: parent.verticalCenter
            readonly property real naturalWidth: Math.max(label.implicitWidth, secondaryLabel.visible ? secondaryLabel.implicitWidth : 0)
            width: contents.centeredGroup ? Math.min(naturalWidth, contents.textWidth) : contents.textWidth
            x: contents.centeredGroup ? (parent.width - width - contents.trailingSpace) / 2 : 0
            spacing: 3
            Text {
                id: label
                objectName: "actionLabel"
                width: parent.width
                text: root.text
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                horizontalAlignment: root.horizontalAlignment
                font: root.font
                color: root.textColor
            }
            Text {
                id: secondaryLabel
                width: parent.width
                visible: text.length > 0
                text: root.secondaryText
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                horizontalAlignment: root.horizontalAlignment
                font.family: root.font.family
                font.pixelSize: Style.secondarySize
                color: PopupStyle.secondary
            }
        }
        Loader {
            id: trailing
            objectName: "commandTrailing"
            x: contents.centeredGroup ? textBlock.x + textBlock.width + Style.compactSpacing : root.width - root.leftPadding - Style.popupTrailingActionWidth / 2 - width / 2
            anchors.verticalCenter: parent.verticalCenter
            active: root.trailingComponent !== null
            sourceComponent: root.trailingComponent
        }
    }
}

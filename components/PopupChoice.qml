pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "PanelStyle.js" as Style

Controls.ComboBox {
    id: root
    property real cornerScale: PopupStyle.cornerScale
    property Item popupHost: Controls.Overlay.overlay
    property bool animationsEnabled: true
    flat: false
    property int horizontalAlignment: Text.AlignLeft
    readonly property color textColor: !enabled ? PopupStyle.disabledText : !flat ? PopupStyle.foreground : visualFocus ? PopupStyle.quietHoverText : pointerMotion.mix(PopupStyle.foreground, PopupStyle.quietHoverText, PopupStyle.quietPressedText)
    readonly property real paintInsetX: flat ? Math.min(0, Math.min(leftPadding, rightPadding) - Style.popupQuietFeedbackOutset) : 0
    readonly property real paintInsetY: flat ? Math.min(Style.popupQuietPaintInsetY, Math.max(0, Math.min(topPadding, bottomPadding) - 2)) : 0
    readonly property Item dropdownSurface: choicePopup.surface
    implicitHeight: Math.max(Style.popupCommandHeight, contentItem.implicitHeight + topPadding + bottomPadding)
    implicitWidth: 160
    leftPadding: flat ? 0 : Style.popupCommandInset
    rightPadding: 36
    topPadding: Style.popupCommandVerticalInset
    bottomPadding: Style.popupCommandVerticalInset
    font.pixelSize: Style.primarySize
    hoverEnabled: true
    TapHandler {
        onPressedChanged: if (pressed && root.enabled && root.flat)
            root.focusReason = Qt.MouseFocusReason
    }
    PointerMotion {
        id: pointerMotion
        animationsEnabled: root.animationsEnabled
        interactive: root.enabled
        visualFocus: root.visualFocus
        hovered: root.hovered
        pressed: root.down
    }
    contentItem: Text {
        text: root.displayText
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        verticalAlignment: Text.AlignVCenter
        horizontalAlignment: root.horizontalAlignment
        color: root.textColor
        font: root.font
    }
    background: QuietHighlight {
        quietFeedback: root.flat && root.enabled && root.visualFocus
        blurClearance: Math.min(Math.abs(root.paintInsetX), root.paintInsetY)
        x: root.paintInsetX
        y: root.paintInsetY
        width: Math.max(0, root.width - 2 * root.paintInsetX)
        height: Math.max(0, root.height - 2 * root.paintInsetY)
        radius: Style.popupInnerRadius * root.cornerScale
        border.width: root.enabled && root.visualFocus ? 1 : 0
        border.color: PopupStyle.foreground
        color: root.flat ? (!root.enabled ? "transparent" : root.visualFocus ? PopupStyle.quietFocus : pointerMotion.mix("transparent", PopupStyle.hoverFill, PopupStyle.buttonPressed)) : PopupStyle.buttonColor(root.enabled, root.down, root.visualFocus, root.hovered, root.visualFocus ? Math.max(0.8, PopupStyle.buttonFillOpacity) : PopupStyle.buttonFillOpacity)
    }
    indicator: Text {
        x: root.width - width - root.leftPadding
        anchors.verticalCenter: parent.verticalCenter
        text: "⌄"
        color: root.textColor
    }
    delegate: PopupChoiceRow {
        id: option
        required property int index
        required property var modelData
        width: options.width
        animationsEnabled: root.animationsEnabled
        cornerScale: root.cornerScale
        font: root.font
        text: root.textRole ? modelData[root.textRole] : modelData
        selectionMarked: root.currentIndex === index
        keyboardHighlighted: options.keyboardMode && root.highlightedIndex === index
        // ComboBox connects AbstractButton delegates itself: no second click handler.
    }
    Keys.onPressed: event => {
        if (root.popup.visible)
            options.keyboardMode = true;
        event.accepted = false;
    }
    popup: ChoiceDropdown {
        id: choicePopup
        trigger: root
        // ComboBox owns native navigation and activation, unlike button-led menus.
        focus: false
        host: root.popupHost
        animationsEnabled: root.animationsEnabled
        cornerScale: root.cornerScale
        onOpened: options.keyboardMode = root.visualFocus
        list: PopupChoiceList {
            id: options
            choiceCount: root.count
            model: root.popup.visible ? root.delegateModel : null
            currentIndex: root.highlightedIndex
        }
    }
}

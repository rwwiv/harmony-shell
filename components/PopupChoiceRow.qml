import QtQuick
import "PanelStyle.js" as Style

// Keep an AbstractButton delegate so ComboBox can own native activation.
PopupActionRow {
    id: root
    property real cornerScale: PopupStyle.cornerScale
    height: Style.popupChoiceRowHeight
    grouped: true
    horizontalPadding: Style.innerInset
    focusPolicy: Qt.NoFocus
    cornerRadius: adwaita?.controlRadius ?? 0
    label.wrapMode: Text.NoWrap
    label.elide: Text.ElideRight
    selectionIndicator: true
    selectionIndicatorTrailing: true
    Accessible.checkable: true
    Accessible.checked: selectionMarked
    label.color: !enabled ? adwaita?.disabled ?? PopupStyle.disabledText : adwaita?.foreground ?? PopupStyle.foreground
    background: Rectangle {
        border.width: 0
        radius: root.cornerRadius
        color: !root.enabled ? "transparent" : root.adwaita ? root.pointerMotion.mix(root.keyboardFocus ? root.adwaita.hover : "transparent", root.adwaita.hover, root.adwaita.pressed) : root.selectionMarked ? PopupStyle.selectedFill : root.keyboardFocus ? PopupStyle.buttonFocus : root.pointerMotion.mix("transparent", PopupStyle.hoverFill, PopupStyle.buttonPressed)
        // Focus on the selected row remains visible without changing selection.
        PopupFocusRing {
            active: root.enabled && root.keyboardFocus
            inset: true
            targetRadius: root.cornerRadius
            ringColor: root.adwaita?.focus ?? PopupStyle.focusRingColor
        }
    }
}

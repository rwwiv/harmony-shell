import QtQuick
import "components"
import "components/PanelStyle.js" as Style

PopupActionRow {
    id: root

    required property var interaction
    property int candidateIndex: -1
    readonly property bool activeCue: candidateIndex >= 0 ? interaction.activeCandidate === candidateIndex : !interaction.actionDropdown.visible && (interaction.pointerActive ? hovered : activeFocus)

    TapHandler {
        onPressedChanged: {
            if (pressed)
                root.interaction.usePointer(root.candidateIndex);
        }
    }

    background: Rectangle {
        radius: root.cornerRadius
        border.width: root.grouped ? 0 : 1
        border.color: Qt.tint(color, Style.buttonEdge)
        color: !root.enabled || !root.interaction.pointerActive ? (root.grouped && !root.activeCue && !root.down ? "transparent" : PopupStyle.buttonColor(root.enabled, root.down, root.activeCue, false, root.fillOpacity)) : pointer.mix(root.grouped ? "transparent" : PopupStyle.buttonColor(true, false, false, false, root.fillOpacity), PopupStyle.buttonColor(true, false, true, false, root.fillOpacity), PopupStyle.buttonColor(true, true, false, false, root.fillOpacity))
        PointerMotion {
            id: pointer
            animationsEnabled: root.animationsEnabled && root.motionReady
            interactive: root.enabled
            visualFocus: !root.interaction.pointerActive
            hovered: root.activeCue
            pressed: root.down
        }
    }
}

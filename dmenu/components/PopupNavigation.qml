pragma ComponentBehavior: Bound
import QtQuick
import "PanelStyle.js" as Style

PopupCommand {
    id: root
    property bool separator: true
    readonly property real separatorSpace: separator ? 2 * Style.smallSpacing + 1 : 0
    flat: true
    horizontalAlignment: Text.AlignLeft
    topPadding: Style.popupCommandVerticalInset + separatorSpace
    implicitHeight: separatorSpace + Math.max(Style.popupCommandHeight, contentItem.implicitHeight + Style.popupCommandVerticalInset + bottomPadding)
    backgroundTopInset: separatorSpace
    Rectangle {
        objectName: "navigationSeparator"
        visible: root.separator
        x: Style.popupCommandInset
        y: Style.smallSpacing
        width: Math.max(0, root.width - 2 * Style.popupCommandInset)
        height: 1
        color: PopupStyle.popupEdge
    }
    trailingComponent: Text {
        objectName: "navigationChevron"
        text: "›"
        font: root.font
        color: root.textColor
    }
}

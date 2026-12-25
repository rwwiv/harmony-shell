import QtQuick
import "PanelStyle.js" as Style

Rectangle {
    id: root
    property real targetRadius: 0
    property bool inset: false
    property color ringColor: PopupStyle.focusRingColor
    readonly property var focusTarget: parent
    property bool active: focusTarget && focusTarget.visualFocus === true
    readonly property real extent: inset ? -Style.focusRingInset : Style.focusRingOffset + Style.focusRingWidth
    objectName: "popupFocusRing"
    x: -extent
    y: -extent
    width: parent ? Math.max(0, parent.width + 2 * extent) : 0
    height: parent ? Math.max(0, parent.height + 2 * extent) : 0
    radius: Math.max(0, targetRadius + extent)
    color: "transparent"
    border.width: Style.focusRingWidth
    border.color: ringColor
    visible: active
}

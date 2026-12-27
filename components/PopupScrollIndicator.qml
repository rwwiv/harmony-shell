import QtQuick
import QtQuick.Controls.Basic as Controls
import "PanelStyle.js" as Style
import "motion" as Motion

Controls.ScrollBar {
    id: root
    required property Flickable view
    property bool animationsEnabled: Motion.MotionPreference.animationsEnabled
    property var adwaita: null
    property color thumbColor: adwaita ? adwaita.ink(pressed ? 0.70 : hovered ? 0.40 : 0.20)
        : pressed ? PopupStyle.foreground : PopupStyle.secondary
    property real thumbRadius: adwaita ? (width - leftPadding - rightPadding) / 2 : Style.radius
    readonly property real start: view.originY - view.topMargin
    readonly property real end: view.originY + view.contentHeight + view.bottomMargin - view.height
    readonly property bool shown: enabled && view.visible && view.height > 0
        && end - start > 0.5 && view.contentY > start + 0.5
    parent: view.parent
    anchors.top: view.top
    anchors.bottom: view.bottom
    x: view.x + view.width - width
    implicitWidth: Style.scrollBarWidth
    padding: 2
    minimumSize: 0.1
    hoverEnabled: true
    policy: Controls.ScrollBar.AsNeeded
    visible: shown

    contentItem: Item {
        id: thumb
        implicitWidth: 4
        implicitHeight: 40
        property real paintedHeight: height
        readonly property real scrollFraction: root.visualSize < 1
            ? Math.max(0, Math.min(1, root.visualPosition / (1 - root.visualSize))) : 0

        Behavior on paintedHeight {
            enabled: root.visible && root.animationsEnabled && !root.pressed
            onEnabledChanged: if (!enabled)
                resize.complete()
            NumberAnimation {
                id: resize
                duration: Style.hoverMotionDuration
                easing.type: Easing.OutCubic
            }
        }

        Rectangle {
            width: thumb.width
            height: Math.min(root.availableHeight, thumb.paintedHeight)
            // Keep the animated paint at the same relative point on its track.
            y: (thumb.height - height) * thumb.scrollFraction
            radius: root.thumbRadius
            border.width: Style.borderWidth
            color: root.thumbColor
        }
    }
}

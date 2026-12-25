pragma ComponentBehavior: Bound
import QtQuick
import "components"
import "components/PanelStyle.js" as Style

Item {
    id: root
    property var adwaita: null
    property string sourceKey: ""
    property string sourceName: ""
    property var slots: []
    property real sizeBoost: 1
    property real frameClearance: 0
    property real swipeRunway: 0
    property real headingOffset: 0
    property Item popupHost: root
    property bool animationsEnabled: true
    property bool entering: false
    property bool clearArmed: false
    readonly property real clearReveal: clear.reveal
    readonly property bool clearGuarded: clear.guarded
    property real headingOpacity: 1
    readonly property var firstCard: slots[0]?.card || null
    readonly property bool hasStack: slots.length > 1
    property bool expanded: false
    property real reveal: 0
    readonly property bool animating: motion.running
    readonly property bool hovered: hover.hovered || stackMouse.containsMouse
    readonly property bool pressing: toggle.down || clear.down || stackMouse.pressed
    readonly property real firstHeight: slots[0]?.height || 0
    readonly property real entrySpacing: adwaita ? 0 : Style.spaceRelated * sizeBoost
    readonly property real fullHeight: Math.max(0, slots.reduce((sum, slot) => sum + slot.height + entrySpacing, -entrySpacing))
    readonly property real contentTop: hasStack ? toggle.height : 0
    readonly property real contentBottom: contentTop + firstHeight + (fullHeight - firstHeight) * reveal
    readonly property int stackedCount: adwaita ? 0 : Math.min(2, Math.max(0, slots.length - 1))
    readonly property real stackStep: 10 * sizeBoost
    readonly property real stackDepth: stackedCount * stackStep * (1 - reveal)
    readonly property alias body: body
    readonly property alias toggleControl: toggle
    readonly property alias clearControl: clear
    readonly property alias stackControl: stackMouse
    signal toggled
    signal clearRequested
    signal clearCancelled
    signal focused(Item control)
    signal geometryChanged
    height: contentBottom + stackDepth
    onHeightChanged: geometryChanged()
    onAnimationsEnabledChanged: if (!animationsEnabled) {
        motion.stop();
        reveal = expanded ? 1 : 0;
    }

    function setExpanded(value) {
        expanded = value;
        motion.stop();
        if (animationsEnabled && hasStack) {
            motion.from = reveal;
            motion.to = value ? 1 : 0;
            motion.start();
        } else {
            reveal = value ? 1 : 0;
        }
    }
    NumberAnimation {
        id: motion
        target: root
        property: "reveal"
        duration: Style.disclosureMotionDuration
        easing.type: Easing.InOutCubic
    }
    HoverHandler {
        id: hover
    }
    PopupDetailCommand {
        id: toggle
        adwaita: root.adwaita
        objectName: "notificationSourceToggle"
        z: 1
        x: root.headingOffset
        width: Math.max(0, root.width - clear.width - Style.spaceRelated)
        visible: root.hasStack
        opacity: root.headingOpacity
        text: root.sourceName + " · " + root.slots.length
        horizontalAlignment: Text.AlignLeft
        flat: true
        disclosure: true
        expanded: root.expanded
        font.pixelSize: Style.quietSize
        label.elide: Text.ElideMiddle
        label.wrapMode: Text.NoWrap
        animationsEnabled: root.animationsEnabled
        Accessible.name: (expanded ? qsTr("Collapse notifications from %1") : qsTr("Expand notifications from %1")).arg(root.sourceName)
        Accessible.description: qsTr("%1 notifications").arg(root.slots.length)
        onClicked: root.toggled()
        onActiveFocusChanged: if (activeFocus)
            root.focused(toggle)
        trailingComponent: UtilityIcon {
            objectName: "notificationSourceChevron"
            kind: root.expanded ? "up" : "down"
            color: toggle.textColor
        }
    }
    NotificationClearButton {
        id: clear
        adwaita: root.adwaita
        objectName: "notificationSourceClear"
        z: 1
        x: root.width - width + root.headingOffset
        y: (toggle.height - height) / 2
        visible: root.hasStack && !root.animating
        enabled: visible
        opacity: root.headingOpacity
        kind: "dismiss"
        armed: root.clearArmed
        iconOnly: true
        restText: "×"
        restPainted: false
        artworkNamePrefix: "notificationSource"
        name: (root.clearArmed ? qsTr("Close notifications from %1?") : qsTr("Clear notifications from %1")).arg(root.sourceName)
        tooltipHost: root.popupHost
        animationsEnabled: root.animationsEnabled
        onTriggered: root.clearRequested()
        onActiveFocusChanged: {
            if (activeFocus)
                root.focused(clear);
        }
    }
    Repeater {
        model: root.stackedCount
        NotificationStackLayer {
            required property int index
            objectName: "notificationSourceLayer"
            z: -index
            x: (index + 1) * 6 * root.sizeBoost
            readonly property real frontShift: root.reveal === 0 ? root.firstCard?.paintedItem.x || 0 : 0
            readonly property real frontOffsetY: root.reveal === 0 ? root.firstCard?.frameOffset.y || 0 : 0
            readonly property real frontBottom: root.contentBottom + frontOffsetY
            readonly property real step: root.stackStep * (1 - root.reveal)
            y: frontBottom - height + (index + 1) * step
            width: Math.max(0, root.width - 2 * x)
            height: 44 * root.sizeBoost
            radius: root.firstCard?.frameRadius ?? 0
            color: Qt.darker(PopupStyle.osdSurface, 1 + (index + 1) * 0.08)
            edge: PopupStyle.osdEdge
            opacity: root.headingOpacity
            visible: root.reveal < 1
            covers: [
                {
                    x: frontShift - x,
                    y: root.contentTop + frontOffsetY - y,
                    width: root.width,
                    height: frontBottom - root.contentTop - frontOffsetY,
                    radius: radius
                }
            ].concat(index > 0 ? [
                {
                    x: 6 * root.sizeBoost - x,
                    y: -step,
                    width: root.width - 12 * root.sizeBoost,
                    height: height,
                    radius: radius
                }
            ] : [])
        }
    }
    MouseArea {
        id: stackMouse
        objectName: "notificationSourceStack"
        y: root.contentTop
        width: root.width
        height: root.firstHeight + root.stackDepth
        enabled: !root.expanded && !root.animating && root.hasStack
        acceptedButtons: Qt.LeftButton
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled()
    }
    Item {
        id: body
        x: -root.frameClearance
        y: root.contentTop - root.frameClearance
        width: root.width + 2 * root.frameClearance + root.swipeRunway
        height: root.contentBottom - root.contentTop + 2 * root.frameClearance
        clip: !root.expanded || root.animating
    }
}

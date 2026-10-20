pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import "components"
import "components/PanelStyle.js" as Style

Item {
    id: root
    property string sourceKey: ""
    property string sourceName: ""
    property var slots: []
    property real sizeBoost: 1
    property real frameClearance: 0
    property bool animationsEnabled: true
    property bool entering: false
    property real headingOpacity: 1
    readonly property var firstCard: slots[0]?.card || null
    property bool expanded: false
    property real reveal: 0
    readonly property bool animating: motion.running
    readonly property bool hovered: headerHover.hovered || stackMouse.containsMouse
    readonly property bool pressing: toggle.down || clear.down || stackMouse.pressed
    readonly property real firstHeight: slots[0]?.height || 0
    readonly property real fullHeight: Math.max(0, slots.reduce((sum, slot) => sum + slot.height + 8 * sizeBoost, -8 * sizeBoost))
    readonly property real headerHeight: Math.max(toggle.height, clear.height) + 4 * sizeBoost
    readonly property int stackedCount: Math.min(2, Math.max(0, slots.length - 1))
    readonly property real stackStep: 10 * sizeBoost
    readonly property real stackDepth: stackedCount * stackStep * (1 - reveal)
    readonly property alias body: body
    readonly property alias toggleControl: toggle
    readonly property alias clearControl: clear
    readonly property alias stackControl: stackMouse
    signal toggled
    signal clearRequested
    signal focused
    signal geometryChanged
    height: headerHeight + firstHeight + (fullHeight - firstHeight) * reveal + stackDepth
    onHeightChanged: geometryChanged()
    onAnimationsEnabledChanged: if (!animationsEnabled) {
        motion.stop();
        reveal = expanded ? 1 : 0;
    }

    function setExpanded(value) {
        expanded = value;
        motion.stop();
        if (animationsEnabled && slots.length > 1) {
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
    Item {
        objectName: "notificationSourceHeading"
        x: root.firstCard?.paintedItem.x || 0
        y: root.firstCard?.frameOffset.y || 0
        z: 1
        width: parent.width
        height: root.headerHeight
        opacity: root.headingOpacity
        HoverHandler {
            id: headerHover
        }
        PopupDetailCommand {
            id: toggle
            objectName: "notificationSourceToggle"
            x: 12 * root.sizeBoost - Style.spaceRelated
            width: Math.min(implicitWidth, Math.max(0, clear.x - x - 8 * root.sizeBoost))
            text: root.sourceName + "  " + root.slots.length
            leftPadding: 18 + Style.spaceRelated
            rightPadding: Style.popupQuietFeedbackOutset
            horizontalAlignment: Text.AlignLeft
            flat: true
            disclosure: true
            expanded: root.expanded
            font.pixelSize: Style.quietSize
            font.weight: Style.groupHeadingWeight
            label.wrapMode: Text.NoWrap
            label.elide: Text.ElideRight
            animationsEnabled: root.animationsEnabled
            Accessible.name: root.sourceName + ", " + root.slots.length + " notifications"
            onClicked: root.toggled()
            onActiveFocusChanged: if (activeFocus)
                root.focused()
            Shape {
                id: sourceChevron
                objectName: "notificationSourceChevron"
                x: Style.spaceRelated
                y: (toggle.height - height) / 2
                width: 12
                height: 12
                rotation: 90 * root.reveal
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: toggle.textColor
                    strokeWidth: 1.5
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    PathSvg {
                        path: "M4 2 L8 6 L4 10"
                    }
                }
            }
        }
        PopupDetailCommand {
            id: clear
            objectName: "notificationSourceClear"
            x: parent.width - width - 12 * root.sizeBoost
            text: qsTr("Clear")
            flat: true
            font.pixelSize: Style.quietSize
            animationsEnabled: root.animationsEnabled
            Accessible.name: qsTr("Clear notifications from %1").arg(root.sourceName)
            onClicked: root.clearRequested()
            onActiveFocusChanged: if (activeFocus)
                root.focused()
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
            readonly property real frontBottom: root.headerHeight + root.firstHeight + (root.fullHeight - root.firstHeight) * root.reveal + frontOffsetY
            readonly property real step: root.stackStep * (1 - root.reveal)
            y: frontBottom - height + (index + 1) * step
            width: Math.max(0, root.width - 2 * x)
            height: 44 * root.sizeBoost
            radius: 22 * root.sizeBoost
            color: Qt.darker(PopupStyle.osdSurface, 1 + (index + 1) * 0.08)
            edge: PopupStyle.translucent(PopupStyle.foreground, 0.24)
            opacity: root.headingOpacity
            visible: root.reveal < 1
            covers: [
                {
                    x: frontShift - x,
                    y: frontOffsetY - y,
                    width: root.width,
                    height: frontBottom - frontOffsetY,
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
        y: root.headerHeight
        width: root.width
        height: root.firstHeight + root.stackDepth
        enabled: !root.expanded && !root.animating && root.slots.length > 1
        acceptedButtons: Qt.LeftButton
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled()
    }
    Item {
        id: body
        x: -root.frameClearance
        y: -root.frameClearance
        width: root.width + 2 * root.frameClearance
        height: root.headerHeight + root.firstHeight + (root.fullHeight - root.firstHeight) * root.reveal + 2 * root.frameClearance
        clip: !root.expanded || root.animating
    }
}

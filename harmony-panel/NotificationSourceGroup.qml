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
    property bool expanded: false
    property real reveal: 0
    readonly property bool animating: motion.running
    readonly property bool hovered: headerHover.hovered
    readonly property bool pressing: toggle.down || clear.down
    readonly property real firstHeight: slots[0]?.height || 0
    readonly property real fullHeight: Math.max(0, slots.reduce((sum, slot) => sum + slot.height + 8 * sizeBoost, -8 * sizeBoost))
    readonly property real headerHeight: Math.max(toggle.height, clear.height) + 4 * sizeBoost
    readonly property real stackDepth: slots.length > 1 ? 12 * sizeBoost * (1 - reveal) : 0
    readonly property alias body: body
    readonly property alias toggleControl: toggle
    readonly property alias clearControl: clear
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
        width: parent.width
        height: root.headerHeight
        opacity: root.headingOpacity
        HoverHandler {
            id: headerHover
        }
        PopupDetailCommand {
            id: toggle
            objectName: "notificationSourceToggle"
            x: 12 * root.sizeBoost
            width: Math.max(0, clear.x - x - 8 * root.sizeBoost)
            text: root.sourceName + "  " + root.slots.length
            leftPadding: 18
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
                x: 0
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
        model: root.slots.length > 1 ? Math.min(2, root.slots.length - 1) : 0
        Rectangle {
            required property int index
            x: (index + 1) * 6 * root.sizeBoost
            y: root.headerHeight + root.firstHeight - height + (index + 1) * 6 * root.sizeBoost
            width: Math.max(0, root.width - 2 * x)
            height: 44 * root.sizeBoost
            radius: 22 * root.sizeBoost
            color: PopupStyle.osdSurface
            border.width: Style.osdBorderWidth
            border.color: PopupStyle.osdEdge
            opacity: (1 - root.reveal) * root.headingOpacity
        }
    }
    Item {
        id: body
        x: -root.frameClearance
        y: root.headerHeight - root.frameClearance
        width: root.width + 2 * root.frameClearance
        height: root.firstHeight + (root.fullHeight - root.firstHeight) * root.reveal + 2 * root.frameClearance
        clip: !root.expanded || root.animating
    }
}

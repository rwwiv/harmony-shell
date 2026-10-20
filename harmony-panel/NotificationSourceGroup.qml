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
    property Item popupHost: root
    property bool animationsEnabled: true
    property bool entering: false
    property real headingOpacity: 1
    readonly property var firstCard: slots[0]?.card || null
    readonly property bool hasStack: slots.length > 1
    property bool expanded: false
    property real reveal: 0
    readonly property bool animating: motion.running
    readonly property bool hovered: hover.hovered || stackMouse.containsMouse
    readonly property bool pressing: toggle.down || clear.down || stackMouse.pressed
    readonly property real firstHeight: slots[0]?.height || 0
    readonly property real fullHeight: Math.max(0, slots.reduce((sum, slot) => sum + slot.height + Style.spaceRelated * sizeBoost, -Style.spaceRelated * sizeBoost))
    // Clearing a collapsed stack uses the newest card's existing timestamp lane.
    readonly property real contentTop: 0
    readonly property real contentBottom: contentTop + firstHeight + (fullHeight - firstHeight) * reveal
    readonly property real footerHeight: hasStack ? (Style.spaceRelated * sizeBoost + toggle.height) * reveal : 0
    readonly property int stackedCount: Math.min(2, Math.max(0, slots.length - 1))
    readonly property real stackStep: 10 * sizeBoost
    readonly property real stackDepth: stackedCount * stackStep * (1 - reveal)
    readonly property alias body: body
    readonly property alias toggleControl: toggle
    readonly property alias clearControl: clear
    readonly property alias stackControl: stackMouse
    signal toggled
    signal clearRequested
    signal focused(Item control)
    signal geometryChanged
    height: contentBottom + stackDepth + footerHeight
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
        objectName: "notificationSourceToggle"
        z: 1
        x: clear.x - width - Style.spaceAttached
        y: root.contentBottom + Style.spaceRelated * root.sizeBoost
        visible: root.hasStack && root.expanded && !root.animating
        enabled: visible
        opacity: root.headingOpacity
        text: qsTr("Collapse")
        flat: true
        disclosure: true
        expanded: root.expanded
        leftPadding: Style.popupQuietFeedbackOutset
        rightPadding: leftPadding
        label.wrapMode: Text.NoWrap
        animationsEnabled: root.animationsEnabled
        Accessible.name: qsTr("Collapse notifications from %1").arg(root.sourceName)
        Accessible.description: qsTr("%1 notifications").arg(root.slots.length)
        onClicked: root.toggled()
        onActiveFocusChanged: if (activeFocus)
            root.focused(toggle)
        trailingComponent: Component {
            Shape {
                objectName: "notificationSourceChevron"
                width: 12
                height: 12
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: toggle.textColor
                    strokeWidth: 1.5
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    PathSvg {
                        path: "M3 8 L6 5 L9 8"
                    }
                }
            }
        }
        background: Rectangle {
            y: toggle.paintInsetY
            width: toggle.width
            height: Math.max(0, toggle.height - 2 * y)
            radius: height / 2
            color: toggle.pointerMotion.mix(PopupStyle.osdSurface, PopupStyle.hoverFill, PopupStyle.buttonPressed)
            border.width: Style.osdBorderWidth
            border.color: PopupStyle.osdEdge
            PopupFocusRing {
                active: toggle.enabled && toggle.visualFocus
                inset: true
                targetRadius: parent.radius
            }
        }
    }
    PopupIconButton {
        id: clear
        objectName: "notificationSourceClear"
        z: 1
        x: !root.expanded && root.firstCard ? root.firstCard.paintedItem.x + root.firstCard.dismissControl.x + (root.firstCard.dismissControl.width - width) / 2 : root.width - width
        y: !root.expanded && root.firstCard ? root.firstCard.frameOffset.y + root.firstCard.dismissControl.y + (root.firstCard.dismissControl.height - height) / 2 : root.contentBottom + Style.spaceRelated * root.sizeBoost
        visible: root.hasStack && !root.animating
        enabled: visible
        opacity: root.headingOpacity
        kind: "dismiss"
        glyph: "×"
        font.pixelSize: 16
        name: qsTr("Clear notifications from %1").arg(root.sourceName)
        tooltipHost: root.popupHost
        animationsEnabled: root.animationsEnabled
        onClicked: root.clearRequested()
        onActiveFocusChanged: if (activeFocus)
            root.focused(clear)
        background: Rectangle {
            x: (clear.width - width) / 2
            y: (clear.height - height) / 2
            width: Style.popupDetailPaintHeight
            height: width
            radius: width / 2
            color: root.expanded ? clear.pointerMotion.mix(PopupStyle.osdSurface, PopupStyle.hoverFill, PopupStyle.buttonPressed) : "transparent"
            border.width: root.expanded ? Style.osdBorderWidth : 0
            border.color: PopupStyle.osdEdge
            PopupFocusRing {
                active: clear.enabled && clear.visualFocus
                inset: true
                targetRadius: parent.radius
            }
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
            radius: 22 * root.sizeBoost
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
        width: root.width + 2 * root.frameClearance
        height: root.contentBottom - root.contentTop + 2 * root.frameClearance
        clip: !root.expanded || root.animating
    }
}

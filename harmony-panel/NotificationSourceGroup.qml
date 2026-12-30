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
    readonly property bool hovered: hover.hovered
    readonly property bool pressing: toggle.down || clear.down
    readonly property real firstHeight: slots[0]?.height || 0
    readonly property real entrySpacing: adwaita ? 0 : Style.spaceRelated
    readonly property real fullHeight: Math.max(0, slots.reduce((sum, slot) => sum + slot.height + entrySpacing, -entrySpacing))
    readonly property real contentTop: hasStack ? toggle.height : 0
    readonly property real contentBottom: contentTop + firstHeight + (fullHeight - firstHeight) * reveal
    readonly property alias body: body
    readonly property alias toggleControl: toggle
    readonly property alias clearControl: clear
    signal toggled
    signal clearRequested
    signal clearCancelled
    signal focused(Item control)
    signal geometryChanged
    height: contentBottom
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
        // The scroll viewport only reserves clearance for card edges, not quiet paint outsets.
        paintInsetX: 0
        squarePaint: true
        ringInset: true
        leftPadding: Style.spaceRelated
        rightPadding: leftPadding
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
    Item {
        id: body
        x: -root.frameClearance
        y: root.contentTop - root.frameClearance
        width: root.width + 2 * root.frameClearance + root.swipeRunway
        height: root.contentBottom - root.contentTop + 2 * root.frameClearance
        clip: !root.expanded || root.animating
    }
}

pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "components"
import "components/PanelStyle.js" as Style
import "components/ColorMix.js" as Colors

PopupActionRow {
    id: root
    property var modeEnabled: null
    property bool busy: false
    property bool ownChange: false
    readonly property bool travelEnabled: motionReady && animationsEnabled && enabled && modeEnabled !== null
    property Component iconComponent
    // Split controls share readback, base tone and one animation clock.
    property ControlsTile stateSource: null
    property bool joinedLeft: false
    property bool joinedRight: false
    property real iconSize: 24
    property real iconSpacing: Style.compactSpacing
    property int textSize: Style.secondarySize
    property bool accentEnabled: false
    readonly property bool usesAccent: accentEnabled && PopupStyle.palette.accent.enabled === true
    readonly property color activeFill: usesAccent ? PopupStyle.palette.accent.color : inactiveForeground
    readonly property color baseFill: stateSource ? stateSource.baseFill : enabled ? PopupStyle.buttonFill : PopupStyle.disabledFill
    readonly property bool inverted: modeEnabled === true
    readonly property color inactiveForeground: PopupStyle.foreground
    readonly property color activeForeground: usesAccent ? PopupStyle.palette.accent.foreground : accentEnabled ? PopupStyle.palette.surface.color : Style.surface
    property real stateAmount: stateSource ? stateSource.stateAmount : 0
    function updateState() {
        if (stateSource)
            return;
        // Ownership is sampled for this value event only. Clearing the latch
        // must not finish a blend; an unrelated observation stops it and jumps.
        stateFade.stop();
        if (ownChange && travelEnabled) {
            stateFade.from = stateAmount;
            stateFade.to = modeEnabled === true ? 1 : 0;
            stateFade.start();
        } else {
            stateAmount = modeEnabled === true ? 1 : 0;
        }
    }
    onModeEnabledChanged: updateState()
    onTravelEnabledChanged: if (!travelEnabled && !stateSource) {
        stateFade.stop();
        stateAmount = modeEnabled === true ? 1 : 0;
    }
    Component.onCompleted: updateState()
    NumberAnimation {
        id: stateFade
        target: root
        property: "stateAmount"
        duration: Style.stateMotionDuration
        easing.type: Easing.OutCubic
    }
    readonly property color foregroundColor: Colors.mix(inactiveForeground, activeForeground, stateAmount)
    readonly property string statusText: modeEnabled === null ? "Unknown" : modeEnabled ? "On" : "Off"
    implicitHeight: contentItem.implicitHeight + 2 * Style.compactSpacing
    horizontalPadding: Style.compactSpacing
    enabled: modeEnabled !== null
    Accessible.checkable: true
    Accessible.checked: inverted
    Accessible.description: statusText
    background: Item {
        readonly property alias color: tileBackground.color
        readonly property alias radius: tileBackground.radius
        readonly property alias border: tileBackground.border
        clip: true
        Rectangle {
            id: tileBackground
            x: root.joinedLeft ? -1 : 0
            width: parent.width + (root.joinedLeft ? 1 : 0)
            height: parent.height
            radius: root.cornerRadius
            topLeftRadius: root.joinedLeft ? 0 : radius
            bottomLeftRadius: topLeftRadius
            topRightRadius: root.joinedRight ? 0 : radius
            bottomRightRadius: topRightRadius
            property color pointerFill: root.pointerMotion.mix(root.baseFill, PopupStyle.buttonHover, PopupStyle.buttonPressed)
            readonly property color inactiveFill: !root.enabled ? root.baseFill : root.visualFocus ? (root.down ? PopupStyle.buttonPressed : PopupStyle.buttonFocus) : pointerFill
            color: Colors.mix(inactiveFill, root.activeFill, root.stateAmount)
            border.width: 1
            border.color: Qt.tint(tileBackground.color, Style.buttonEdge)
            Rectangle {
                anchors.fill: parent
                radius: root.cornerRadius
                topLeftRadius: tileBackground.topLeftRadius
                bottomLeftRadius: tileBackground.bottomLeftRadius
                topRightRadius: tileBackground.topRightRadius
                bottomRightRadius: tileBackground.bottomRightRadius
                visible: root.stateAmount > 0
                color: root.activeForeground
                property real pointerOpacity: !root.enabled ? 0 : root.visualFocus ? (root.down ? 0.18 : 0.12) : 0.08 * root.pointerMotion.hoverAmount * (1 - root.pointerMotion.pressAmount) + 0.18 * root.pointerMotion.pressAmount
                opacity: root.stateAmount * pointerOpacity
            }
        }
    }
    contentItem: Item {
        implicitHeight: Math.max(root.iconSize, label.implicitHeight) + Style.smallSpacing + stateWord.implicitHeight
        Item {
            id: icon
            objectName: "toggleIcon"
            width: root.iconSize
            height: root.iconSize
            Loader {
                readonly property Item loadedIcon: item as Item
                anchors.centerIn: parent
                sourceComponent: root.iconComponent
                scale: loadedIcon ? root.iconSize / Math.max(loadedIcon.implicitWidth, loadedIcon.implicitHeight, 1) : 1
            }
        }
        Controls.Label {
            id: label
            objectName: "toggleLabel"
            x: icon.width + root.iconSpacing
            width: parent.width - x
            y: (Math.max(root.iconSize, implicitHeight) - implicitHeight) / 2
            text: root.text
            textFormat: Text.PlainText
            font.pixelSize: root.textSize
            color: root.foregroundColor
            elide: Text.ElideRight
        }
        Controls.Label {
            id: stateWord
            objectName: "toggleStateWord"
            y: Math.max(root.iconSize, label.implicitHeight) + Style.smallSpacing
            width: parent.width
            text: root.statusText
            textFormat: Text.PlainText
            font.pixelSize: Style.secondarySize
            color: root.foregroundColor
        }
    }
}

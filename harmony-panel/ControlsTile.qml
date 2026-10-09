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
    property real stateAmount: stateSource ? stateSource.stateAmount : inverted ? 1 : 0
    Behavior on stateAmount {
        enabled: !root.stateSource && root.motionReady && root.animationsEnabled && root.enabled && root.modeEnabled !== null
        onEnabledChanged: if (!enabled) {
            stateFade.complete();
            root.stateAmount = Qt.binding(() => root.stateSource ? root.stateSource.stateAmount : root.inverted ? 1 : 0);
        }
        NumberAnimation {
            id: stateFade
            duration: Style.stateMotionDuration
            easing.type: Easing.OutCubic
        }
    }
    readonly property color foregroundColor: Colors.mix(inactiveForeground, activeForeground, stateAmount)
    readonly property string statusText: busy ? "Changing…" : modeEnabled === null ? "Unavailable" : modeEnabled ? "On" : "Off"
    implicitHeight: 48
    horizontalPadding: Style.compactSpacing
    enabled: modeEnabled !== null && !busy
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
        implicitHeight: 24
        Item {
            id: icon
            objectName: "toggleIcon"
            width: root.iconSize
            height: root.iconSize
            anchors.verticalCenter: parent.verticalCenter
            Loader {
                readonly property Item loadedIcon: item as Item
                anchors.centerIn: parent
                sourceComponent: root.iconComponent
                scale: loadedIcon ? root.iconSize / Math.max(loadedIcon.implicitWidth, loadedIcon.implicitHeight, 1) : 1
            }
        }
        Controls.Label {
            objectName: "toggleLabel"
            x: icon.width + root.iconSpacing
            width: parent.width - x
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            textFormat: Text.PlainText
            font.pixelSize: root.textSize
            color: root.foregroundColor
            elide: Text.ElideRight
        }
    }
}

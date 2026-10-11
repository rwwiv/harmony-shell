import QtQuick
import "PanelStyle.js" as Style

PopupCommand {
    id: root
    cornerScale: 1
    property var value: null
    readonly property real inkInsetEnd: 6
    readonly property real inkInsetStart: 6
    readonly property bool known: typeof value === "boolean"
    enabled: known
    flat: true
    refusesWhilePending: false
    pointerMotion.visualFocus: root.visualFocus
    // Position is the controller's value: your intent while a request is pending,
    // otherwise observed state. Never self-toggle; clicked only requests a change.
    property bool ready: false
    property bool ownChange: false
    readonly property bool motionGate: ready && known && enabled && animationsEnabled
    readonly property bool travelEnabled: motionGate && ownChange
    Component.onCompleted: ready = true
    onPressed: ownChange = true
    onKeyboardActivated: ownChange = true
    onMotionGateChanged: if (!motionGate) {
        ownChange = false;
        trackBlend.complete();
        thumbTravel.complete();
        track.color = Qt.binding(() => root.checked && PopupStyle.accentEnabled ? PopupStyle.activeBackground : PopupStyle.controlTrackColor(root.checked, root.down, root.hovered));
        thumb.x = Qt.binding(() => root.checked ? track.width - thumb.width - 2 : 2);
    }
    FrameAnimation {
        running: root.ownChange && !root.pending && !root.down
        onTriggered: root.ownChange = false
    }
    checked: value === true
    Accessible.checkable: known
    Accessible.checked: checked
    Accessible.description: !known ? qsTr("Unknown") : value ? qsTr("On") : qsTr("Off")
    implicitWidth: Style.popupSwitchTarget
    implicitHeight: Style.popupSwitchTarget
    leftPadding: 6
    rightPadding: 6
    background: QuietHighlight {
        objectName: "actionBackground"
        readonly property real centerX: root.contentItem.x + track.x + track.width / 2
        readonly property real centerY: root.contentItem.y + track.y + track.height / 2
        // Enlarge the track uniformly, independent of the surrounding hit target.
        readonly property real trackScale: Math.max(0, Math.min(1.25, 2 * Math.min(centerX, root.width - centerX) / track.width, 2 * Math.min(centerY, root.height - centerY) / track.height))
        quietFeedback: root.enabled
        blurClearance: Math.max(0, Math.min(x, y, root.width - x - width, root.height - y - height))
        x: centerX - width / 2
        y: centerY - height / 2
        width: track.width * trackScale
        height: track.height * trackScale
        radius: track.radius * trackScale
        color: root.enabled && root.visualFocus ? PopupStyle.quietFocus : "transparent"
    }
    contentItem: Item {
        implicitWidth: 32
        implicitHeight: 18
        Rectangle {
            id: track
            objectName: "switchTrack"
            anchors.centerIn: parent
            visible: root.known
            width: 32
            height: 18
            radius: 9 * root.cornerScale
            opacity: root.enabled ? 1 : 0.5
            color: root.checked && PopupStyle.accentEnabled ? PopupStyle.activeBackground : PopupStyle.controlTrackColor(root.checked, root.down, root.hovered)
            PopupFocusRing {
                active: root.enabled && root.visualFocus
                targetRadius: track.radius
            }
            Behavior on color {
                enabled: root.travelEnabled
                ColorAnimation {
                    id: trackBlend
                    duration: Style.stateMotionDuration
                    easing.type: Easing.OutCubic
                }
            }
            Rectangle {
                id: thumb
                objectName: "switchThumb"
                x: root.checked ? parent.width - width - 2 : 2
                anchors.verticalCenter: parent.verticalCenter
                width: Style.popupThumbWidth
                height: Style.popupThumbHeight
                radius: Math.min(width, height) / 2 * root.cornerScale
                color: !root.enabled ? PopupStyle.foreground : root.visualFocus ? PopupStyle.quietHoverText : root.pointerMotion.mix(PopupStyle.foreground, PopupStyle.quietHoverText, PopupStyle.quietPressedText)
                Behavior on x {
                    enabled: root.travelEnabled
                    NumberAnimation {
                        id: thumbTravel
                        duration: Style.stateMotionDuration
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }
        Text {
            objectName: "switchUnknown"
            anchors.centerIn: parent
            visible: !root.known
            text: "?"
            font: root.font
            color: PopupStyle.secondary
        }
    }
}

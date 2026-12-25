import QtQuick
import QtQuick.Effects
import "PanelStyle.js" as Style

PopupCommand {
    id: root
    font.family: PopupStyle.fontFamily
    property string size: "regular"
    readonly property real trackWidth: adwaita?.switchWidth ?? (size === "inline" ? 36 : size === "compact" ? 42 : Style.popupSwitchTrackWidth)
    readonly property real trackHeight: adwaita?.switchHeight ?? (size === "inline" ? 20 : size === "compact" ? 24 : Style.popupSwitchTrackHeight)
    readonly property real thumbInset: adwaita?.switchInset ?? (size === "inline" ? 3 : Style.popupSwitchThumbInset)
    cornerScale: 1
    property var value: null
    readonly property real inkInsetEnd: size === "inline" ? 9 : 6
    readonly property real inkInsetStart: inkInsetEnd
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
    readonly property color trackColor: adwaita ? (checked
        ? (down ? Qt.darker(adwaita.accent, 1.25) : hovered ? Qt.tint(adwaita.accent, "#1affffff") : adwaita.accent)
        : down ? adwaita.trackPressed : hovered ? adwaita.trackHover : adwaita.track)
        : checked && PopupStyle.accentEnabled ? PopupStyle.activeBackground : PopupStyle.controlTrackColor(checked, down, hovered)
    Component.onCompleted: ready = true
    onPressed: ownChange = true
    onKeyboardActivated: ownChange = true
    onMotionGateChanged: if (!motionGate) {
        ownChange = false;
        trackBlend.complete();
        thumbTravel.complete();
        track.color = Qt.binding(() => root.trackColor);
        thumb.x = Qt.binding(() => root.checked ? track.width - thumb.width - root.thumbInset : root.thumbInset);
    }
    FrameAnimation {
        running: root.ownChange && !root.pending && !root.down
        onTriggered: root.ownChange = false
    }
    checked: value === true
    Accessible.checkable: known
    Accessible.checked: checked
    Accessible.description: !known ? qsTr("Unknown") : value ? qsTr("On") : qsTr("Off")
    implicitWidth: trackWidth + leftPadding + rightPadding
    implicitHeight: Style.popupSwitchTarget
    leftPadding: inkInsetStart
    rightPadding: inkInsetEnd
    background: Rectangle {
        objectName: "actionBackground"
        readonly property real centerX: root.contentItem.x + track.x + track.width / 2
        readonly property real centerY: root.contentItem.y + track.y + track.height / 2
        // Enlarge the track uniformly, independent of the surrounding hit target.
        readonly property real trackScale: Math.max(0, Math.min(1.25, 2 * Math.min(centerX, root.width - centerX) / track.width, 2 * Math.min(centerY, root.height - centerY) / track.height))
        x: root.adwaita ? 0 : centerX - width / 2
        y: root.adwaita ? 0 : centerY - height / 2
        width: root.adwaita ? root.width : track.width * trackScale
        height: root.adwaita ? root.height : track.height * trackScale
        radius: root.adwaita?.controlRadius ?? (track.radius * trackScale)
        color: root.adwaita ? (root.enabled ? root.pointerMotion.mix("transparent", root.adwaita.rowHover, root.adwaita.rowPressed) : "transparent")
            : root.enabled && root.visualFocus ? PopupStyle.quietFocus : "transparent"
    }
    contentItem: Item {
        implicitWidth: root.trackWidth
        implicitHeight: root.trackHeight
        Rectangle {
            id: track
            objectName: "switchTrack"
            anchors.centerIn: parent
            visible: root.known
            width: root.trackWidth
            height: root.trackHeight
            radius: root.adwaita ? 14 : height / 2 * root.cornerScale
            border.width: root.adwaita ? 0 : 1
            border.color: Qt.tint(color, PopupStyle.buttonEdge)
            opacity: root.enabled ? 1 : 0.5
            color: root.trackColor
            PopupFocusRing {
                active: root.enabled && root.visualFocus
                targetRadius: track.radius
                ringColor: root.adwaita?.focus ?? PopupStyle.focusRingColor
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
                x: root.checked ? parent.width - width - root.thumbInset : root.thumbInset
                anchors.verticalCenter: parent.verticalCenter
                width: root.trackHeight - 2 * root.thumbInset
                height: width
                radius: Math.min(width, height) / 2 * root.cornerScale
                color: root.adwaita ? (root.checked || root.hovered || root.down ? "#ffffff" : root.adwaita.thumb)
                    : !root.enabled ? PopupStyle.foreground : root.visualFocus ? PopupStyle.quietHoverText : root.pointerMotion.mix(PopupStyle.foreground, PopupStyle.quietHoverText, PopupStyle.quietPressedText)
                // A subtle edge, a darker shade of the thumb itself, in every
                // state: keeps the thumb distinct on pastel (matugen) tracks.
                border.width: root.adwaita ? 0 : Style.popupSwitchThumbEdge
                border.color: Qt.darker(color, Style.popupSwitchThumbEdgeDarkening)
                RectangularShadow {
                    visible: !!root.adwaita && root.enabled
                    anchors.fill: parent
                    z: -1
                    radius: thumb.radius
                    blur: 4
                    offset.y: 2
                    color: "#33000006"
                }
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
            color: root.adwaita?.secondary ?? PopupStyle.secondary
        }
    }
}

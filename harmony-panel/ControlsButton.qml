pragma ComponentBehavior: Bound
import QtQuick

ModuleButton {
    id: root
    property var dndEnabled: null
    property var dndShown: dndEnabled
    property bool dndOwnChange: false
    property bool soundSyncFailed: false
    property bool daemonStopped: false
    property var inhibited: null
    property bool dndBusy: false
    property bool idleBusy: false
    property string dndError: ""
    property string idleError: ""
    property var notificationController: null
    readonly property bool notificationsReady: notificationController?.ready === true
    readonly property int missedNotifications: notificationsReady ? notificationController.unseen : 0
    property var weather: null
    property var brightness: null
    property var stats: null
    property string userName: ""
    property string hostName: ""
    property var colorSchemeService: null
    readonly property bool modesActive: dndEnabled === true || inhibited === true
    signal dndToggleRequested
    signal idleToggleRequested
    signal sessionRequested(bool keyboard)
    signal notificationsRequested(bool keyboard)
    function status(value) {
        return value === null ? "unavailable" : value ? "on" : "off";
    }
    hint: "Controls · Do not disturb " + status(dndEnabled) + " · Keep awake " + status(inhibited) + (dndError ? " · " + dndError : "") + (idleError ? " · " + idleError : "") + (missedNotifications > 0 ? " · " + missedNotifications + " missed notifications" : "")
    // The symbol's ink edge, so the corner's recording hit area can start right after it.
    readonly property var contentView: loadedContent
    readonly property real visibleContentRight: contentView ? layoutBounds.x - contentView.layoutBounds.x + contentView.inkRight : width
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: "Controls"
    Accessible.description: hint
    Accessible.onPressAction: popupRequested()
    Keys.onSpacePressed: popupRequested()
    Keys.onReturnPressed: popupRequested()
    Rectangle {
        anchors.fill: parent
        visible: root.activeFocus
        color: "transparent"
        border.color: root.foregroundColor
    }
    contentComponent: BarAttentionDot {
        objectName: "controlsAttention"
        implicitWidth: 31
        implicitHeight: 26
        readonly property rect layoutBounds: Qt.rect(4, 4, 23, 18)
        readonly property rect opticalBounds: layoutBounds
        inkBox: Qt.rect(4, 6, 23, 14)
        readonly property real inkRight: controlsIcon.x + controlsIcon.inkRight
        active: root.missedNotifications > 0
        ControlsIcon {
            id: controlsIcon
            x: 4
            y: 4
            color: root.foregroundColor
        }
    }
    menuComponent: Component {
        ControlsMenu {
            userName: root.userName
            hostName: root.hostName
            colorSchemeService: root.colorSchemeService
            popupOpen: root.popupActive
            dndEnabled: root.dndShown
            dndOwnChange: root.dndOwnChange
            dndBusy: root.dndBusy
            idleBusy: root.idleBusy
            inhibited: root.inhibited
            dndError: root.dndError
            idleError: root.idleError
            daemonStopped: root.daemonStopped
            soundSyncFailed: root.soundSyncFailed
            notificationController: root.notificationController
            brightness: root.brightness
            stats: root.stats
            weather: root.weather
            animationsEnabled: root.animationsEnabled
            onDndToggleRequested: root.dndToggleRequested()
            onIdleToggleRequested: root.idleToggleRequested()
            onSessionRequested: keyboard => root.sessionRequested(keyboard)
            onNotificationsRequested: keyboard => root.notificationsRequested(keyboard)
        }
    }
}

pragma ComponentBehavior: Bound
import QtQuick

ModuleButton {
    id: root
    property var dndEnabled: null
    property bool idleAvailable: false
    property var inhibited: null
    property bool idleBusy: false
    property string dndError: ""
    property string idleError: ""
    property var notificationController: null
    property bool showNotifications: true
    readonly property bool notificationsReady: notificationController?.ready === true
    readonly property int missedNotifications: showNotifications && notificationsReady ? notificationController.unseen : 0
    property var weather: null
    property var brightness: null
    property var stats: null
    property var sessionController: null
    property var sessionConfirmation: null
    property var sessionScreen: null
    property bool sessionAvailable: true
    property string userName: ""
    property string hostName: ""
    property var colorSchemeService: null
    property var adwaita: null
    readonly property bool modesActive: dndEnabled === true || inhibited === true
    barHint: ["Controls", dndEnabled ? "Do not disturb" : "", inhibited ? "Keep awake" : "", missedNotifications ? missedNotifications + " missed" : ""].filter(Boolean).join(" · ")
    signal dndToggleRequested
    signal idleToggleRequested
    signal closePopupRequested
    signal notificationsRequested(bool keyboard)
    function status(value, fallback = "unavailable") {
        return typeof value !== "boolean" ? fallback : value ? "on" : "off";
    }
    hint: "Controls · Do not disturb " + status(dndEnabled, "unknown") + (idleAvailable ? " · Keep awake " + status(inhibited) : "") + (dndError ? " · " + dndError : "") + (idleError ? " · " + idleError : "") + (missedNotifications > 0 ? " · " + missedNotifications + " missed notifications" : "")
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
            adwaita: root.adwaita
            userName: root.userName
            hostName: root.hostName
            colorSchemeService: root.colorSchemeService
            popupOpen: root.popupActive
            dndEnabled: root.dndEnabled
            idleBusy: root.idleBusy
            inhibited: root.inhibited
            idleError: root.idleError
            idleAvailable: root.idleAvailable
            notificationController: root.notificationController
            showNotifications: root.showNotifications
            brightness: root.brightness
            stats: root.stats
            sessionController: root.sessionController
            sessionConfirmation: root.sessionConfirmation
            sessionScreen: root.sessionScreen
            sessionAvailable: root.sessionAvailable
            weather: root.weather
            animationsEnabled: root.animationsEnabled
            onDndToggleRequested: root.dndToggleRequested()
            onIdleToggleRequested: root.idleToggleRequested()
            onClosePopupRequested: root.closePopupRequested()
            onNotificationsRequested: keyboard => root.notificationsRequested(keyboard)
        }
    }
}

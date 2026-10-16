pragma ComponentBehavior: Bound
import QtQuick
import "assets/icons" as Icons
import "Bluetooth.js" as BluetoothView
import "Vpn.js" as Vpn

ModuleButton {
    id: root
    property string harmonySymbol: Icons.IconStyle.heavy ? "dela" : "mochiy"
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
    property bool connectivityEnabled: true
    property bool desktopStudyEnabled: false
    property var recordingController: null
    property var captureController: null
    property var notificationController: null
    readonly property bool notificationsReady: notificationController?.ready === true
    readonly property int missedNotifications: notificationsReady ? notificationController.unseen : 0
    property var trayItems: []
    property Component trayMenuSourceComponent
    property var bluetoothController: null
    property var vpnController: null
    property string bluetoothActionError: ""
    readonly property string connectivityStatus: connectivityEnabled ? BluetoothView.view(bluetoothController ? bluetoothController.snapshot : null).summary + " · " + Vpn.view(vpnController ? vpnController.snapshot : null).summary + (bluetoothController && bluetoothController.errorText ? " · " + bluetoothController.errorText : "") + (bluetoothActionError ? " · " + bluetoothActionError : "") + (vpnController && vpnController.errorText ? " · " + vpnController.errorText : "") : ""
    readonly property bool modesActive: dndEnabled === true || inhibited === true
    signal dndToggleRequested
    signal idleToggleRequested
    signal captureRequested(string mode)
    signal sessionRequested(bool keyboard)
    signal reminderRequested
    signal notificationsRequested(bool keyboard)
    function status(value) {
        return value === null ? "unavailable" : value ? "on" : "off";
    }
    hint: "Controls · Do not disturb " + status(dndEnabled) + " · Keep awake " + status(inhibited) + (dndError ? " · " + dndError : "") + (idleError ? " · " + idleError : "") + (connectivityStatus ? " · " + connectivityStatus : "") + (missedNotifications > 0 ? " · " + missedNotifications + " missed notifications" : "")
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
        active: root.missedNotifications > 0
        ControlsIcon {
            x: 4
            y: 4
            harmonySymbol: root.harmonySymbol
            color: root.foregroundColor
        }
    }
    menuComponent: desktopStudyEnabled ? studyMenu : legacyMenu
    Component {
        id: studyMenu
        ControlsMenu {
            dndEnabled: root.dndShown
            dndOwnChange: root.dndOwnChange
            soundSyncFailed: root.soundSyncFailed
            daemonStopped: root.daemonStopped
            inhibited: root.inhibited
            dndBusy: root.dndBusy
            idleBusy: root.idleBusy
            dndError: root.dndError
            idleError: root.idleError
            recordingController: root.recordingController
            captureController: root.captureController
            notificationController: root.notificationController
            animationsEnabled: root.animationsEnabled
            onDndToggleRequested: root.dndToggleRequested()
            onIdleToggleRequested: root.idleToggleRequested()
            onCaptureRequested: mode => root.captureRequested(mode)
            onSessionRequested: keyboard => root.sessionRequested(keyboard)
            onReminderRequested: root.reminderRequested()
            onNotificationsRequested: keyboard => root.notificationsRequested(keyboard)
        }
    }
    Component {
        id: legacyMenu
        LegacyControlsMenu {
            harmonySymbol: root.harmonySymbol
            trayItems: root.trayItems
            trayMenuSourceComponent: root.trayMenuSourceComponent
            connectivityEnabled: root.connectivityEnabled
            bluetoothController: root.bluetoothController
            vpnController: root.vpnController
            bluetoothActionError: root.bluetoothActionError
            dndEnabled: root.dndShown
            dndOwnChange: root.dndOwnChange
            inhibited: root.inhibited
            dndBusy: root.dndBusy
            idleBusy: root.idleBusy
            dndError: root.dndError || (root.soundSyncFailed ? "Notification sounds not muted" : "")
            idleError: root.idleError || (root.daemonStopped ? "hypridle is stopped; lock and sleep won't run" : "")
            animationsEnabled: root.animationsEnabled
            onDndToggleRequested: root.dndToggleRequested()
            onIdleToggleRequested: root.idleToggleRequested()
        }
    }
}

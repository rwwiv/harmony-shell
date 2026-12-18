pragma ComponentBehavior: Bound
import QtQuick

ModuleButton {
    id: root
    required property var controller
    readonly property bool ready: controller?.historyAvailable === true
    readonly property int missed: ready ? controller.unseen : 0
    readonly property bool quiet: ready && controller.dndState?.enabled === true
    accessibleName: "Notifications"
    hint: !ready ? "Notifications unavailable" : ["Notifications", missed ? missed + " missed" : "", quiet ? "Do not disturb" : ""].filter(Boolean).join(" · ")
    Accessible.description: hint + (ready ? ". Right-click: toggle Do not disturb" : "")
    Keys.onMenuPressed: if (ready) secondaryRequested()

    contentComponent: BarAttentionDot {
        implicitWidth: 26
        implicitHeight: 26
        readonly property rect layoutBounds: Qt.rect(4, 4, 18, 18)
        inkBox: Qt.rect(7, 6.5, 12, 13)
        active: root.missed > 0
        CustomIcon {
            anchors.centerIn: parent
            width: 14
            height: 14
            kind: root.quiet ? "bell-off" : "bell"
            color: root.foregroundColor
        }
    }
}

pragma ComponentBehavior: Bound
import QtQuick
import "components/PanelStyle.js" as Style

ModuleButton {
    id: root
    required property var controller
    property real glyphOffsetX: 0
    readonly property bool ready: controller?.historyAvailable === true
    readonly property int missed: ready ? controller.unseen : 0
    readonly property bool quiet: ready && controller.dndState?.enabled === true
    accessibleName: "Notifications"
    hint: !ready && (!controller || controller.disconnected) ? "Notifications unavailable" : ["Notifications", missed ? missed + " missed" : "", quiet ? "Do not disturb" : ""].filter(Boolean).join(" · ")
    Accessible.description: hint + (ready && typeof controller.dndState?.shown === "boolean" ? ". Right-click: toggle Do not disturb" : "")
    Keys.onMenuPressed: if (ready) secondaryRequested()

    contentComponent: BarAttentionDot {
        implicitWidth: 26
        implicitHeight: 26
        readonly property rect layoutBounds: Qt.rect(4, 4, 18, 18)
        inkBox: Qt.rect(bellIcon.x + bellIcon.bellInkBounds.x, bellIcon.y + bellIcon.bellInkBounds.y,
            bellIcon.bellInkBounds.width, bellIcon.bellInkBounds.height)
        active: root.missed > 0
        CustomIcon {
            id: bellIcon
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: root.glyphOffsetX
            width: height
            height: Style.barHarmonyInkHeight * box / bellArtBounds.height
            kind: root.quiet ? "bell-off" : "bell"
            color: root.foregroundColor
        }
    }
}

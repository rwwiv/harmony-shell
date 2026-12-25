pragma ComponentBehavior: Bound
import QtQuick
import "Tunnels.js" as Tunnels

ModuleButton {
    id: root
    property var controller: null
    property var adwaita: null
    visible: !!controller && controller.active
    accessibleName: "Tunnels" + (controller?.attention ? ", needs attention" : "")
    readonly property string summary: controller?.errorText || (controller?.firstRead ? "" : Tunnels.summary(controller?.tunnels || [], controller?.available === true))
    barHint: summary ? "Tunnels · " + summary : "Tunnels"
    hint: summary || "Tunnels"
    contentComponent: BarAttentionDot {
        implicitWidth: 24
        implicitHeight: 24
        readonly property rect layoutBounds: Qt.rect(4, 4, 16, 16)
        readonly property rect opticalBounds: Qt.rect(5, 5, 14, 14)
        inkBox: opticalBounds
        active: root.controller?.attention === true
        TunnelsIcon {
            x: 2
            y: 3
            color: root.foregroundColor
        }
    }
    menuComponent: TunnelsMenu {
        adwaita: root.adwaita
        controller: root.controller
        animationsEnabled: root.animationsEnabled
    }
}

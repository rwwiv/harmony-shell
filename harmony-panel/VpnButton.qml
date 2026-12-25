pragma ComponentBehavior: Bound

import QtQuick
import "Vpn.js" as Vpn

ModuleButton {
    id: root
    property var snapshot: null
    property var controller: null
    property var adwaita: null
    signal copyRequested(string value)
    signal closePopupRequested
    // A requested connect reads as connecting before tailscaled reports Starting.
    readonly property bool firstRead: !!controller && !snapshot && !controller.statusCode && !controller.statusError && !controller.failed
    readonly property var view: Object.assign(Vpn.view(controller && !controller.available ? null : snapshot), controller && controller.statusWord === "Connecting…" ? {connecting: true} : {})
    hint: firstRead ? "Tailscale" : controller?.statusError || view.summary

    contentComponent: VpnIcon {
        animationsEnabled: root.animationsEnabled
        vpnState: root.view
        color: root.foregroundColor
    }
    menuComponent: VpnMenu {
        adwaita: root.adwaita
        animationsEnabled: root.animationsEnabled
        controller: root.controller
        errorText: root.errorText
        onCopyRequested: value => root.copyRequested(value)
        onClosePopupRequested: root.closePopupRequested()
    }
}

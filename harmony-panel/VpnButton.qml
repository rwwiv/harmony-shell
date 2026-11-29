pragma ComponentBehavior: Bound

import QtQuick
import "Vpn.js" as Vpn

ModuleButton {
    id: root
    property var snapshot: null
    property var controller: null
    signal copyRequested(string value)
    signal closePopupRequested
    // A requested connect reads as connecting before tailscaled reports Starting.
    readonly property var view: Object.assign(Vpn.view(snapshot), controller && controller.statusWord === "Connecting…" ? {connecting: true} : {})
    hint: view.summary

    contentComponent: VpnIcon {
        animationsEnabled: root.animationsEnabled
        vpnState: root.view
        iconProfile: root.iconProfile
        color: root.foregroundColor
    }
    menuComponent: VpnMenu {
        animationsEnabled: root.animationsEnabled
        iconProfile: root.iconProfile
        controller: root.controller
        errorText: root.errorText
        onCopyRequested: value => root.copyRequested(value)
        onClosePopupRequested: root.closePopupRequested()
    }
}

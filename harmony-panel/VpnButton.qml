pragma ComponentBehavior: Bound

import QtQuick
import "Vpn.js" as Vpn

ModuleButton {
    id: root
    property var snapshot: null
    property var controller: null
    signal copyRequested(string value)
    readonly property var view: Vpn.view(snapshot)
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
    }
}

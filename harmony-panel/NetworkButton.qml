pragma ComponentBehavior: Bound

import QtQuick
import "Network.js" as Network

ModuleButton {
    id: root
    property var snapshot: null
    property var controller: null
    property var portalProbe: null
    property var vpnState: null
    signal closePopupRequested
    property string failure: ""
    readonly property var view: Network.view(snapshot)
    hint: hintMetrics.elidedText
    accessibleName: "Network, " + (view.available ? view.title + ", " + view.status : "status unavailable")
    Accessible.description: errorText || view.summary

    TextMetrics {
        id: hintMetrics
        font.family: "Dank Mono"
        font.pixelSize: 15
        text: root.view.summary
        elide: Text.ElideRight
        elideWidth: 338
    }

    contentComponent: NetworkIcon {
        networkState: root.view
        iconProfile: root.iconProfile
        color: root.foregroundColor
    }
    menuComponent: NetworkMenu {
        animationsEnabled: root.animationsEnabled
        controller: root.controller
        portalProbe: root.portalProbe
        vpnState: root.vpnState
        onClosePopupRequested: root.closePopupRequested()
        networkState: root.view
        iconProfile: root.iconProfile
        errorText: root.errorText
        failure: root.failure
        // Opening settings never changes radio power or rfkill state.
        onActionRequested: root.actionRequested(["hyprctl", "dispatch", "hl.dsp.exec_cmd('xdg-terminal-exec --app-id=org.harmony.nmtui -- nmtui')"])
    }
}

pragma ComponentBehavior: Bound

import QtQuick
import "components" as Shared
import "Network.js" as Network

ModuleButton {
    id: root
    property var snapshot: null
    property var controller: null
    property var adwaita: null
    property var portalProbe: null
    property var wifiZones: null
    property var vpnState: null
    signal closePopupRequested
    readonly property var view: Network.view(snapshot)
    readonly property bool unresolved: snapshot?.firstRead === true || view.kind === "wifi" && controller?.unobserved === true
    hint: hintMetrics.elidedText
    barHint: unresolved ? "Network" : "Network · " + view.summary
    accessibleName: unresolved ? "Network" : "Network, " + (view.available ? view.title + ", " + view.status : "status unavailable")
    Accessible.description: unresolved ? "" : view.summary

    TextMetrics {
        id: hintMetrics
        font.family: Shared.PopupStyle.monospaceFontFamily
        font.pixelSize: 15
        text: root.unresolved ? "Network" : root.view.summary
        elide: Text.ElideRight
        elideWidth: 338
    }

    contentComponent: NetworkIcon {
        networkState: root.view
        color: root.foregroundColor
    }
    menuComponent: NetworkMenu {
        adwaita: root.adwaita
        firstRead: root.snapshot?.firstRead === true
        animationsEnabled: root.animationsEnabled
        controller: root.controller
        portalProbe: root.portalProbe
        wifiZones: root.wifiZones
        vpnState: root.vpnState
        onClosePopupRequested: root.closePopupRequested()
        networkState: root.view
    }
}

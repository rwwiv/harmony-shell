pragma ComponentBehavior: Bound

import QtQuick
import "Network.js" as Network

ModuleButton {
    id: root
    property var snapshot: null
    property var controller: null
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
        preferredInterface: root.snapshot ? root.snapshot.interface || "" : ""
        networkState: root.view
        iconProfile: root.iconProfile
        errorText: root.errorText
        onActionRequested: root.actionRequested(["launch-wifi"])
    }
}

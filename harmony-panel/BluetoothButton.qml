pragma ComponentBehavior: Bound

import QtQuick
import "components" as Shared
import "Bluetooth.js" as BluetoothView

ModuleButton {
    id: root
    property var snapshot: null
    property var controller: null
    property var adwaita: null
    readonly property var view: BluetoothView.view(snapshot)
    readonly property bool unresolved: !view.available && !!controller && !controller.unavailable && controller.service !== "absent"
        && !controller.errorText && (!controller.ready || controller.snapshot.adapters.length > 0)
    hint: hintMetrics.elidedText

    TextMetrics {
        id: hintMetrics
        font.family: Shared.PopupStyle.monospaceFontFamily
        font.pixelSize: 15
        text: root.unresolved ? "Bluetooth" : root.view.summary
        elide: Text.ElideRight
        elideWidth: 338
    }

    contentComponent: BluetoothIcon {
        bluetoothState: root.view
        color: root.foregroundColor
    }
    menuComponent: BluetoothMenu {
        adwaita: root.adwaita
        animationsEnabled: root.animationsEnabled
        controller: root.controller
        bluetoothState: root.view
    }
}

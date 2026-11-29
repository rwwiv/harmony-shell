pragma ComponentBehavior: Bound

import QtQuick
import "Bluetooth.js" as BluetoothView

ModuleButton {
    id: root
    property var snapshot: null
    property var controller: null
    property string failure: ""
    readonly property var view: BluetoothView.view(snapshot)
    hint: hintMetrics.elidedText

    TextMetrics {
        id: hintMetrics
        font.family: "Dank Mono"
        font.pixelSize: 15
        text: root.view.summary
        elide: Text.ElideRight
        elideWidth: 338
    }

    contentComponent: BluetoothIcon {
        bluetoothState: root.view
        iconProfile: root.iconProfile
        color: root.foregroundColor
    }
    menuComponent: BluetoothMenu {
        animationsEnabled: root.animationsEnabled
        controller: root.controller
        bluetoothState: root.view
        iconProfile: root.iconProfile
        errorText: root.errorText
        failure: root.failure
        // CommandRunner bounds compositor admission, not the terminal's lifetime.
        onActionRequested: root.actionRequested(["hyprctl", "dispatch", "hl.dsp.exec_cmd('xdg-terminal-exec --app-id=org.harmony.bluetui -- bluetui')"])
    }
}

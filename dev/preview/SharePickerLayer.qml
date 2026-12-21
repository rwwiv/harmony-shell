import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: host
    required property ShellScreen targetScreen
    required property Component picker

    screen: targetScreen
    visible: targetScreen !== null
    implicitWidth: Math.min(780, (targetScreen?.width ?? 812) - 32)
    implicitHeight: Math.min(520, (targetScreen?.height ?? 552) - 32)
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "harmony-share-picker-preview"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    Loader {
        width: host.width
        height: host.height
        sourceComponent: host.picker
    }
}

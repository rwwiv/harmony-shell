pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

FloatingWindow {
    id: root
    required property var flow
    property bool animationsEnabled: true
    readonly property alias prompt: frame.menu
    readonly property alias surface: frame
    title: "Harmony Authentication"
    visible: !!flow && !flow.isCompleted && !flow.isCancelled
    color: "transparent"
    implicitWidth: Math.min(frame.implicitWidth, screen ? screen.width - 32 : frame.implicitWidth)
    implicitHeight: Math.min(frame.implicitHeight, screen ? screen.height - 64 : 600)
    minimumSize: Qt.size(implicitWidth, implicitHeight)
    maximumSize: minimumSize
    onClosed: frame.menu?.cancel("surface-closed")

    function diagnostics() {
        return {
            host: "floating",
            visible: visible,
            screen: screen?.name || "",
            active: frame.Window.window?.active || false,
            width: width,
            height: height
        };
    }

    PolkitFrame {
        id: frame
        anchors.fill: parent
        animationsEnabled: root.animationsEnabled
        contentComponent: PolkitPrompt {
            flow: root.flow
            animationsEnabled: root.animationsEnabled
        }
    }
}

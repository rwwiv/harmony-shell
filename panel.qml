import Quickshell
import "harmony-panel" as Panel

ShellRoot {
    Panel.PanelShell {
        panelDirectory: Quickshell.shellPath("harmony-panel")
        notificationServicePath: Quickshell.shellPath("notifications.qml")
    }
}

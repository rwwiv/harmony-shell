import Quickshell
import "harmony-panel" as Panel
import "harmony-panel/RuntimePaths.js" as Paths

ShellRoot {
    Panel.PanelShell {
        panelDirectory: Quickshell.shellPath("harmony-panel")
        helperDirectory: Paths.helpers(panelDirectory, Quickshell.env("HOME"), Quickshell.env("XDG_DATA_HOME"), Quickshell.env("HARMONY_HELPER_ROOT"), Quickshell.env("HARMONY_SHARE_ROOT"))
        notificationServicePath: Quickshell.shellPath("notifications.qml")
        screenshotServicePath: Quickshell.shellPath("screenshot.qml")
    }
}

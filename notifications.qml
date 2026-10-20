import Quickshell
import "harmony-panel" as Panel

ShellRoot {
    Panel.NotificationService {
        dndHelperPath: Quickshell.shellPath("harmony-panel/toggle_monitor.py")
    }
}

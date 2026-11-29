import Quickshell
import "harmony-panel" as Panel
import "harmony-panel/RuntimePaths.js" as Paths

ShellRoot {
    Panel.NotificationService {
        dndHelperPath: Paths.helpers(Quickshell.shellPath("harmony-panel"), Quickshell.env("HOME"), Quickshell.env("XDG_DATA_HOME"), Quickshell.env("HARMONY_HELPER_ROOT"), Quickshell.env("HARMONY_SHARE_ROOT")) + "/toggle_monitor.py"
    }
}

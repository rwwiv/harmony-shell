import QtCore
import Quickshell

Settings {
    property string action: "screenshot"

    location: "file://" + (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/harmony-panel/capture.ini"
}

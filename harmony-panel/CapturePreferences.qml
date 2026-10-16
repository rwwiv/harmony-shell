import QtCore
import Quickshell

Settings {
    property string action: "screenshot"

    function committed(mode) {
        action = mode;
        sync();
    }

    location: "file://" + (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/harmony-panel/capture.ini"
}

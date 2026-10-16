import QtQuick
import Quickshell
import Quickshell.Io
import "Applications.js" as Applications

Scope {
    id: root
    property string path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/harmony/launcher-exclusions.txt"
    readonly property var ids: state.ids

    QtObject {
        id: state
        property var ids: []
    }

    FileView {
        id: file
        path: root.path
        watchChanges: true
        printErrors: false
        onFileChanged: debounce.restart()
        onLoaded: state.ids = Applications.exclusions(text())
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound) {
                state.ids = [];
            } else {
                console.warn("Harmony launcher exclusions path=" + root.path + " read failed: " + FileViewError.toString(error) + "; keeping previous exclusions");
            }
        }
    }

    Timer {
        id: debounce
        interval: 50
        onTriggered: file.reload()
    }
}

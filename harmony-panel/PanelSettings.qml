import QtQuick
import Quickshell
import Quickshell.Io
import "Settings.js" as Settings

Scope {
    id: root
    property string path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/harmony-panel/settings.json"
    readonly property var snapshot: state.snapshot
    readonly property string errorText: state.errorText

    function reject(reason) {
        const message = "Harmony settings path=" + path + " " + reason;
        if (state.errorText !== message)
            console.warn(message);
        state.errorText = message;
    }

    QtObject {
        id: state
        property var snapshot: Settings.defaults()
        property string errorText: ""
    }

    FileView {
        id: file
        path: root.path
        watchChanges: true
        printErrors: false
        onFileChanged: debounce.restart()
        onLoaded: {
            const result = Settings.parse(text());
            if (result.error) {
                root.reject(result.error);
                return;
            }
            state.snapshot = result.snapshot;
            if (state.errorText)
                console.info("Harmony settings recovered path=" + root.path);
            state.errorText = "";
        }
        onLoadFailed: error => root.reject("$: read failed: " + FileViewError.toString(error))
    }
    Timer {
        id: debounce
        interval: 50
        onTriggered: file.reload()
    }
}

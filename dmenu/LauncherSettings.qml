import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root
    property string path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/harmony/settings.json"
    readonly property var defaults: ({style: "sea-glass", boldQuery: true})
    readonly property string style: state.appearance.style
    readonly property bool boldQuery: state.appearance.boldQuery

    QtObject {
        id: state
        property var appearance: root.defaults
    }

    function reject(reason) {
        console.warn("Harmony launcher settings path=" + path + " " + reason + "; keeping previous appearance");
    }

    function load(source) {
        let settings;
        try {
            settings = JSON.parse(source);
        } catch (error) {
            reject("$: invalid JSON");
            return;
        }
        if (!settings || typeof settings !== "object" || Array.isArray(settings)) {
            reject("$: expected object");
            return;
        }
        const launcher = settings.launcher === undefined ? {} : settings.launcher;
        if (!launcher || typeof launcher !== "object" || Array.isArray(launcher)) {
            reject("$.launcher: expected object");
            return;
        }
        const style = launcher.style === undefined ? defaults.style : launcher.style;
        if (style !== "sea-glass" && style !== "joined") {
            reject("$.launcher.style: expected sea-glass or joined");
            return;
        }
        const boldQuery = launcher.boldQuery === undefined ? defaults.boldQuery : launcher.boldQuery;
        if (typeof boldQuery !== "boolean") {
            reject("$.launcher.boldQuery: expected boolean");
            return;
        }
        state.appearance = {style, boldQuery};
    }

    FileView {
        id: file
        path: root.path
        preload: true
        watchChanges: true
        printErrors: false
        onFileChanged: debounce.restart()
        onLoaded: root.load(text())
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound)
                state.appearance = root.defaults;
            else
                root.reject("$: read failed: " + FileViewError.toString(error));
        }
    }

    Timer {
        id: debounce
        interval: 50
        onTriggered: file.reload()
    }
}

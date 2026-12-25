import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root
    property string path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/harmony/settings.json"
    readonly property bool boldQuery: state.boldQuery
    readonly property string fontFamily: state.fontFamily
    readonly property string monospaceFontFamily: state.monospaceFontFamily

    QtObject {
        id: state
        property bool boldQuery: false
        property string fontFamily: ""
        property string monospaceFontFamily: ""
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
        const boldQuery = launcher.boldQuery === undefined ? false : launcher.boldQuery;
        if (typeof boldQuery !== "boolean") {
            reject("$.launcher.boldQuery: expected boolean");
            return;
        }
        const appearance = settings.appearance === undefined ? {} : settings.appearance;
        if (!appearance || typeof appearance !== "object" || Array.isArray(appearance)) {
            reject("$.appearance: expected object");
            return;
        }
        for (const key of ["fontFamily", "monospaceFontFamily"]) {
            if (appearance[key] !== undefined && (typeof appearance[key] !== "string" || !appearance[key].trim())) {
                reject("$.appearance." + key + ": expected a non-empty font family name");
                return;
            }
        }
        state.boldQuery = boldQuery;
        state.fontFamily = appearance.fontFamily?.trim() ?? "";
        state.monospaceFontFamily = appearance.monospaceFontFamily?.trim() ?? "";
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
                root.load("{}");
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

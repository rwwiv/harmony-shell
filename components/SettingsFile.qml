import QtQuick
import Quickshell
import Quickshell.Io
import "SettingsJson.js" as Jsonc

Scope {
    id: root

    property bool enabled: true
    readonly property string directory: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/harmony"
    readonly property string preferredPath: directory + "/settings.jsonc"
    readonly property string legacyPath: directory + "/settings.json"

    signal loaded(var settings, string path)
    signal failed(string path, string reason)
    signal missing(string path)

    function accept(text, path) {
        let settings;
        try {
            settings = Jsonc.parse(text);
        } catch (_) {
            // Parser exceptions can include the contents of the file.
            root.failed(path, "$: invalid JSONC syntax");
            return;
        }
        if (!settings || typeof settings !== "object" || Array.isArray(settings)) {
            root.failed(path, "$: expected object");
            return;
        }
        root.loaded(settings, path);
    }

    QtObject {
        id: state
        property bool useLegacy: false
    }

    onEnabledChanged: {
        if (!enabled) {
            debounce.stop();
            state.useLegacy = false;
        }
    }

    FileView {
        id: preferred
        path: root.enabled ? root.preferredPath : ""
        preload: true
        watchChanges: true
        printErrors: false
        onFileChanged: debounce.restart()
        onLoaded: {
            state.useLegacy = false;
            root.accept(text(), root.preferredPath);
        }
        onLoadFailed: error => {
            // A broken preferred file is an error, not a reason to use old settings.
            if (error === FileViewError.FileNotFound) {
                if (state.useLegacy)
                    legacy.reload();
                else
                    state.useLegacy = true;
                return;
            }
            state.useLegacy = false;
            root.failed(root.preferredPath, "$: read failed: " + FileViewError.toString(error));
        }
    }

    FileView {
        id: legacy
        path: root.enabled && state.useLegacy ? root.legacyPath : ""
        preload: true
        watchChanges: true
        printErrors: false
        // Check the preferred path first on rename as well as on startup.
        onFileChanged: debounce.restart()
        onLoaded: root.accept(text(), root.legacyPath)
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound)
                root.missing(root.preferredPath);
            else
                root.failed(root.legacyPath, "$: read failed: " + FileViewError.toString(error));
        }
    }

    Timer {
        id: debounce
        interval: 50
        onTriggered: preferred.reload()
    }
}

import QtQuick
import Quickshell
import Quickshell.Io
import "Applications.js" as Applications

Scope {
    id: root
    property bool enabled: Quickshell.env("HARMONY_LAUNCHER_USAGE") !== "0"
    property string path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/harmony/launcher-usage.json"
    property var counts: new Map()
    property var pending: []
    property bool loaded: false
    property bool saving: false
    property bool dirty: false
    readonly property bool busy: saving || dirty || pending.length > 0

    function record(id) {
        if (!enabled)
            return;
        if (!loaded) {
            pending = pending.concat([id]);
            return;
        }
        counts = Applications.recordLaunch(counts, id);
        dirty = true;
        flush();
    }

    function initialize(initial) {
        counts = pending.reduce(Applications.recordLaunch, initial);
        loaded = true;
        dirty = pending.length > 0;
        pending = [];
        Qt.callLater(flush);
    }

    function flush() {
        if (saving || !dirty)
            return;
        saving = true;
        dirty = false;
        file.setText(JSON.stringify({version: 1, counts: Array.from(counts.entries())}));
    }

    FileView {
        id: file
        path: root.enabled ? root.path : ""
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                root.initialize(Applications.parseUsage(text()));
            } catch (error) {
                console.warn("harmony-launcher: invalid usage data", root.path, error);
                root.initialize(new Map());
            }
        }
        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound)
                console.warn("harmony-launcher: usage read failed", root.path, FileViewError.toString(error));
            root.initialize(new Map());
        }
        onSaved: {
            root.saving = false;
            Qt.callLater(root.flush);
        }
        onSaveFailed: error => {
            console.warn("harmony-launcher: usage save failed", root.path, FileViewError.toString(error));
            root.saving = false;
            Qt.callLater(root.flush);
        }
    }
}

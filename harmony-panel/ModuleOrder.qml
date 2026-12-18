pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// One preference for all outputs. Keep hand-edited settings out of the write path.
Scope {
    id: root
    property bool enabled: true
    property string path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/harmony/panel-order.json"
    readonly property var defaults: ["tray", "tailscale", "launcher", "tunnels", "bluetooth", "network", "microphone", "volume", "notifications", "battery", "controls"]
    readonly property var order: enabled ? saved : defaults
    property var saved: defaults
    property bool ready: false
    property bool saving: false
    property var previous: defaults

    function commit(next) {
        if (!ready || saving || next.length !== defaults.length || !defaults.every(key => next.includes(key)))
            return false;
        if (next.join() === saved.join())
            return true;
        previous = saved;
        saving = true;
        saved = next;
        file.setText(JSON.stringify(next) + "\n");
        return true;
    }

    FileView {
        id: file
        path: root.path
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                const keys = JSON.parse(text());
                if (!Array.isArray(keys) || !keys.every((key, i) => typeof key === "string" && keys.indexOf(key) === i))
                    throw new Error("expected unique module names");
                const known = keys.filter(key => root.defaults.includes(key));
                root.saved = known.concat(root.defaults.filter(key => !known.includes(key)));
            } catch (error) {
                console.warn("harmony-panel: invalid module order path=" + root.path, error);
                root.saved = root.defaults;
            }
            root.ready = true;
        }
        onLoadFailed: error => {
            root.ready = error === FileViewError.FileNotFound;
            if (!root.ready)
                console.warn("harmony-panel: module order read failed path=" + root.path, FileViewError.toString(error));
        }
        onSaved: root.saving = false
        onSaveFailed: error => {
            console.warn("harmony-panel: module order write failed path=" + root.path, FileViewError.toString(error));
            root.saved = root.previous;
            root.saving = false;
            // FileView caches failed writes. Reload before allowing a retry.
            root.ready = false;
            Qt.callLater(() => file.reload());
        }
    }
}

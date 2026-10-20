pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import "Notifications.js" as Rules

Scope {
    id: root
    // Only the legacy persistent state instantiates this I/O owner. Session-only
    // state leaves its Loader inactive, including when a journal already exists.
    // XDG_RUNTIME_DIR is private to the login and outlives this panel process.
    readonly property string path: Quickshell.env("XDG_RUNTIME_DIR") ? Quickshell.env("XDG_RUNTIME_DIR") + "/harmony-notifications.json" : ""
    property string errorText: ""
    property bool writable: true
    property string lastSaved: ""

    function fail(operation, reason) {
        const message = "harmony-panel notifications: recovery " + operation + " path=" + path + " error=" + reason;
        if (errorText !== message)
            console.warn(message);
        errorText = message;
    }
    function read() {
        if (!path) {
            writable = false;
            fail("read", "XDG_RUNTIME_DIR unavailable");
            return [];
        }
        const text = file.text();
        if (!file.loaded)
            return [];
        const parsed = Rules.recover(text);
        if (parsed.error) {
            // Preserve an unreadable/newer journal instead of overwriting it.
            writable = false;
            fail("read", parsed.error);
            return [];
        }
        lastSaved = text;
        return parsed.entries;
    }
    function save(entries) {
        if (!writable || !path)
            return;
        const checkpoint = Rules.checkpoint(entries);
        if (checkpoint.error) {
            fail("write", checkpoint.error);
            return;
        }
        const text = checkpoint.text;
        if (text !== lastSaved)
            file.setText(text);
        else
            errorText = "";
    }
    FileView {
        id: file
        path: root.path
        preload: false
        printErrors: false
        blockLoading: true
        blockWrites: true
        atomicWrites: true
        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound) {
                root.writable = false;
                root.fail("read", FileViewError.toString(error));
            }
        }
        onSaved: {
            root.lastSaved = file.text();
            root.errorText = "";
        }
        onSaveFailed: error => root.fail("write", FileViewError.toString(error))
    }
}

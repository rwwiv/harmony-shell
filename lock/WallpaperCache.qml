pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

FileView {
    id: root

    property bool enabled: true
    property string source: ""
    property bool lookupFinished: false
    property bool missing: false
    path: enabled ? (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache") + "/harmony/lock/source.jpg" : ""
    preload: true
    watchChanges: true
    printErrors: false

    // A watcher may be installed before the publisher creates the cache directory.
    property Timer retry: Timer {
        interval: 2000
        repeat: true
        running: root.enabled && root.missing
        onTriggered: root.reload()
    }
    onEnabledChanged: {
        if (!enabled) {
            source = "";
            lookupFinished = false;
            missing = false;
        }
    }

    // Snapshot the bytes, not the mutable cache path. Outputs added during a
    // lock still get the same picture even if the wallpaper resident updated it.
    function imageUrl(buffer) {
        const bytes = new Uint8Array(buffer);
        const size = bytes.length;
        if (size < 4 || bytes[0] !== 255 || bytes[1] !== 216
            || bytes[size - 2] !== 255 || bytes[size - 1] !== 217)
            return "";
        return "data:image/jpeg;base64," + Qt.btoa(buffer);
    }

    onFileChanged: reload()
    onLoaded: {
        if (!enabled)
            return;
        missing = false;
        source = imageUrl(data());
        if (!source)
            console.warn("harmony-lock operation=wallpaper-cache result=invalid fallback=neutral");
        lookupFinished = true;
    }
    onLoadFailed: error => {
        if (!enabled)
            return;
        source = "";
        missing = error === FileViewError.FileNotFound;
        lookupFinished = true;
        if (!missing)
            console.warn("harmony-lock operation=wallpaper-cache result=read-failed fallback=neutral");
    }
}

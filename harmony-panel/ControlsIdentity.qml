import QtQuick
import Quickshell
import Quickshell.Io

// Native identity I/O belongs to the shell, not the paint-only Controls menu.
Scope {
    id: root
    readonly property string userName: Quickshell.env("USER") || ""
    property string hostName: ""
    property string hostnamePath: "/etc/hostname"

    FileView {
        path: root.hostnamePath
        preload: true
        watchChanges: true
        printErrors: false
        onLoaded: root.hostName = text().trim()
        onFileChanged: reload()
        onLoadFailed: error => {
            root.hostName = "";
            console.warn("harmony-panel: operation=controls_identity path=" + root.hostnamePath + " reason=load_failed error=" + error);
        }
    }
}

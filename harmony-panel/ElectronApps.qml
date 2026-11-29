import QtQuick
import Quickshell.Io
import "Notifications.js" as Rules

QtObject {
    id: root
    property var apps: []
    property string path: Qt.resolvedUrl("assets/electron-apps.json")

    property FileView file: FileView {
        path: root.path
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                root.apps = Rules.parseElectronApps(text());
            } catch (error) {
                console.warn("Harmony electron apps path=" + root.path + " invalid registry: " + error);
            }
        }
        onLoadFailed: error => console.warn("Harmony electron apps path=" + root.path + " read failed: " + FileViewError.toString(error))
    }
}

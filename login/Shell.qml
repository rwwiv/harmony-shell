pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

Scope {
    id: root
    property bool failed: false
    function fail(reason) {
        if (failed)
            return;
        failed = true;
        console.error("harmony-login operation=start result=failed reason=" + reason);
        Qt.callLater(Qt.quit);
    }
    function loadSession() {
        if (!failed && settings.ready && sessionLoader.status === Loader.Null)
            sessionLoader.setSource(Qt.resolvedUrl("Session.qml"), {
                configuration: settings.configuration
            });
    }
    Component.onCompleted: Qt.callLater(root.loadSession)
    Settings {
        id: settings
        onReadyChanged: if (ready)
            Qt.callLater(root.loadSession)
        onFailed: reason => root.fail(reason)
    }
    Loader {
        id: sessionLoader
        active: !root.failed
        // Load the Wayland surfaces only after system policy has been validated.
        onStatusChanged: if (status === Loader.Error)
            root.fail("Cannot load the login runtime")
    }
    Connections {
        target: sessionLoader.item
        ignoreUnknownSignals: true
        function onFailed(reason) {
            root.fail(reason);
        }
    }
}

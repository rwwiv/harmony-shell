import QtQuick

// Reserve requested geometry, not the popup's temporarily window-clamped paint.
QtObject {
    id: root
    required property var popup
    required property Item host
    required property rect bounds
    property Item registeredHost: null

    // mapToItem doesn't register ancestor motion or entrance translations.
    // Sample only frames the window already renders, never drive an idle timer.
    signal refreshPosition
    property Connections placement: Connections {
        target: root.popup?.visible && root.host ? root.host.Window.window : null
        function onAfterAnimating() {
            root.refreshPosition();
        }
    }

    function sync() {
        const next = popup && popup.visible && host && typeof host.registerPopup === "function" ? host : null;
        if (registeredHost === next)
            return;
        if (registeredHost)
            registeredHost.unregisterPopup(root);
        registeredHost = next;
        if (registeredHost)
            registeredHost.registerPopup(root);
    }
    onHostChanged: sync()
    property Connections lifecycle: Connections {
        target: root.popup
        function onVisibleChanged() {
            root.sync();
        }
    }
    Component.onCompleted: sync()
    Component.onDestruction: {
        if (registeredHost)
            registeredHost.unregisterPopup(root);
    }
}

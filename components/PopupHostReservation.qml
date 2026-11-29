import QtQuick

// Reserve requested geometry, not the popup's temporarily window-clamped paint.
QtObject {
    id: root
    required property var popup
    required property Item host
    required property rect bounds
    property Item registeredHost: null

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

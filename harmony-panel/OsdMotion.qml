import QtQuick

Item {
    id: root

    property bool opened: false
    property bool animationsEnabled: true
    // Hyprland owns both fades, as it does for the launcher. Unmap immediately
    // on logical close so its retained surface image can begin fading out.
    readonly property real amount: opened ? 1 : 0
    property var snapshot: ({
            "kind": "output",
            "level": -1,
            "muted": false,
            "text": ""
        })
    readonly property bool mapped: opened
}

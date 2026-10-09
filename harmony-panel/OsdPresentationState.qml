import QtQuick

OsdMotion {
    id: root

    property var controller: null
    property var screen: null
    property bool available: false
    property bool barVisible: true
    property bool fullscreen: true
    readonly property bool selected: available && controller !== null && screen !== null && controller.targetScreen === screen
    // Historical placement names: both are detached with an 8px gap.
    readonly property bool attached: selected && mapped && barVisible && !fullscreen
    readonly property bool standalone: selected && mapped && (!barVisible || fullscreen)

    opened: selected && controller.shown
    snapshot: controller ? controller.snapshot : ({
            kind: "output",
            level: -1,
            muted: false,
            text: ""
        })
}

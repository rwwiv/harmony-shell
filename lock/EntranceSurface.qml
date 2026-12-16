import QtQuick
import Quickshell
import Quickshell.Wayland
import "../components/auth" as Auth
import "../components/auth/DisplayScale.js" as DisplayScale

// Platform PanelWindow metadata is not exported by Quickshell.
// qmllint disable uncreatable-type unqualified unresolved-type
PanelWindow {
    id: root

    required property url wallpaperSource
    required property real amount
    required property bool complete
    required property var output
    required property date clockDate
    required property bool showPrompt
    required property var scaling
    signal frameSubmitted(bool fullyCovered)
    signal failed

    screen: output
    visible: output !== null
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    focusable: false
    anchors {
        top: true
        right: true
        bottom: true
        left: true
    }
    WlrLayershell.namespace: "harmony-lock-entrance"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}

    Auth.AuthStyle {
        id: appearance
        overWallpaper: true
        sizeScale: DisplayScale.resolve(root.scaling, root.output?.name || "", root.output?.physicalPixelDensity || 0, root.output?.devicePixelRatio || 1, root.devicePixelRatio).factor
    }

    Wallpaper {
        id: wallpaper
        anchors.fill: parent
        source: root.wallpaperSource
        showFallback: false
        opacity: root.amount
        onReadyChanged: if (ready)
            root.contentItem.Window.window?.update()
        onRenderingFailedChanged: if (renderingFailed)
            root.failed()
    }
    Loader {
        anchors.fill: parent
        active: root.showPrompt
        opacity: root.amount
        sourceComponent: EntrancePrompt {
            style: appearance
        }
    }
    LockClock {
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        opacity: root.amount
        now: root.clockDate
        color: appearance.foreground
        Accessible.ignored: true
    }
    Connections {
        target: root.contentItem.Window.window
        property bool finalFrameArmed: false

        function onAfterAnimating() {
            finalFrameArmed = root.complete && wallpaper.ready;
        }
        function onFrameSwapped() {
            if (wallpaper.ready)
                root.frameSubmitted(finalFrameArmed);
        }
    }
    // A last frame explicitly submits opacity 1, even if a frame already
    // rendered when the animation reached its endpoint.
    onCompleteChanged: if (complete)
        contentItem.Window.window?.update()
}

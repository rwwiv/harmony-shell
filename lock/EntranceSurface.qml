import QtQuick
import Quickshell
import Quickshell.Wayland
import "../components/auth" as Auth
import "../harmony-panel/components" as PanelStyle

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
        fontFamily: PanelStyle.PopupStyle.fontFamily
        monospaceFontFamily: PanelStyle.PopupStyle.monospaceFontFamily
        overWallpaper: true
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
        onImageStatusChanged: if (imageStatus === "error")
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
    Auth.AuthClock {
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        opacity: root.amount
        now: root.clockDate
        font.family: appearance.monospaceFontFamily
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

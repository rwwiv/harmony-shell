pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import "../components/auth" as Auth

Item {
    id: root

    required property var controller
    property bool interactive: true
    property bool showHandoffPrompt: false
    required property var style
    property real wallpaperDitherStrength: 1.25
    property bool wallpaperEnabled: true
    property bool wallpaperTiming: false
    property url wallpaperSource
    readonly property string wallpaperImageStatus: wallpaper.imageStatus
    readonly property bool wallpaperEffectsReady: wallpaper.ready
    readonly property bool wallpaperShaderFailed: wallpaper.renderingFailed
    property date clockDate: new Date(NaN)

    function clearDraft() {
        scene.clearDraft();
        scene.closeMenus();
    }
    function focusInput() {
        if (interactive && !showHandoffPrompt)
            scene.focusInput();
    }

    onInteractiveChanged: {
        clearDraft();
        if (interactive)
            Qt.callLater(focusInput);
    }
    onShowHandoffPromptChanged: if (!showHandoffPrompt)
        Qt.callLater(focusInput)

    Wallpaper {
        id: wallpaper

        anchors.fill: parent
        ditherStrength: root.wallpaperDitherStrength
        reportTiming: root.wallpaperTiming
        source: root.wallpaperEnabled ? root.wallpaperSource : ""
        tint: root.style.background
    }
    Auth.AuthScene {
        id: scene

        anchors.fill: parent
        backgroundVisible: false
        controller: root.controller
        enabled: visible
        credentialSubmitReady: root.controller.submitReady
        fingerprintIndicator: root.interactive && root.controller.fingerprintHint.length > 0 ? readerIndicator : null
        secondaryActionText: root.controller.retryAvailable ? "Retry password" : ""
        style: root.style
        visible: root.interactive && !root.showHandoffPrompt

        onSecondaryActionRequested: {
            root.clearDraft();
            root.controller.retryPassword();
        }
    }
    Loader {
        anchors.fill: parent
        active: root.showHandoffPrompt
        sourceComponent: EntrancePrompt {
            style: root.style
        }
    }
    Auth.AuthClock {
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        now: root.clockDate
        font.family: root.style.monospaceFontFamily
        color: root.style.foreground
    }
    Component {
        id: readerIndicator

        FingerprintIcon {
            style: root.style
            hint: root.controller.fingerprintHint
            color: root.controller.fingerprintHintError ? style.error : style.secondary
        }
    }
}

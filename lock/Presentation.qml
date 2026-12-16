pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import "../components/auth" as Auth

Item {
    id: root

    required property var controller
    property bool interactive: true
    required property var style
    property real wallpaperDitherStrength: 1.25
    property bool wallpaperEnabled: true
    property int wallpaperGeneration: 0

    function clearDraft() {
        scene.clearDraft();
        scene.closeMenus();
    }
    function focusInput() {
        if (interactive)
            scene.focusInput();
    }

    onInteractiveChanged: {
        clearDraft();
        if (interactive)
            Qt.callLater(focusInput);
    }

    Wallpaper {
        anchors.fill: parent
        ditherStrength: root.wallpaperDitherStrength
        // A new Image request follows the existing path on each lock, without
        // querying a provider, reading history or capturing desktop contents.
        source: root.wallpaperEnabled ? Qt.resolvedUrl("file:" + Quickshell.env("HOME") + "/.config/wallpaper").toString() + "?lock=" + root.wallpaperGeneration : ""
        tint: root.style.background
    }
    Auth.AuthScene {
        id: scene

        anchors.fill: parent
        backgroundVisible: false
        controller: root.controller
        enabled: root.interactive
        fingerprintIndicator: root.controller.fingerprintHint.length > 0 ? readerIndicator : null
        secondaryActionText: root.controller.retryAvailable ? "Retry password" : root.controller.passwordAvailable ? "Use password" : ""
        style: root.style
        visible: root.interactive

        onSecondaryActionRequested: {
            root.clearDraft();
            if (root.controller.retryAvailable)
                root.controller.retryPassword();
            else
                root.controller.usePassword();
        }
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

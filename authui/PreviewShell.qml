pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell

Scope {
    AuthStyle {
        id: theme
    }
    PreviewController {
        id: preview
    }
    FloatingWindow {
        id: window
        title: "Harmony greeter · design preview"
        color: theme.background
        visible: true
        implicitWidth: 1100
        implicitHeight: 740
        minimumSize: Qt.size(460, 420)
        property bool gallery: false
        property bool showBounds: false
        property bool cleanPreview: false
        property bool previousFullscreen: false
        property string startupVariant: "pulse"
        property string statusPlacement: "lower"
        readonly property var statusPlacements: [
            {
                label: "Status with controls",
                value: "lower"
            },
            {
                label: "Status by icon",
                value: "identity"
            }
        ]
        readonly property var startupVariants: [
            {
                label: "Small pulse",
                value: "pulse"
            },
            {
                label: "Inline activity",
                value: "inline"
            },
            {
                label: "Fine line",
                value: "line"
            }
        ]
        onClosed: Qt.quit()
        onGalleryChanged: scene.resetView()
        function toggleCleanPreview() {
            scene.closeMenus();
            if (cleanPreview) {
                cleanPreview = false;
                fullscreen = previousFullscreen;
            } else {
                previousFullscreen = fullscreen;
                cleanPreview = true;
                fullscreen = true;
            }
            Qt.callLater(scene.focusInput);
        }
        onFullscreenChanged: {
            // A compositor-operated fullscreen exit also restores the tools.
            if (cleanPreview && !fullscreen) {
                cleanPreview = false;
                Qt.callLater(scene.focusInput);
            }
        }
        ColumnLayout {
            anchors.fill: parent
            spacing: 0
            Rectangle {
                Layout.fillWidth: true
                visible: !window.cleanPreview
                implicitHeight: toolbar.implicitHeight + 16
                color: theme.surface
                Flow {
                    id: toolbar
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 8
                    spacing: 8
                    AuthButton {
                        style: theme
                        text: "Scene"
                        selected: !window.gallery
                        onClicked: window.gallery = false
                    }
                    AuthButton {
                        style: theme
                        text: "Components"
                        selected: window.gallery
                        onClicked: window.gallery = true
                    }
                    AuthChoice {
                        style: theme
                        options: preview.scenarios
                        selectedValue: preview.scenario
                        accessibleLabel: "Preview scenario"
                        implicitWidth: theme.fieldWidth
                        enabled: !window.gallery
                        onChosen: value => preview.selectScenario(value)
                    }
                    AuthButton {
                        style: theme
                        text: theme.light ? "Light" : "Dark"
                        onClicked: theme.light = !theme.light
                    }
                    AuthChoice {
                        style: theme
                        options: window.startupVariants
                        selectedValue: window.startupVariant
                        displayText: "Startup: " + window.startupVariants.find(option => option.value === window.startupVariant).label
                        accessibleLabel: "Startup indicator study"
                        implicitWidth: theme.fieldWidth
                        onChosen: value => {
                            window.startupVariant = value;
                            if (!window.gallery && !preview.startup)
                                preview.advance();
                        }
                    }
                    AuthButton {
                        style: theme
                        text: "Caps Lock"
                        selected: preview.capsLock
                        onClicked: preview.capsLock = !preview.capsLock
                    }
                    AuthChoice {
                        style: theme
                        options: window.statusPlacements
                        selectedValue: window.statusPlacement
                        implicitWidth: theme.fieldWidth
                        readonly property bool inlineStartup: preview.startup && window.startupVariant === "inline"
                        displayText: inlineStartup ? "Inline: status with controls" : window.statusPlacements.find(option => option.value === window.statusPlacement).label
                        accessibleLabel: inlineStartup ? "Inline activity keeps its status with the lower controls" : "Status placement study"
                        enabled: !window.gallery && !inlineStartup
                        onChosen: value => window.statusPlacement = value
                    }
                    AuthButton {
                        style: theme
                        text: "Bounds"
                        selected: window.showBounds
                        onClicked: window.showBounds = !window.showBounds
                    }
                    AuthButton {
                        style: theme
                        text: "Motion"
                        selected: theme.motionEnabled
                        onClicked: theme.motionEnabled = !theme.motionEnabled
                    }
                    AuthButton {
                        style: theme
                        text: "Art fallback"
                        selected: preview.missingArt
                        onClicked: preview.missingArt = !preview.missingArt
                    }
                    AuthButton {
                        style: theme
                        text: "Mark: " + theme.markSize
                        onClicked: theme.markSize = theme.markSize === 64 ? 48 : theme.markSize === 48 ? 40 : 64
                    }
                    AuthButton {
                        style: theme
                        text: "Field: " + theme.fieldWidth
                        onClicked: theme.fieldWidth = theme.fieldWidth === 264 ? 240 : theme.fieldWidth === 240 ? 224 : 264
                    }
                    AuthButton {
                        style: theme
                        text: "Demo retry"
                        enabled: !window.gallery
                        onClicked: preview.reject()
                    }
                    AuthButton {
                        style: theme
                        text: "Demo next phase"
                        enabled: !window.gallery
                        onClicked: preview.advance()
                    }
                    AuthButton {
                        style: theme
                        text: "Reset"
                        onClicked: {
                            galleryView.reset();
                            preview.selectScenario("greeter");
                        }
                    }
                }
            }
            Text {
                Layout.fillWidth: true
                visible: !window.cleanPreview
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                Layout.topMargin: 8
                Layout.bottomMargin: 8
                text: "PREVIEW ONLY · Use dummy text. No authentication, keyboard-layout, session or power actions."
                textFormat: Text.PlainText
                color: theme.secondary
                font.pixelSize: theme.quietSize
                wrapMode: Text.Wrap
            }
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                AuthScene {
                    id: scene
                    anchors.fill: parent
                    style: theme
                    controller: preview
                    showBounds: window.showBounds && !window.cleanPreview
                    previewToolsEnabled: true
                    cleanPreview: window.cleanPreview
                    onCleanPreviewRequested: window.toggleCleanPreview()
                    onPreviewPositionRequested: pixels => theme.compositionOffset = Math.round(pixels)
                    onPreviewSpacingRequested: pixels => theme.credentialGap = Math.round(pixels)
                    startupVariant: window.startupVariant
                    statusPlacement: window.statusPlacement
                    visible: !window.gallery
                }
                ComponentGallery {
                    id: galleryView
                    anchors.fill: parent
                    style: theme
                    startupVariants: window.startupVariants
                    visible: window.gallery
                }
            }
            Rectangle {
                Layout.fillWidth: true
                visible: !window.cleanPreview
                implicitHeight: diagnostics.implicitHeight + 16
                color: theme.surface
                Text {
                    id: diagnostics
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 8
                    text: "1:1 logical pixels · Qt DPR " + window.devicePixelRatio.toFixed(2) + " · Screen " + diagnostics.Screen.width + "×" + diagnostics.Screen.height + " logical · Scene " + Math.round(scene.width) + "×" + Math.round(scene.height) + " · Field " + Math.round(scene.fieldBounds.width) + "×" + Math.round(scene.fieldBounds.height) + " · Block center " + Math.round(scene.blockBounds.y + scene.blockBounds.height / 2) + "px / canvas " + Math.round(scene.height / 2) + "px · No fit-to-window scaling"
                    textFormat: Text.PlainText
                    color: theme.secondary
                    font.pixelSize: theme.quietSize
                    wrapMode: Text.Wrap
                }
            }
        }
    }
}

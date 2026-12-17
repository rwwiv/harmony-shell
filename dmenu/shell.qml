pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "components" as Shared
import "components/scheme" as Scheme

Scope {
    id: root
    // Stdin and input-only pickers share the launcher's always-rounded treatment.
    Binding {
        target: Shared.PopupStyle
        property: "roundedCorners"
        value: true
    }
    property var request: null
    property bool finishing: false
    property bool animationsEnabled: true
    readonly property bool scrollTrace: Quickshell.env("QS_SCROLL_TRACE") === "1"

    Component.onCompleted: {
        Quickshell.watchFiles = false;
        if (scrollTrace)
            console.warn("harmony-scroll enabled");
    }

    function finish(accepted, text) {
        if (finishing)
            return;
        finishing = true;
        responseFile.setText(JSON.stringify({
            accepted: accepted,
            text: text
        }));
    }

    FileView {
        id: requestFile
        preload: true
        path: Quickshell.env("QS_DMENU_REQUEST")
        onLoaded: {
            try {
                const input = JSON.parse(text());
                // Only stdin choices or typed text may reach this surface.
                root.request = {
                    options: input.options,
                    inputOnly: input.inputOnly,
                    prompt: input.prompt,
                    width: input.width,
                    minHeight: input.minHeight,
                    maxHeight: input.maxHeight,
                    palette: input.palette
                };
            } catch (error) {
                console.error("qs-dmenu: invalid request JSON:", error);
                Qt.quit();
            }
        }
        onLoadFailed: error => {
            console.error("qs-dmenu: request load failed:", error);
            Qt.quit();
        }
    }

    FileView {
        id: responseFile
        preload: false
        path: Quickshell.env("QS_DMENU_RESPONSE")
        atomicWrites: true
        onSaved: Qt.quit()
        onSaveFailed: error => {
            console.error("qs-dmenu: response write failed:", error);
            Qt.quit();
        }
    }

    Loader {
        active: root.request !== null
        sourceComponent: PanelWindow {
            id: window
            WlrLayershell.namespace: "qs-dmenu"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            implicitWidth: surface.implicitWidth
            implicitHeight: surface.implicitHeight
            mask: Region {
                item: surface.card
            }

            HyprlandFocusGrab {
                windows: [window]
                active: window.visible && !root.finishing
                onCleared: root.finish(false, "")
            }

            PickerSurface {
                id: surface
                anchors.fill: parent
                request: root.request
                lightScheme: Scheme.ColorScheme.light
                animationsEnabled: root.animationsEnabled
                scrollTrace: root.scrollTrace
                availableWidth: window.screen.width
                availableHeight: window.screen.height
                enabled: !root.finishing
                onChosen: text => root.finish(true, text)
                onCancelled: root.finish(false, "")
            }
        }
    }
}

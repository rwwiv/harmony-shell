pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "components" as Shared
import "components/scheme" as Scheme
import "Applications.js" as Applications
import "Icons.js" as Icons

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
    readonly property var applications: request && request.apps ? Applications.rows(DesktopEntries.applications.values, icon => Icons.resolve(icon, name => Quickshell.iconPath(name, true), request.looseIcons || {})) : []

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

    function chooseApplication(desktopId) {
        // An entry can disappear while the picker is open. Never substitute
        // another app by looking up its display name.
        if (!applications.some(application => application.desktopId === desktopId)) {
            console.error("qs-dmenu: selected desktop entry is no longer available:", desktopId);
            Qt.quit();
            return;
        }
        finish(true, desktopId);
    }

    FileView {
        id: requestFile
        preload: true
        path: Quickshell.env("QS_DMENU_REQUEST")
        onLoaded: {
            try {
                root.request = JSON.parse(text());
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
                applications: root.applications
                availableWidth: window.screen.width
                availableHeight: window.screen.height
                enabled: !root.finishing
                onChosen: text => root.finish(true, text)
                onAppChosen: desktopId => root.chooseApplication(desktopId)
                onCancelled: root.finish(false, "")
            }
        }
    }
}

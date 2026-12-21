pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "components" as Shared
import "components/PopupPalette.js" as Palette
import "components/scheme" as Scheme
import "dev/preview" as Preview

// Source-only: there is no portal connection or sharing action.
ShellRoot {
    id: root
    readonly property bool mock: Quickshell.env("HARMONY_SHARE_PICKER_MOCK") === "1"
    property ShellScreen targetScreen: null
    readonly property var windows: mock ? [
        {title: "Harmony Shell", detail: "Editor", aspect: 0.8},
        {title: "Project notes", detail: "Browser", aspect: 1.7},
        {title: "Terminal", detail: "", aspect: 0.9}
    ] : ToplevelManager.toplevels.values.map(window => ({
        source: window,
        title: window.title || window.appId || "Untitled window",
        detail: window.title && window.appId !== window.title ? window.appId : ""
    }))
    readonly property var monitors: mock ? [
        {title: "eDP-1", detail: "1920 × 1200", aspect: 1.6},
        {title: "DP-1", detail: "1440 × 2560", aspect: 0.5625}
    ] : Quickshell.screens.map(screen => ({
        source: screen,
        title: screen.name,
        detail: `${screen.width} × ${screen.height} logical`,
        aspect: screen.width > 0 && screen.height > 0 ? screen.width / screen.height : 1.6
    }))

    Component.onCompleted: {
        Quickshell.watchFiles = false;
        if (mock)
            return;
        const screens = Quickshell.screens;
        const focused = Hyprland.focusedMonitor?.name;
        targetScreen = screens.find(screen => screen.name === focused) ?? screens[0] ?? null;
        if (targetScreen) {
            host.setSource("dev/preview/SharePickerLayer.qml", {targetScreen, picker});
        } else {
            console.error("harmony share picker preview: no display available");
            Qt.callLater(() => Qt.exit(1));
        }
    }

    Binding {
        target: Shared.PopupStyle
        property: "palette"
        value: Palette.resolve(Palette.defaults(), !root.mock && Scheme.ColorScheme.light, null)
    }

    Connections {
        target: Quickshell
        function onScreensChanged() {
            if (!root.mock && root.targetScreen && !Quickshell.screens.includes(root.targetScreen))
                Qt.quit();
        }
    }

    Loader {
        id: host
        sourceComponent: root.mock ? mockHost : null
        onStatusChanged: if (status === Loader.Error) {
            console.error("harmony share picker preview: could not load the picker window");
            Qt.callLater(() => Qt.exit(1));
        }
    }

    Component {
        id: mockHost
        Window {
            id: mockWindow
            width: 780
            height: 520
            visible: true
            title: "Harmony Share Picker Preview"
            color: "transparent"
            onClosing: Qt.quit()

            Loader {
                width: mockWindow.width
                height: mockWindow.height
                sourceComponent: picker
            }
        }
    }

    Component {
        id: picker
        Preview.SharePickerView {
            windows: root.windows
            monitors: root.monitors
            mock: root.mock
            onCancelled: Qt.quit()
            onConfirmed: (kind, position) => {
                console.info(`harmony share picker preview: selected ${kind} ${position}; nothing shared`);
                Qt.quit();
            }
        }
    }
}

pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "harmony-panel" as Panel
import "harmony-panel/components/PopupPalette.js" as Palette
import "harmony-panel/components/motion" as Motion

// Source-only shared backend. No panel, shortcut registration or automatic capture.
ShellRoot {
    id: root
    Component.onCompleted: Quickshell.watchFiles = false

    Panel.PanelSettings {
        id: settings
    }
    Panel.CompositorIntegration {
        id: desktop
        compositor: settings.snapshot.compositor
    }
    Panel.ScreenshotService {
        id: service
        helperDirectory: Quickshell.shellPath("harmony-panel")
    }
    Panel.ScreenshotLauncher {
        id: selector
        entrypointPath: Quickshell.shellPath("screenshot.qml")
        screenshotService: service
        compositor: desktop.compositor
        palette: Palette.resolve(settings.snapshot.appearance.popup, false, null)
        animationsEnabled: Motion.MotionPreference.animationsEnabled
        onSaved: result => previewHost.present(result)
        onFinished: success => {
            if (!success && previewEnabled)
                previewHost.reportError("Screenshot failed", errorText);
        }
    }
    Panel.ScreenshotPreview {
        id: previewHost
        screenshotService: service
        focusedScreen: desktop.focusedOutput
        animationsEnabled: selector.animationsEnabled
        suppressed: !selector.previewEnabled
    }

    function display(): bool {
        const name = desktop.hyprland ? desktop.focusedOutput : Quickshell.screens[0]?.name;
        return !!name && selector.open(name);
    }
    IpcHandler {
        target: "screenshotPreview"
        function status(): string {
            return JSON.stringify({backend: "shared", listenerReady: service.ready,
                workerReady: selector.ready, busy: selector.busy, preview: selector.previewEnabled,
                error: selector.errorText || service.errorText});
        }
        function capture(): bool {
            return desktop.hyprland ? selector.open() : root.display();
        }
        function captureDisplay(): bool {
            return root.display();
        }
        function preview(enabled: bool): bool {
            if (selector.busy)
                return false;
            selector.previewEnabled = enabled;
            return true;
        }
    }
}

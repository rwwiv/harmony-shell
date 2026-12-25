import QtQuick
import Quickshell
import "harmony-panel" as Panel
import "harmony-panel/components" as Shared

ShellRoot {
    Panel.PanelSettings {}
    Panel.ScreenshotSurface {
        id: capture
        helperPath: String(Quickshell.env("HARMONY_SCREENSHOT_HELPER") || "")
        onSaved: result => console.info("HARMONY_SCREENSHOT_RESULT " + JSON.stringify({
                version: 2,
                staged: true,
                path: result.path,
                warning: result.warning,
                screenName: result.screenName
            }))
        // Let the result/cleanup handoff finish before terminating the worker.
        onFinished: success => Qt.callLater(() => Qt.exit(success ? 0 : 1))
    }
    Component.onCompleted: {
        try {
            const palette = JSON.parse(String(Quickshell.env("HARMONY_CAPTURE_PALETTE") || "null"));
            if (!palette || !palette.text || !palette.surface || !palette.accent)
                throw new Error("The panel did not provide a valid capture palette");
            if (!capture.helperPath)
                throw new Error("The panel did not provide the screenshot helper path");
            if (!Quickshell.env("HARMONY_SCREENSHOT_SOCKET"))
                throw new Error("The panel did not provide the screenshot listener socket");
            Shared.PopupStyle.palette = palette;
            if (!capture.open())
                throw new Error("Screen capture rejected startup");
        } catch (error) {
            console.error("harmony screenshot: runner initialization failed:", String(error));
            Qt.callLater(() => Qt.exit(1));
        }
    }
}

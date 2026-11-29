import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root

    // Voxtype 1.1.0's custom-package interface, supplied by OsdSurface.qml.
    property string daemonState: "idle"
    property var audio: null
    property var theme: null
    property var ring: []
    property string settingsPath: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/harmony/settings.json"
    property bool roundedCorners: true
    property color surfaceColor: "#211e1b"
    property color edgeColor: "#b4bdc3"
    readonly property var hostWindow: QsWindow.window
    readonly property real devicePixelRatio: hostWindow ? hostWindow.devicePixelRatio : 2
    readonly property real sizeScale: Number.isFinite(devicePixelRatio) && devicePixelRatio > 0
        ? Math.max(1, Math.min(1.25, Math.sqrt(2 / devicePixelRatio))) : 1
    readonly property bool capturing: daemonState === "recording" || daemonState === "streaming"

    // Project palette RGB only; material alpha is independent of popup opacity.
    // Keep the legacy corner property; the approved strip is always pill-shaped.
    function loadSettings(text) {
        roundedCorners = true;
        surfaceColor = "#211e1b";
        edgeColor = "#b4bdc3";
        try {
            const parsed = JSON.parse(text);
            const appearance = parsed && parsed.appearance;
            if (!appearance || typeof appearance !== "object") return;
            if (typeof appearance.roundedCorners === "boolean")
                roundedCorners = appearance.roundedCorners;
            const color = appearance.popup && appearance.popup.surface && appearance.popup.surface.color;
            if (color !== undefined && color !== null) {
                if (typeof color === "string" && /^#[0-9a-fA-F]{6}$/.test(color))
                    surfaceColor = color;
                else
                    console.warn("Harmony Voxtype OSD: invalid popup surface color in", settingsPath);
            }
            const edge = appearance.popup && appearance.popup.edge && appearance.popup.edge.color;
            if (edge !== undefined && edge !== null) {
                if (typeof edge === "string" && /^#[0-9a-fA-F]{6}$/.test(edge))
                    edgeColor = edge;
                else
                    console.warn("Harmony Voxtype OSD: invalid popup edge color in", settingsPath);
            }
        } catch (error) {
            console.warn("Harmony Voxtype OSD: invalid settings JSON in", settingsPath);
        }
    }

    FileView {
        path: root.settingsPath
        watchChanges: true
        printErrors: false
        onLoaded: root.loadSettings(text())
        onFileChanged: reload()
        onLoadFailed: {
            root.roundedCorners = true;
            root.surfaceColor = "#211e1b";
            root.edgeColor = "#b4bdc3";
            console.warn("Harmony Voxtype OSD: cannot read settings; using defaults:", root.settingsPath);
        }
    }

    function resetAudio() {
        ring = [];
        staleAudio.stop();
    }

    onDaemonStateChanged: resetAudio()
    onAudioChanged: resetAudio()

    // A stalled stream must not leave a frozen recording waveform behind.
    Timer {
        id: staleAudio
        interval: 250
        onTriggered: root.ring = []
    }

    Connections {
        target: root.audio
        function onFrameReceived(peak, rms, vad, tsMs) {
            if (!root.capturing) return;
            const next = root.ring.slice(-299);
            next.push(Number.isFinite(peak) ? Math.max(0, Math.min(1, peak)) : 0);
            root.ring = next;
            staleAudio.restart();
        }
        function onDisconnected() { root.resetAudio(); }
    }

    HarmonyStrip {
        objectName: "harmonyVoxtypeStrip"
        x: (root.width - width) / 2
        y: {
            const available = Math.max(0, root.height - height);
            const inset = Math.min(8, Math.floor(available / 2));
            // Clear the 38px bar, 8px window gap, and 48px of window content.
            // Both surface sizes share the recording strip's vertical center.
            const center = 38 + 8 + (48 + 22) * root.sizeScale;
            return Math.max(inset, Math.min(available - inset, Math.round(center - height / 2)));
        }
        sizeScale: root.sizeScale
        roundedCorners: root.roundedCorners
        surfaceColor: root.surfaceColor
        edgeColor: root.edgeColor
        daemonState: root.daemonState
        samples: root.ring
    }
}

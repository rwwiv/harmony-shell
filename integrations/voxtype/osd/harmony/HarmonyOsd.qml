import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root

    // Voxtype's custom-package interface, supplied by OsdSurface.qml.
    property string daemonState: "idle"
    property var audio: null
    property var theme: null
    property bool animationsEnabled: true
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
    // Voxtype keeps the custom item loaded on inactive outputs and during exit.
    readonly property bool mapped: visible && hostWindow !== null && hostWindow.visible
    readonly property bool shown: mapped && (!("shown" in hostWindow) || hostWindow.shown)
    readonly property bool listening: capturing && shown
    // The raw outcome can be stale, suppressed or arrive before idle. Only
    // OsdSurface's admitted flash owns result visibility and hold duration.
    readonly property var flash: hostWindow && "flash" in hostWindow ? hostWindow.flash : null

    // Keep the last presentation through the host's exit fade. Its flash
    // can clear before shown changes, so idle alone isn't a new presentation.
    readonly property var presentation: {
        if (!mapped) return { state: "idle", flash: null };
        if (!shown) return null;
        if (capturing) return { state: daemonState, flash: null };
        if (flash || daemonState === "transcribing") return { state: daemonState, flash: flash };
        return null;
    }
    property var displayed: null
    onPresentationChanged: if (presentation) displayed = presentation
    Component.onCompleted: displayed = presentation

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
    onListeningChanged: resetAudio()

    // A stalled stream must not leave a frozen recording waveform behind.
    Timer {
        id: staleAudio
        interval: 250
        onTriggered: root.ring = []
    }

    Connections {
        target: root.listening ? root.audio : null
        function onFrameReceived(peak, rms, vad, tsMs) {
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
        daemonState: root.displayed ? root.displayed.state : "idle"
        flash: root.displayed ? root.displayed.flash : null
        animationsEnabled: root.animationsEnabled
        samples: root.ring
    }
}

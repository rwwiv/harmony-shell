import QtQuick
import Quickshell

Item {
    id: root

    // Voxtype's custom-package interface, supplied by OsdSurface.qml.
    property string daemonState: "idle"
    property var audio: null
    property var theme: null
    property bool animationsEnabled: true
    property var ring: []
    property color surfaceColor: "#21201f"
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
    function popupColor(value, fallback, role, path) {
        if (value === undefined || value === null)
            return fallback;
        if (typeof value === "string" && /^#[0-9a-fA-F]{6}$/.test(value))
            return value;
        console.warn("Harmony Voxtype OSD: invalid popup " + role + " color in", path);
        return fallback;
    }

    function loadSettings(settings, path) {
        const popup = settings.appearance?.popup;
        surfaceColor = popupColor(popup?.surface?.color, "#21201f", "surface", path);
        edgeColor = popupColor(popup?.edge?.color, "#b4bdc3", "edge", path);
    }

    SettingsFile {
        onLoaded: (settings, path) => root.loadSettings(settings, path)
        onFailed: (path, reason) => console.warn("Harmony Voxtype OSD: settings path=" + path, reason)
        onMissing: path => root.loadSettings({}, path)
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
        surfaceColor: root.surfaceColor
        edgeColor: root.edgeColor
        daemonState: root.displayed ? root.displayed.state : "idle"
        flash: root.displayed ? root.displayed.flash : null
        animationsEnabled: root.animationsEnabled
        samples: root.ring
    }
}

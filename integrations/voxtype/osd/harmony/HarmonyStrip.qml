pragma ComponentBehavior: Bound
import QtQuick

Rectangle {
    id: root

    property string daemonState: "idle"
    property var samples: []
    property real sizeScale: 1
    property bool roundedCorners: true
    property color surfaceColor: "#211e1b"
    property color edgeColor: "#b4bdc3"
    property bool animationsEnabled: true
    // Synchronized with Harmony's PanelStyle/PopupStyle; no panel dependency.
    readonly property real osdSurfaceOpacity: 0.75
    readonly property real osdSurfaceDarkening: 1.18
    readonly property real osdBorderWidth: 1
    readonly property real launcherEdgeOpacity: 0.10
    // Match PopupStyle.translucent's color conversion before replacing alpha.
    readonly property color darkenedSurface: Qt.color(Qt.darker(surfaceColor, osdSurfaceDarkening))
    readonly property bool capturing: daemonState === "recording" || daemonState === "streaming"
    readonly property bool transcribing: daemonState === "transcribing"
    readonly property real waveformFadeWidth: 20 * sizeScale

    width: (transcribing ? 64 : 300) * sizeScale
    height: (transcribing ? 32 : 44) * sizeScale
    Behavior on width {
        enabled: root.animationsEnabled
        NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
    }
    Behavior on height {
        enabled: root.animationsEnabled
        NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
    }
    radius: height / 2
    Behavior on radius {
        enabled: root.animationsEnabled
        NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
    }
    color: Qt.rgba(darkenedSurface.r, darkenedSurface.g, darkenedSurface.b, osdSurfaceOpacity)
    border.width: osdBorderWidth
    border.color: Qt.rgba(edgeColor.r, edgeColor.g, edgeColor.b, launcherEdgeOpacity)

    // Compress linear peaks so quiet speech remains visible without increasing
    // the strip's maximum excursion. Silence retains a one-pixel baseline.
    function amplitude(peak) {
        return Number.isFinite(peak) ? Math.min(1, 2 * Math.sqrt(Math.max(0, Math.min(1, peak)))) : 0;
    }

    function edgeOpacity(position, span) {
        return Math.max(0, Math.min(1, Math.min(position, span - position) / waveformFadeWidth));
    }

    Canvas {
        id: waveform
        x: 16 * root.sizeScale
        y: (parent.height - height) / 2
        width: parent.width - 2 * x
        height: 28 * root.sizeScale
        visible: root.capturing
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onVisibleChanged: requestPaint()
        Component.onCompleted: requestPaint()

        Connections {
            target: root
            function onSamplesChanged() { waveform.requestPaint(); }
        }

        onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            ctx.fillStyle = "#e0e0e0";
            // Three seconds at the bridge's 100 Hz. Unfilled history is silent.
            const columns = Math.max(1, Math.floor(width / (3 * root.sizeScale)));
            const pad = 300 - root.samples.length;
            for (let column = 0; column < columns; column++) {
                const start = Math.floor(column * 300 / columns) - pad;
                const end = Math.floor((column + 1) * 300 / columns) - pad;
                let peak = 0;
                for (let sample = Math.max(0, start); sample < Math.min(end, root.samples.length); sample++) {
                    const value = root.samples[sample];
                    if (Number.isFinite(value)) peak = Math.max(peak, Math.min(1, value));
                }
                const barHeight = Math.max(root.sizeScale, root.amplitude(peak) * height);
                // Fade ink alpha only; never paint over the translucent surface.
                ctx.globalAlpha = root.edgeOpacity((column + 0.5) * width / columns, width);
                ctx.fillRect(column * width / columns, (height - barHeight) / 2,
                    root.sizeScale, barHeight);
            }
            ctx.globalAlpha = 1;
        }
    }

    Row {
        anchors.centerIn: parent
        spacing: 6 * root.sizeScale
        visible: root.daemonState === "transcribing"
        Repeater {
            model: 3
            Rectangle {
                id: dot
                required property int index
                width: 3 * root.sizeScale
                height: width
                radius: width / 2
                color: "#e0e0e0"
                opacity: root.animationsEnabled ? 0.35 : [0.45, 1, 0.45][index]
                SequentialAnimation on opacity {
                    running: root.visible && root.animationsEnabled && root.daemonState === "transcribing"
                    loops: Animation.Infinite
                    PauseAnimation { duration: dot.index * 120 }
                    NumberAnimation { to: 1; duration: 300 }
                    NumberAnimation { to: 0.35; duration: 300 }
                    PauseAnimation { duration: (2 - dot.index) * 120 + 240 }
                }
            }
        }
    }
}

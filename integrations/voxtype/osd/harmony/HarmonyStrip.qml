pragma ComponentBehavior: Bound
import QtQuick

Rectangle {
    id: root

    property string daemonState: "idle"
    property var flash: null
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
    readonly property bool showingDots: transcribing || flash !== null
    readonly property color dotColor: !flash ? "#e0e0e0"
        : flash.kind === "ok" ? "#4dd973"
        : flash.kind === "empty" || flash.kind === "no_speech" ? "#f2cc4d" : "#f2594d"
    readonly property real waveformFadeWidth: 20 * sizeScale

    visible: capturing || showingDots
    property real compactness: showingDots ? 1 : 0
    Behavior on compactness {
        enabled: root.animationsEnabled
        NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
    }
    readonly property real shift: animationsEnabled ? compactness : showingDots ? 1 : 0
    width: (300 + (64 - 300) * shift) * sizeScale
    height: (44 + (32 - 44) * shift) * sizeScale
    radius: height / 2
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

    property real glow: 0
    onAnimationsEnabledChanged: if (!animationsEnabled) pulse.complete()
    onFlashChanged: {
        if (flash && animationsEnabled)
            pulse.restart();
        else
            pulse.stop();
    }
    SequentialAnimation on glow {
        id: pulse
        running: false
        NumberAnimation { from: 0; to: 1; duration: 140 }
        NumberAnimation { to: 0; duration: 300 }
    }

    // Standalone copy of components/auth/StartupIndicator.qml's activity dots.
    Row {
        anchors.centerIn: parent
        spacing: 6 * root.sizeScale
        visible: root.showingDots
        Repeater {
            model: 3
            Rectangle {
                id: dot
                required property int index
                property real phaseOpacity: 0.35
                width: 6 * root.sizeScale
                height: width
                radius: width / 2
                color: root.dotColor
                opacity: root.flash ? 1 : root.animationsEnabled ? phaseOpacity : index === 1 ? 1 : 0.45
                Rectangle {
                    anchors.centerIn: parent
                    width: dot.width * 2
                    height: width
                    radius: width / 2
                    color: dot.color
                    opacity: root.flash && root.animationsEnabled ? 0.25 * root.glow : 0
                }
                SequentialAnimation on phaseOpacity {
                    running: dot.visible && root.animationsEnabled && !root.flash
                    onStopped: dot.phaseOpacity = 0.35
                    loops: Animation.Infinite
                    PauseAnimation { duration: dot.index * 120 }
                    NumberAnimation { to: 1; duration: 300; easing.type: Easing.Linear }
                    NumberAnimation { to: 0.35; duration: 300; easing.type: Easing.Linear }
                    PauseAnimation { duration: (2 - dot.index) * 120 + 240 }
                }
            }
        }
    }
}

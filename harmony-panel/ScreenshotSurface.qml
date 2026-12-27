pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "components"
import "components/PanelStyle.js" as Style
import "OsdPlacement.js" as Placement
import "ScreenshotGeometry.js" as Geometry

Scope {
    id: root
    readonly property bool listenerReady: client.ready
    property bool busy: false
    property bool shown: false
    property bool saving: false
    property bool waitingForListener: false
    property bool exportComplete: false
    property var notificationResult: null
    property real flashOpacity: 0
    property var screens: []
    property var windows: []
    property string directory: ""
    readonly property string runtimeDirectory: String(Quickshell.env("XDG_RUNTIME_DIR") || "").replace(/\/+$/, "")
    property string errorText: ""
    property bool profiling: false
    property bool previewEnabled: true
    property string displayName: ""
    property string compositor: "default"
    property bool flashEnabled: false
    property string outlineStyle: "white"
    readonly property color outlineColor: outlineStyle === "accent" ? PopupStyle.accentInk : "#ffffff"
    property real pointerX: 0
    property real pointerY: 0
    property real pressX: 0
    property real pressY: 0
    property bool pressed: false
    property bool dragging: false
    property string selectionMode: "Display"
    property string regionReadoutSide: "above"
    readonly property string readoutScreenName: Geometry.readoutScreenName(screens, selection)
    property int generation: 0
    property var selection: ({
            x: 0,
            y: 0,
            width: 0,
            height: 0
        })
    property double saveStartedAt: 0
    property double pointerUpdatedAt: 0
    property double pointerPendingAt: -1
    property int pointerSequence: 0
    property int pointerFrameCount: 0
    property double pointerFrameTotalMs: 0
    property double pointerFrameMaxMs: 0
    property var sources: []
    property int pendingFrames: 0
    property int directoryRequest: 0
    property int exportRequest: 0
    property double requestedAt: 0
    property double openedAt: 0
    property double prepareStartedAt: 0
    property double prepareFinishedAt: 0
    property double readyAt: 0
    property var prepareTimings: ({})
    property bool startupReported: false
    signal finished(bool success)
    signal saved(var result)
    ElapsedTimer {
        id: pointerClock
    }
    onShownChanged: {
        if (shown)
            outputs.instances.forEach(w => w.selectionTexture.scheduleUpdate());
    }
    Component.onDestruction: {
        if (directory)
            client.request("cleanup", {
                directory: directory
            });
    }

    function open(request) {
        if (busy || prepare.busy)
            return false;
        generation++;
        busy = true;
        profiling = request.profiling;
        previewEnabled = request.preview;
        displayName = request.displayName;
        compositor = request.compositor;
        flashEnabled = displayName !== "" && request.flash;
        outlineStyle = request.outlineStyle;
        requestedAt = request.requestedAt;
        errorText = "";
        pointerFrameCount = 0;
        pointerFrameTotalMs = 0;
        pointerFrameMaxMs = 0;
        pointerPendingAt = -1;
        pointerClock.restart();
        openedAt = Date.now();
        startupReported = false;
        prepareTimings = ({});
        prepareStartedAt = Date.now();
        deadline.interval = 15000;
        deadline.restart();
        if (!desktop.captureSnapshotCommand.length)
            freezeOutputs();
        else if (!prepare.open())
            fail("Could not start screenshot preparation");
        return true;
    }

    function freezeOutputs() {
        prepareFinishedAt = Date.now();
        const available = Quickshell.screens.slice();
        const selected = displayName ? available.filter(screen => screen.name === displayName) : available;
        if (selected.length === 0) {
            fail(displayName ? "Display unavailable for screenshot: " + displayName : "No displays available for screenshot");
            return;
        }
        screens = selected;
        deadline.interval = 5000;
        deadline.restart();
    }

    function close(success = true) {
        if (!busy)
            return;
        const notification = success ? notificationResult : null;
        notificationResult = null;
        if (pointerFrameCount > 0)
            console.info("harmony screenshot: pointer_frames", "samples=" + pointerFrameCount, "eventToSubmitMeanMs=" + (pointerFrameTotalMs / pointerFrameCount).toFixed(1), "eventToSubmitMaxMs=" + pointerFrameMaxMs);
        outputs.instances.forEach(output => {
            if (output.pendingMotionSamples.length)
                console.info("harmony screenshot: pointer_cadence", "output=" + output.screen.name, "samples=" + output.motionFrameCount, "intervalP50Ms=" + percentile(output.frameIntervals, 0.5), "intervalP95Ms=" + percentile(output.frameIntervals, 0.95), "pendingP50Ms=" + percentile(output.pendingMotionSamples, 0.5), "pendingP95Ms=" + percentile(output.pendingMotionSamples, 0.95), "renderFrames=" + output.renderFrameCount, "renderP50Ms=" + percentile(output.renderIntervals, 0.5), "renderP95Ms=" + percentile(output.renderIntervals, 0.95));
        });
        generation++;
        deadline.stop();
        prepare.cancel();
        exportComplete = false;
        flash.stop();
        flashOpacity = 0;
        directoryRequest = 0;
        exportRequest = 0;
        busy = false;
        shown = false;
        pressed = false;
        dragging = false;
        screens = [];
        windows = [];
        sources = [];
        saving = false;
        waitingForListener = false;
        if (directory) {
            client.request("cleanup", {
                directory: directory
            });
            directory = "";
        }
        finished(success);
        // Let the capture windows unmap before handing the notice to the
        // detached helper. The image is already saved, even if handoff fails.
        if (notification)
            Qt.callLater(() => root.notifySaved(notification));
    }

    function notifySaved(result) {
        if (!client.request("notify", result))
            console.warn("harmony screenshot: could not queue saved-image notification");
    }

    function fail(message) {
        errorText = message;
        console.error("harmony screenshot:", message);
        close(false);
    }

    function updatePointer(x, y) {
        pointerX = x;
        pointerY = y;
        const screen = screens.find(s => Geometry.contains(s, x, y));
        if (pressed && !dragging && Math.hypot(x - pressX, y - pressY) >= 4) {
            dragging = true;
            regionReadoutSide = y >= pressY ? "above" : "below";
        }
        if (dragging) {
            setSelection(Geometry.region(pressX, pressY, x, y), "Region");
            return;
        }
        if (!screen)
            return;
        const window = windows.find(w => Geometry.contains(w, x, y));
        setSelection(window || {
            x: screen.x,
            y: screen.y,
            width: screen.width,
            height: screen.height
        }, window ? "Window" : "Display");
    }

    function setSelection(rect, mode) {
        // Moving within one target does not invalidate the anchored readout.
        const geometryChanged = selection.x !== rect.x || selection.y !== rect.y || selection.width !== rect.width || selection.height !== rect.height;
        if (!geometryChanged && selectionMode === mode)
            return;
        // With a fixed readout, only visual changes need another frame. Do not
        // count harmless hovering as motion waiting indefinitely to be drawn.
        pointerUpdatedAt = pointerClock.elapsedMs();
        if (pointerPendingAt < 0)
            pointerPendingAt = pointerUpdatedAt;
        pointerSequence++;
        selectionMode = mode;
        if (geometryChanged)
            selection = rect;
    }

    function pointerFrame(output) {
        if (!Geometry.contains(output.screen, pointerX, pointerY)) {
            output.lastPointerFrameAt = -1;
            output.lastRenderFrameAt = -1;
            return;
        }
        if (!shown || saving)
            return;
        const now = pointerClock.elapsedMs();
        if (output.lastRenderFrameAt >= 0) {
            output.renderIntervals[output.renderIntervalCount % 2048] = now - output.lastRenderFrameAt;
            output.renderIntervalCount++;
        }
        output.lastRenderFrameAt = now;
        output.renderFrameCount++;
        if (output.drawnPointerSequence === pointerSequence)
            return;
        output.drawnPointerSequence = pointerSequence;
        const elapsed = now - pointerUpdatedAt;
        pointerFrameCount++;
        pointerFrameTotalMs += elapsed;
        pointerFrameMaxMs = Math.max(pointerFrameMaxMs, elapsed);
        if (pointerPendingAt >= 0)
            output.pendingMotionSamples[output.motionFrameCount % 2048] = now - pointerPendingAt;
        if (output.lastPointerFrameAt >= 0) {
            output.frameIntervals[output.intervalCount % 2048] = now - output.lastPointerFrameAt;
            output.intervalCount++;
        }
        output.motionFrameCount++;
        output.lastPointerFrameAt = now;
        pointerPendingAt = -1;
    }

    function percentile(samples, fraction) {
        if (!samples.length)
            return "none";
        const sorted = samples.slice().sort((a, b) => a - b);
        return sorted[Math.max(0, Math.ceil(sorted.length * fraction) - 1)];
    }

    function framesReady() {
        if (!busy || shown || saving || screens.length === 0 || outputs.instances.length !== screens.length)
            return;
        if (!outputs.instances.every(w => w.copy.hasContent))
            return;
        readyAt = Date.now();
        deadline.stop();
        if (displayName) {
            const screen = screens[0];
            setSelection({
                x: screen.x,
                y: screen.y,
                width: screen.width,
                height: screen.height
            }, "Display");
            reportStartup();
            commit();
            return;
        }
        updatePointer(pointerX, pointerY);
        if (profiling)
            console.info("harmony screenshot profile: selection_ready");
        shown = true;
    }

    function reportStartup() {
        startupReported = true;
        const now = Date.now();
        console.info("harmony screenshot: startup", "mode=" + (displayName ? "display" : "selector"), "totalMs=" + (now - requestedAt), "dispatchMs=" + (openedAt - requestedAt), "prepareMs=" + (prepareFinishedAt - prepareStartedAt), "freezeMs=" + (readyAt - prepareFinishedAt), "readyToFrameCallbackMs=" + (now - readyAt), "prepareStages=" + JSON.stringify(prepareTimings));
    }

    function dimensions() {
        const overlapping = outputs.instances.filter(w => {
            const overlap = Geometry.intersection(selection, w.screen);
            return overlap.width > 0 && overlap.height > 0;
        });
        const scale = overlapping.length ? Math.max(...overlapping.map(w => w.copy.sourceSize.width / w.screen.width)) : 1;
        return Math.max(1, Math.round(selection.width * scale)) + " × " + Math.max(1, Math.round(selection.height * scale));
    }

    function commit() {
        if (!busy || saving || selection.width <= 0 || selection.height <= 0)
            return;
        saving = true;
        saveStartedAt = Date.now();
        if (!runtimeDirectory.startsWith("/")) {
            fail("XDG_RUNTIME_DIR is unavailable");
            return;
        }
        deadline.interval = 5000;
        deadline.restart();
        // A listener reconnect can still overlap a capture.
        waitingForListener = true;
        requestDirectory();
    }

    function requestDirectory() {
        if (!waitingForListener || !client.ready)
            return;
        waitingForListener = false;
        deadline.restart();
        directoryRequest = client.request("prepare", ({}));
        if (!directoryRequest)
            fail("Screenshot listener is unavailable");
    }

    function validDirectory(path) {
        const prefix = runtimeDirectory + "/harmony-screenshot-";
        return runtimeDirectory.startsWith("/") && path.startsWith(prefix) && /^[A-Za-z0-9_-]+$/.test(path.slice(prefix.length));
    }

    function exportFrames() {
        const token = generation;
        sources = [];
        const selected = outputs.instances.filter(w => {
            const overlap = Geometry.intersection(selection, w.screen);
            return overlap.width > 0 && overlap.height > 0;
        });
        pendingFrames = selected.length;
        if (pendingFrames === 0) {
            fail("Selection does not intersect a display");
            return;
        }
        deadline.restart();
        selected.forEach((w, index) => {
            // This frame is only transport to the cropper, not the final image.
            // PNG encoding here blocks QML and compresses a whole output twice.
            const path = directory + "/" + index + ".bmp";
            const descriptor = {
                path: path,
                x: w.screen.x,
                y: w.screen.y,
                width: w.screen.width,
                height: w.screen.height,
                pixelWidth: w.copy.sourceSize.width,
                pixelHeight: w.copy.sourceSize.height
            };
            const accepted = w.copy.grabToImage(result => {
                if (token !== root.generation)
                    return;
                const readbackMs = Date.now() - root.saveStartedAt;
                const encodeStartedAt = Date.now();
                if (!result.saveToFile(path)) {
                    root.fail("Could not save the frozen display frame");
                    return;
                }
                console.info("harmony screenshot: frame_export", "output=" + w.screen.name, "readbackMs=" + readbackMs, "encodeMs=" + (Date.now() - encodeStartedAt));
                root.sources = root.sources.concat([descriptor]);
                root.pendingFrames--;
                if (root.pendingFrames === 0) {
                    // All frozen pixels are now independent of the overlay.
                    // File encoding and clipboard ownership do not need input.
                    root.shown = false;
                    deadline.interval = 30000;
                    deadline.restart();
                    root.exportRequest = client.request("export", {
                        rect: root.selection,
                        sources: root.sources,
                        deferSave: root.previewEnabled
                    });
                    if (!root.exportRequest) {
                        root.fail("Screenshot listener is unavailable");
                    } else if (root.flashEnabled) {
                        // Readback is complete; paint feedback while the listener exports.
                        flash.start();
                    }
                }
            }, Qt.size(Geometry.grabDimension(w.copy.sourceSize.width, w.devicePixelRatio), Geometry.grabDimension(w.copy.sourceSize.height, w.devicePixelRatio)));
            if (!accepted)
                fail("Could not read the frozen display frame");
        });
    }

    SequentialAnimation {
        id: flash
        NumberAnimation {
            target: root
            property: "flashOpacity"
            to: 0.25
            duration: Style.screenshotFlashInDuration
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: root
            property: "flashOpacity"
            to: 0
            duration: Style.screenshotFlashOutDuration
            easing.type: Easing.OutCubic
        }
        onFinished: if (root.exportComplete)
            root.close()
    }
    Timer {
        interval: 30000
        running: root.profiling && root.shown
        onTriggered: root.close()
    }
    Timer {
        id: deadline
        interval: 5000
        onTriggered: {
            if (root.waitingForListener)
                root.fail("Timed out connecting to the screenshot listener");
            else
                root.fail(root.saving ? "Frozen frame export timed out" : "Display capture timed out");
        }
    }
    CompositorIntegration {
        id: desktop
        compositor: root.compositor
    }
    ScreenshotPreparation {
        id: prepare
        source: desktop
        onReady: data => {
            if (!root.busy)
                return;
            root.prepareTimings = data.timings;
            root.windows = data.windows;
            root.pointerX = data.cursor.x;
            root.pointerY = data.cursor.y;
            root.freezeOutputs();
        }
        onFailed: message => root.fail(message)
    }
    ScreenshotClient {
        id: client
        onReadyChanged: root.requestDirectory()
        onFinished: (id, operation, success, data, error) => {
            if (operation === "notify") {
                if (!success)
                    console.warn("harmony screenshot: could not send saved-image notification:", error);
                return;
            }
            if (operation === "prepare") {
                const path = data.directory || "";
                const allocated = success && root.validDirectory(path);
                if (id !== root.directoryRequest) {
                    if (allocated)
                        client.request("cleanup", {directory: path});
                    return;
                }
                root.directoryRequest = 0;
                if (!allocated) {
                    root.fail("Could not create screenshot temporary directory: " + error);
                    return;
                }
                root.directory = path;
                root.exportFrames();
                return;
            }
            if (operation !== "export" || id !== root.exportRequest)
                return;
            root.exportRequest = 0;
            if (!success) {
                root.fail("Could not export screenshot: " + error);
                return;
            }
            try {
                console.info("harmony screenshot: export_complete", "totalMs=" + (Date.now() - root.saveStartedAt), "stages=" + JSON.stringify(data.timings));
                if (root.previewEnabled) {
                    root.saved({
                        path: data.path,
                        warning: data.warning,
                        screenName: root.readoutScreenName
                    });
                } else {
                    root.notificationResult = {path: data.path, warning: data.warning};
                }
                root.exportComplete = true;
                if (!flash.running)
                    root.close();
            } catch (error) {
                root.fail("Invalid screenshot export: " + error);
            }
        }
    }
    Connections {
        target: Quickshell
        function onScreensChanged() {
            if (root.busy)
                root.fail("Display configuration changed during capture");
        }
    }
    Variants {
        id: outputs
        model: root.screens
        onInstancesChanged: Qt.callLater(root.framesReady)
        // qmllint disable uncreatable-type
        PanelWindow {
            id: output
            required property var modelData
            readonly property alias copy: copy
            readonly property alias selectionTexture: selectionTexture
            property int drawnPointerSequence: -1
            property double lastPointerFrameAt: -1
            property int motionFrameCount: 0
            property int intervalCount: 0
            property var frameIntervals: []
            property var pendingMotionSamples: []
            property double lastRenderFrameAt: -1
            property int renderFrameCount: 0
            property int renderIntervalCount: 0
            property var renderIntervals: []
            property bool profileMapped: false
            readonly property var localSelection: Geometry.intersection(root.selection, {
                x: screen.x,
                y: screen.y,
                width: width,
                height: height
            })
            screen: modelData
            visible: true
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "harmony-screenshot"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            anchors {
                top: true
                left: true
                right: true
                bottom: true
            }
            mask: Region {
                item: root.shown ? input : null
            }
            Connections {
                target: output.contentItem.Window.window
                function onFrameSwapped() {
                    if (root.shown && !root.startupReported && output.screen.name === root.readoutScreenName)
                        root.reportStartup();
                    if (root.profiling && !output.profileMapped) {
                        output.profileMapped = true;
                        console.info("harmony screenshot profile: output=" + output.screen.name, "window=" + output.contentItem.Window.window);
                    }
                    root.pointerFrame(output);
                }
            }

            Item {
                anchors.fill: parent
                // Hide the frame on screen without applying opacity to the
                // copy item itself, which is read back even in direct mode.
                opacity: root.shown ? 1 : 0
                ScreencopyView {
                    id: copy
                    anchors.fill: parent
                    captureSource: output.screen
                    live: false
                    paintCursor: false
                    onHasContentChanged: Qt.callLater(root.framesReady)
                    onStopped: if (root.busy && !hasContent)
                        root.fail("Compositor stopped display capture")
                }
            }
            Rectangle {
                anchors.fill: parent
                color: "white"
                opacity: root.flashOpacity
                visible: opacity > 0
            }
            Item {
                id: input
                anchors.fill: parent
                visible: root.shown
                focus: root.shown
                Keys.onEscapePressed: if (!root.saving)
                    root.close()
                Rectangle {
                    anchors.fill: parent
                    color: "#55000000"
                }
                Item {
                    x: output.localSelection.x - output.screen.x
                    y: output.localSelection.y - output.screen.y
                    width: output.localSelection.width
                    height: output.localSelection.height
                    clip: true
                    ShaderEffectSource {
                        id: selectionTexture
                        x: -parent.x
                        y: -parent.y
                        width: output.width
                        height: output.height
                        sourceItem: copy
                        // The source is frozen. Refresh once on reveal, not
                        // through the live-texture path on pointer frames.
                        live: false
                    }
                }
                ScreenshotOutline {
                    x: root.selection.x - output.screen.x
                    y: root.selection.y - output.screen.y
                    width: root.selection.width
                    height: root.selection.height
                    strokeColor: root.outlineColor
                }
                Rectangle {
                    id: readout
                    readonly property real sizeScale: Style.osdSizeScale * Placement.sizeBoost(output.devicePixelRatio, Style.osdReferenceScale, Style.osdMaxSizeBoost)
                    readonly property real horizontalInset: 10 * sizeScale
                    readonly property real outerInset: 8 * sizeScale
                    readonly property var placement: Geometry.readoutPlacement(root.selection, output.screen, width, height, root.selectionMode === "Region", root.regionReadoutSide, 8 * sizeScale, outerInset)
                    visible: root.readoutScreenName === output.screen.name
                    x: placement.x
                    y: placement.y
                    width: Math.min(reading.implicitWidth + 2 * horizontalInset, Math.max(1, output.width - 2 * outerInset))
                    height: 28 * sizeScale
                    radius: height / 2
                    color: PopupStyle.osdSurface
                    border.width: Style.osdBorderWidth
                    border.color: PopupStyle.osdEdge
                    Text {
                        id: reading
                        font.family: PopupStyle.fontFamily
                        x: readout.horizontalInset
                        width: Math.max(1, readout.width - 2 * readout.horizontalInset)
                        height: readout.height
                        verticalAlignment: Text.AlignVCenter
                        text: root.saving ? "Saving…" : root.dimensions()
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: PopupStyle.foreground
                        font.pixelSize: Math.max(1, Math.round(Style.secondarySize * readout.sizeScale))
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: !root.saving
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.CrossCursor
                    onPositionChanged: mouse => root.updatePointer(mouse.x + output.screen.x, mouse.y + output.screen.y)
                    onPressed: mouse => {
                        if (mouse.button === Qt.RightButton) {
                            root.close();
                            return;
                        }
                        root.pressX = mouse.x + output.screen.x;
                        root.pressY = mouse.y + output.screen.y;
                        root.pressed = true;
                        root.dragging = false;
                        root.updatePointer(root.pressX, root.pressY);
                    }
                    onReleased: mouse => {
                        if (mouse.button !== Qt.LeftButton)
                            return;
                        root.updatePointer(mouse.x + output.screen.x, mouse.y + output.screen.y);
                        root.pressed = false;
                        root.commit();
                    }
                }
            }
        }
        // qmllint enable uncreatable-type
    }
}

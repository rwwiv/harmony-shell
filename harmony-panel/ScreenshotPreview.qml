pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "components/PanelStyle.js" as Style
import "OsdPlacement.js" as Placement
import "ScreenshotResult.js" as Result

Scope {
    id: root
    required property string helperPath
    property var screenshotService: null
    property string focusedScreen: ""
    property bool suppressed: false
    property bool shown: false
    property bool animationsEnabled: true
    property bool contentReady: false
    property bool entering: false
    property bool exiting: false
    property real slideOffset: 0
    property real fadeAmount: 1
    property string path: ""
    property bool ownsStagedImage: false
    property var targetScreen: null
    property real remainingMs: 5000
    property bool actionPending: false
    property bool actionStarted: false
    property string actionPath: ""
    property var alerts: []
    property bool alertPending: false
    property bool alertStarted: false
    Component.onDestruction: {
        root.saveOriginal();
        // Until the detached supervisor acknowledges its lock, a reload must
        // recover the pending input. A locked editor capture is left alone.
        if (root.actionPending && root.actionPath)
            root.savePath(root.actionPath);
    }

    function savePath(stagedPath) {
        client.request("save", {
            path: stagedPath
        });
    }
    function saveOriginal() {
        if (ownsStagedImage && path) {
            ownsStagedImage = false;
            savePath(path);
        }
    }

    onSuppressedChanged: if (suppressed)
        dismiss("immediate")
    onAnimationsEnabledChanged: if (!animationsEnabled) {
        enterSlide.stop();
        exitSlide.stop();
        exitFade.stop();
        if (exiting)
            finishDismiss();
        else {
            entering = false;
            slideOffset = 0;
            fadeAmount = 1;
            syncHold();
        }
    }

    function present(result) {
        dismiss("immediate");
        if (suppressed) {
            savePath(result.path);
            return;
        }
        targetScreen = Quickshell.screens.find(screen => screen.name === result.screenName) || Quickshell.screens.find(screen => screen.name === focusedScreen) || Quickshell.screens[0] || null;
        if (!targetScreen) {
            savePath(result.path);
            reportError("Screenshot preview unavailable", "No display is available. Saving the screenshot instead.");
            return;
        }
        path = result.path;
        if (!client.request("adopt", {
            path: path
        })) {
            savePath(path);
            reportError("Screenshot preview unavailable", "Screenshot listener is unavailable. Saving the original instead.");
            path = "";
            return;
        }
        ownsStagedImage = true;
        remainingMs = 5000;
        shown = true;
        syncHold();
        if (result.warning)
            reportError("Screenshot clipboard failed", result.warning);
    }
    function dismiss(mode = "slide") {
        if (mode === "immediate" || !shown || !contentReady || !animationsEnabled) {
            finishDismiss();
            return;
        }
        if (exiting)
            return;
        pauseHold();
        enterSlide.stop();
        entering = false;
        exiting = true;
        thumbnail.stopSwipe();
        if (mode === "fade") {
            exitFade.restart();
        } else {
            exitSlide.to = Math.max(slideOffset, window.implicitWidth - thumbnail.swipeOffset);
            exitSlide.restart();
        }
    }
    function finishDismiss() {
        saveOriginal();
        pauseHold();
        enterSlide.stop();
        exitSlide.stop();
        exitFade.stop();
        shown = false;
        contentReady = false;
        entering = false;
        exiting = false;
        slideOffset = 0;
        fadeAmount = 1;
        thumbnail.resetSwipe();
        path = "";
        targetScreen = null;
    }
    function startEntrance() {
        if (!shown || suppressed || contentReady)
            return;
        fadeAmount = 1;
        entering = animationsEnabled;
        slideOffset = animationsEnabled ? window.implicitWidth : 0;
        contentReady = true;
        if (animationsEnabled)
            enterSlide.restart();
        else
            syncHold();
    }
    function pauseHold() {
        if (hold.running)
            remainingMs = Math.max(0, remainingMs - holdClock.elapsedMs());
        hold.stop();
    }
    function syncHold() {
        if (!shown || suppressed || !contentReady || entering || exiting || thumbnail.imageStatus !== Image.Ready || thumbnail.hovered || thumbnail.pressing || actionPending) {
            pauseHold();
            return;
        }
        if (!hold.running) {
            hold.interval = Math.max(1, Math.ceil(remainingMs));
            holdClock.restart();
            hold.start();
        }
    }
    function imageChanged() {
        if (exiting)
            return;
        if (shown && thumbnail.imageStatus === Image.Error) {
            reportError("Screenshot preview unavailable", "The image could not be loaded. Saving the screenshot instead.");
            dismiss("immediate");
        } else if (shown && thumbnail.imageStatus === Image.Ready && !contentReady) {
            startEntrance();
        } else {
            syncHold();
        }
    }
    function annotate() {
        if (!shown || !contentReady || exiting || !path || actionPending)
            return;
        actionPath = path;
        actionPending = true;
        actionStarted = false;
        syncHold();
        actionDeadline.start();
        const accepted = client.request("annotate", {
            path: actionPath
        });
        if (!accepted) {
            annotationFinished(false, "Screenshot listener is unavailable");
            return;
        }
        // The detached editor supervisor now decides save versus discard.
        // A helper launch failure below saves the original for recovery.
        ownsStagedImage = false;
        dismiss("fade");
    }
    function annotationFinished(success, detail = "") {
        if (!actionPending)
            return;
        actionPending = false;
        actionDeadline.stop();
        if (success) {
            if (path === actionPath && !exiting)
                dismiss("fade");
        } else {
            savePath(actionPath);
            reportError("Could not open Satty", detail || "Saving the original screenshot instead. Try again.");
        }
        syncHold();
    }
    function reportError(summary, detail) {
        console.error("harmony screenshot preview:", summary, detail);
        if (alerts.length >= 8) {
            console.error("harmony screenshot preview: error notification queue is full");
            return;
        }
        alerts = alerts.concat([
            {
                summary: summary,
                detail: detail
            }
        ]);
        sendAlert();
    }
    function sendAlert() {
        if (alertPending || notifier.running || !alerts.length)
            return;
        const alert = alerts[0];
        alerts = alerts.slice(1);
        alertPending = true;
        alertStarted = false;
        notifier.command = ["/usr/bin/notify-send", "--app-name=Harmony Screenshot", "--urgency=normal", "--", alert.summary, alert.detail];
        alertDeadline.start();
        notifier.running = true;
    }
    function alertFinished(success) {
        if (!alertPending)
            return;
        alertPending = false;
        alertDeadline.stop();
        notifier.running = false;
        if (!success)
            console.error("harmony screenshot preview: could not deliver error notification");
        Qt.callLater(root.sendAlert);
    }

    ElapsedTimer {
        id: holdClock
    }
    Timer {
        id: hold
        onTriggered: root.dismiss()
    }
    NumberAnimation {
        id: enterSlide
        objectName: "screenshotPreviewEnter"
        target: root
        property: "slideOffset"
        to: 0
        duration: Style.notificationEnterDuration
        easing.type: Easing.OutCubic
        onFinished: {
            root.entering = false;
            root.syncHold();
        }
    }
    NumberAnimation {
        id: exitSlide
        objectName: "screenshotPreviewSlideExit"
        target: root
        property: "slideOffset"
        duration: Style.notificationExitDuration
        easing.type: Easing.OutCubic
        onFinished: root.finishDismiss()
    }
    NumberAnimation {
        id: exitFade
        objectName: "screenshotPreviewFadeExit"
        target: root
        property: "fadeAmount"
        to: 0
        duration: Style.popupMotionDuration
        onFinished: root.finishDismiss()
    }
    Timer {
        id: actionDeadline
        interval: 10000
        onTriggered: root.annotationFinished(false, "Satty launch timed out. Saving the original instead.")
    }
    Timer {
        id: alertDeadline
        interval: 5000
        onTriggered: root.alertFinished(false)
    }
    ScreenshotClient {
        id: client
        socketPath: root.screenshotService ? root.screenshotService.socketPath : ""
        onFinished: (id, operation, success, result, error) => {
            if (operation === "annotate")
                root.annotationFinished(success, error);
            else if (!success)
                root.reportError("Screenshot action failed", error);
        }
    }
    Process {
        id: notifier
        onStarted: root.alertStarted = true
        onRunningChanged: if (!running && root.alertPending && !root.alertStarted)
            root.alertFinished(false)
        stderr: SplitParser {
            onRead: line => console.error("harmony screenshot preview notification:", line)
        }
        onExited: (code, status) => root.alertFinished(code === 0 && status === 0)
    }
    Connections {
        target: Quickshell
        function onScreensChanged() {
            if (root.targetScreen && !Quickshell.screens.includes(root.targetScreen))
                root.dismiss("immediate");
        }
    }
    // qmllint disable uncreatable-type
    PanelWindow {
        id: window
        readonly property real sizeScale: Placement.sizeBoost(devicePixelRatio, Style.osdReferenceScale, Style.osdMaxSizeBoost)
        screen: root.targetScreen
        // Mapping must not depend on readiness: mapping establishes native DPR,
        // and a DPR change may cause an image reload. Keep the loading host
        // transparent and inputless instead of hiding it again.
        visible: root.shown && !root.suppressed && root.targetScreen !== null
        // Transparent right/bottom clearance is outside the input mask.
        implicitWidth: Math.ceil(thumbnail.width + 16 * sizeScale)
        implicitHeight: Math.ceil(thumbnail.height + 16 * sizeScale)
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0
        focusable: false
        WlrLayershell.namespace: "harmony-screenshot-preview"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        anchors {
            bottom: true
            right: true
        }
        ScreenshotThumbnail {
            id: thumbnail
            x: root.slideOffset + swipeOffset
            source: Result.fileUrl(root.path)
            sizeScale: window.sizeScale
            opacity: root.contentReady && imageStatus === Image.Ready ? root.fadeAmount : 0
            animationsEnabled: root.animationsEnabled
            interactive: root.contentReady && !root.exiting && !root.actionPending
            onActivated: root.annotate()
            onDismissed: root.dismiss()
            onHoveredChanged: Qt.callLater(root.syncHold)
            onPressingChanged: Qt.callLater(root.syncHold)
            onImageStatusChanged: Qt.callLater(root.imageChanged)
        }
        mask: Region {
            item: root.contentReady && !root.exiting && thumbnail.imageStatus === Image.Ready ? thumbnail : null
        }
    }
    // qmllint enable uncreatable-type
}

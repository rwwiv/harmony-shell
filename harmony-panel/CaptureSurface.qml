pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import "components"
import "components/PanelStyle.js" as Style
import "OsdPlacement.js" as Placement

Scope {
    id: root
    property bool animationsEnabled: true
    property bool focusFollowsPointer: false
    property bool mappedFrameSubmitted: false
    required property var controller
    required property var coordinator
    required property var sessionSurface
    property var recording: null
    // Optional cross-process barrier; the legacy in-process path is unchanged.
    property var notificationBridge: null
    property int notificationBarrierTimeoutMs: 2500
    property string handoffError: ""
    property string presentedFailure: ""
    property bool shown: false
    property var targetScreen: null
    property string requestedMode: ""
    property bool presentationEnabled: true
    readonly property alias window: window
    readonly property string selectedMode: view.mode
    readonly property bool launchPending: selection !== null
    property var selection: null
    SurfaceEntrance {
        id: entrance
        targetWindow: view.Window.window
        opened: root.shown
        mappingEnabled: root.presentationEnabled
        animationsEnabled: root.animationsEnabled
    }
    CapturePreferences {
        id: preferences
    }

    function resetView() {
        view.reset(root.requestedMode);
    }
    function open(screen, mode = "", keyboard = false) {
        if (controller.busy || launchPending)
            return;
        focusHandoff.beginOpening(keyboard, root.window);
        targetScreen = screen;
        requestedMode = mode;
        handoffError = "";
        presentedFailure = "";
        resetView();
        shown = true;
        if (focusFollowsPointer && keyboard)
            focusHandoff.requestFocus(root.window, false);
        Qt.callLater(() => {
            if (root.shown)
                view.focusCurrent();
        });
    }
    function close() {
        handoff.stop();
        selection = null;
        view.closeDropdown();
        shown = false;
    }
    function select(mode, desktop, microphone) {
        if (controller.busy || launchPending)
            return;
        requestedMode = mode;
        preferences.committed(mode);
        handoffError = "";
        presentedFailure = "";
        selection = [mode, desktop, microphone];
        view.closeDropdown();
        shown = false;
        // Release the whole overlay before capture or a utility picker starts.
        // The compositor layer rule disables fade-out; allow presentation grace.
        Qt.callLater(() => {
            if (root.selection) {
                handoffClock.restart();
                handoff.interval = 120;
                handoff.start();
            }
        });
    }
    ElapsedTimer {
        id: handoffClock
    }
    function reopen(fragment = "") {
        focusHandoff.beginOpening(false, root.window);
        selection = null;
        handoffError = fragment;
        shown = true;
        Qt.callLater(() => {
            if (root.shown)
                view.focusCurrent();
        });
    }
    Timer {
        id: handoff
        interval: 120
        onTriggered: {
            const remaining = 120 - handoffClock.elapsedMs();
            if (remaining > 0) {
                handoff.interval = remaining;
                handoff.start();
                return;
            }
            if (window.visible) {
                console.error("harmony-panel capture: refused mapped-surface handoff");
                root.reopen("Capture didn't start");
                return;
            }
            if (root.notificationBridge && !root.notificationBridge.contextSynced) {
                if (handoffClock.elapsedMs() >= root.notificationBarrierTimeoutMs) {
                    console.error("harmony-shell capture: notification suppression was not acknowledged");
                    root.reopen("Notification service isn't ready. Try again.");
                } else {
                    handoff.interval = 25;
                    handoff.start();
                }
                return;
            }
            const request = root.selection;
            if (!root.controller.activate(...request)) {
                console.error("harmony-panel capture: controller rejected request", request[0]);
                root.reopen("Capture didn't start");
            } else {
                // Keep news suppressed until activate has established busy.
                root.selection = null;
            }
        }
    }
    Connections {
        target: root.controller
        function onActionFinished(success) {
            if (!success && root.targetScreen && Quickshell.screens.includes(root.targetScreen)) {
                root.coordinator.dismiss();
                root.sessionSurface.close();
                root.presentedFailure = root.controller.failure;
                root.reopen();
            }
        }
    }
    Connections {
        target: root.coordinator
        function onOwnerChanged() {
            if (root.coordinator.owner)
                root.close();
        }
    }
    Connections {
        target: root.sessionSurface
        function onShownChanged() {
            if (root.sessionSurface.shown)
                root.close();
        }
    }
    Connections {
        target: Quickshell
        function onScreensChanged() {
            if (root.targetScreen && !Quickshell.screens.includes(root.targetScreen)) {
                handoff.stop();
                root.selection = null;
                root.close();
            }
        }
    }
    // qmllint disable uncreatable-type
    PanelWindow {
        id: window
        visible: root.shown && root.presentationEnabled
        screen: root.targetScreen
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0
        WlrLayershell.namespace: "harmony-capture"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: !root.focusFollowsPointer || root.shown && root.mappedFrameSubmitted ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        onVisibleChanged: if (!visible)
            root.mappedFrameSubmitted = false
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        Item {
            id: host
            anchors.fill: parent
            clip: true
            CaptureView {
                id: view
                focusFollowsPointer: root.focusFollowsPointer
                animationsEnabled: root.animationsEnabled
                opacity: entrance.amount
                cachedMode: preferences.action
                recording: root.recording
                sizeScale: Style.osdSizeScale * Placement.sizeBoost(window.devicePixelRatio, Style.osdReferenceScale, Style.osdMaxSizeBoost)
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(implicitWidth, host.width)
                height: implicitHeight
                y: Placement.slot(host.height, height, sizeScale, stripHeight)
                popupHost: window.contentItem
                errorText: root.handoffError
                failure: root.presentedFailure
                busy: root.controller.busy || root.launchPending
                onCommitted: (mode, desktop, microphone) => root.select(mode, desktop, microphone)
                onStopRequested: {
                    if (root.recording && root.recording.active === true && !root.recording.stopBusy) {
                        preferences.committed("record");
                        root.shown = false;
                        root.recording.stop();
                    }
                }
                onDismissed: root.close()
            }
        }
        mask: Region {
            item: view
        }
    }
    // qmllint enable uncreatable-type
    Connections {
        target: view.Window.window
        function onFrameSwapped() {
            if (root.shown && window.visible)
                root.mappedFrameSubmitted = true;
        }
    }
    NativeFocusHandoff {
        id: focusHandoff
        focusFollowsPointer: root.focusFollowsPointer
        targetWindow: window
        windows: [window]
        outsideRole: "decision"
        outsideAdmitBars: false
        outsideSurfaces: [
            {
                window: window,
                namespace: "harmony-capture",
                items: [view]
            }
        ]
        opened: root.shown
        ready: window.visible && (!root.focusFollowsPointer || root.mappedFrameSubmitted)
        onDismissed: {
            if (root.shown)
                root.close();
        }
    }
}

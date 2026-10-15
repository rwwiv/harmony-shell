pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "components"

Scope {
    id: root
    property bool animationsEnabled: true
    required property var controller
    required property var coordinator
    required property var sessionSurface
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
    function open(screen, mode = "") {
        if (controller.busy || launchPending)
            return;
        targetScreen = screen;
        requestedMode = mode;
        resetView();
        shown = true;
        Qt.callLater(() => {
            if (root.shown)
                root.resetView();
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
                root.selection = null;
                root.controller.errorText = "Capture could not release its surface. Try again.";
                return;
            }
            const request = root.selection;
            root.selection = null;
            if (!root.controller.activate(...request)) {
                root.controller.errorText = "Capture request could not start. Try again.";
                root.open(root.targetScreen, root.requestedMode);
            }
        }
    }
    Connections {
        target: root.controller
        function onActionFinished(success) {
            if (!success && root.targetScreen && Quickshell.screens.includes(root.targetScreen)) {
                root.coordinator.dismiss();
                root.sessionSurface.close();
                root.open(root.targetScreen, root.requestedMode);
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
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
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
                animationsEnabled: root.animationsEnabled
                opacity: entrance.amount
                cachedMode: preferences.action
                onCachedModeChanged: {
                    preferences.action = cachedMode;
                    preferences.sync();
                }
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(implicitWidth, host.width)
                height: implicitHeight
                y: host.height - height
                popupHost: window.contentItem
                errorText: root.controller.errorText
                busy: root.controller.busy || root.launchPending
                onCommitted: (mode, desktop, microphone) => root.select(mode, desktop, microphone)
                onDismissed: root.close()
            }
        }
        mask: Region {
            item: view
            Region {
                item: view.dropdownSurface
            }
        }
    }
    // qmllint enable uncreatable-type
    HyprlandFocusGrab {
        windows: [window]
        active: window.visible
        onCleared: {
            if (root.shown)
                root.close();
        }
    }
}

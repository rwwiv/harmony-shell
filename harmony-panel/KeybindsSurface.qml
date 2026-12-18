pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "components/PanelStyle.js" as Style
import "OsdPlacement.js" as Placement

Scope {
    id: root
    required property var coordinator
    required property var sessionSurface
    property bool screenshotBusy: false
    required property var compositor
    property bool enabled: true
    property bool shown: false
    property bool mappedFrameSubmitted: false
    property var targetScreen: null
    readonly property var window: host

    function toggle(): bool {
        if (screenshotBusy)
            return false;
        if (shown) {
            close();
            return true;
        }
        if (!enabled)
            return false;
        const screen = Quickshell.screens.find(candidate => candidate.name === root.compositor.focusedMonitor?.name) || Quickshell.screens[0];
        if (!screen)
            return false;
        targetScreen = screen;
        coordinator.dismiss();
        sessionSurface.close();
        focusHandoff.beginOpening(true, host);
        view.reset();
        mappedFrameSubmitted = false;
        shown = true;
        return true;
    }
    function close() {
        shown = false;
        mappedFrameSubmitted = false;
        view.reset();
    }
    onEnabledChanged: if (!enabled)
        close()

    KeybindsState {
        id: bindingsState
        active: root.shown
    }
    IpcHandler {
        target: "keybinds"
        function toggle(): bool {
            return root.toggle();
        }
        function close(): bool {
            root.close();
            return true;
        }
        function status(): string {
            return JSON.stringify({enabled: root.enabled, shown: root.shown, ready: bindingsState.ready, loading: bindingsState.loading, count: bindingsState.rows.length, error: bindingsState.errorText});
        }
    }
    Connections {
        target: root.compositor
        function onRawEvent(event) {
            if (event.name === "custom" && String(event.data) === "harmony-keybinds-v1|toggle")
                root.toggle();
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
            if (root.targetScreen && !Quickshell.screens.includes(root.targetScreen))
                root.close();
        }
    }
    // qmllint disable uncreatable-type
    PanelWindow {
        id: host
        screen: root.targetScreen
        visible: root.shown && screen !== null
        readonly property real sizeScale: Style.osdSizeScale * Placement.sizeBoost(devicePixelRatio, Style.osdReferenceScale, Style.osdMaxSizeBoost)
        implicitWidth: Math.min(view.implicitWidth + 2 * Style.osdSurfacePadding, root.targetScreen ? root.targetScreen.width - 32 : 1280)
        implicitHeight: view.implicitHeight + 2 * Style.osdSurfacePadding
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0
        color: "transparent"
        WlrLayershell.namespace: "harmony-keybinds"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.shown && root.mappedFrameSubmitted && !root.screenshotBusy ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        mask: Region {
            item: view
        }
        onVisibleChanged: if (!visible)
            root.mappedFrameSubmitted = false
        KeybindsView {
            id: view
            controller: bindingsState
            filterFocusRetentionEnabled: Quickshell.env("HARMONY_PANEL_RETAIN_POPUP_FOCUS") !== "0"
            sizeScale: host.sizeScale
            availableHeight: Math.max(240, (root.targetScreen ? root.targetScreen.height : 960) - 160)
            width: host.width - 2 * Style.osdSurfacePadding
            height: implicitHeight
            anchors.centerIn: parent
            onDismissed: root.close()
        }
    }
    // qmllint enable uncreatable-type
    Connections {
        target: view.Window.window
        function onFrameSwapped() {
            if (!root.shown || root.mappedFrameSubmitted)
                return;
            root.mappedFrameSubmitted = true;
            focusHandoff.requestFocus(host, false);
            view.focusFilter();
        }
    }
    NativeFocusHandoff {
        id: focusHandoff
        modalGrab: view.editingFilter
        targetWindow: host
        windows: [host]
        outsideRole: "decision"
        outsideAdmitBars: false
        outsideSurfaces: [{window: host, namespace: "harmony-keybinds", items: [view]}]
        opened: root.shown
        ready: root.shown && root.mappedFrameSubmitted && !root.screenshotBusy
        onDismissed: root.close()
    }
}

pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "components/PanelStyle.js" as Style

Scope {
    id: root
    property bool animationsEnabled: true
    property bool nativeGrab: true
    property var adwaita: null
    required property var controller
    required property var coordinator
    property var confirmationHost: null
    readonly property bool confirmationBlocking: confirmationHost?.blocking === true
    readonly property bool confirmationOccluded: confirmationBlocking && confirmationHost.origin === frame.menu
    property bool shown: false
    property bool screenshotBusy: false
    property var targetScreen: null
    // Tests can load the actual host without mapping it or taking input.
    property bool presentationEnabled: true
    property bool mappedFrameSubmitted: false
    property bool keyboardOpening: false
    // Set true to restore the working full-height, card-width host.
    property bool fullHeightHost: false
    readonly property real screenHeight: targetScreen ? targetScreen.height : 600
    readonly property real restScreenTop: (screenHeight - restRegion.height) / 2
    readonly property var window: host.item
    readonly property real restFrameWidth: Math.min(frame.implicitWidth, Math.max(1, (window ? window.width : 800) - 2 * Style.popupShadowPadding))
    Binding {
        target: root.controller
        property: "surfaceOpen"
        value: root.window !== null && root.window.visible && root.mappedFrameSubmitted
    }
    Binding {
        // Keep the window and action state alive for Cancel without painting it.
        target: root.window?.contentItem ?? null
        property: "opacity"
        when: root.window !== null
        value: root.confirmationOccluded ? 0 : 1
    }

    function open(screen, keyboard = false) {
        targetScreen = screen;
        keyboardOpening = keyboard;
        frame.resetScroll();
        frame.menu.reset();
        shown = true;
    }
    function close() {
        frame.closeTextContextMenu();
        frame.menu.cancel();
        frame.menu.focusRoot(Qt.OtherFocusReason);
        shown = false;
        controller.dismiss();
    }
    function frameSubmitted() {
        if (!window || !window.visible || !shown || mappedFrameSubmitted)
            return;
        frame.menu.keyboardInput = keyboardOpening;
        const first = frame.menu.actionButtons()[0];
        if (first)
            first.forceActiveFocus(keyboardOpening ? Qt.TabFocusReason : Qt.OtherFocusReason);
        mappedFrameSubmitted = true;
    }
    Connections {
        target: frame.Window.window
        function onFrameSwapped() {
            root.frameSubmitted();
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
        target: root.controller
        function onActionFinished(success) {
            if (success)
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
    // Errors can grow the host downward without moving the action menu.
    // qmllint disable uncreatable-type
    component Host: PanelWindow {
        id: sessionWindow
        property string surfaceNamespace: "harmony-session"
        visible: root.shown && root.presentationEnabled
        screen: root.targetScreen
        implicitWidth: Math.min(frame.implicitWidth + 2 * Style.popupShadowPadding, screen ? screen.width : 800)
        implicitHeight: root.fullHeightHost ? root.screenHeight : Math.ceil(Math.max(frame.height, restRegion.height) + 2 * Style.popupShadowPadding)
        color: "transparent"
        margins.top: root.fullHeightHost ? 0 : Math.max(0, root.restScreenTop - Style.popupShadowPadding)
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0
        WlrLayershell.namespace: surfaceNamespace
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.shown && root.mappedFrameSubmitted && !root.screenshotBusy && !root.confirmationBlocking
            ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        HyprlandFocusGrab {
            // The screen-centred dialog takes the grab while it is open.
            windows: [sessionWindow]
            active: root.nativeGrab && sessionWindow.visible && root.mappedFrameSubmitted && !root.screenshotBusy && !root.confirmationBlocking
            onCleared: if (root.nativeGrab && sessionWindow.visible && root.shown && !root.screenshotBusy && !root.confirmationBlocking)
                root.close()
        }
        onVisibleChanged: {
            if (!visible)
                root.mappedFrameSubmitted = false;
        }
        anchors {
            top: true
            bottom: root.fullHeightHost
        }
        mask: Region {
            item: frame
            Region {
                item: frame.textMenuSurface
            }
            Region {
                width: root.confirmationOccluded ? 0 : sessionWindow.width
                height: root.confirmationOccluded ? 0 : sessionWindow.height
                intersection: Intersection.Intersect
            }
        }
    }
    // qmllint enable uncreatable-type
    Loader {
        id: host
        sourceComponent: root.animationsEnabled ? animatedHost : staticHost
        onItemChanged: root.mappedFrameSubmitted = false
        Component {
            id: animatedHost
            Host {}
        }
        Component {
            id: staticHost
            Host {
                surfaceNamespace: "harmony-session-static"
            }
        }
    }
    // Keep menu state while replacing only the platform host.
    SessionFrame {
        id: frame
        focusFollowsPointer: root.shown && !root.confirmationOccluded && !frame.menu?.keyboardConfirmationFocus
        objectName: "sessionFrame"
        parent: root.window ? root.window.contentItem : null
        animationsEnabled: root.animationsEnabled
        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
        y: restRegion.y
        width: root.restFrameWidth
        height: Math.min(implicitHeight, Math.max(1, root.screenHeight - root.restScreenTop - 8))
        popupHost: root.window ? root.window.contentItem : null
        contentComponent: SessionMenu {
            adwaita: root.adwaita
            controller: root.controller
            actionsAvailable: !root.screenshotBusy
            confirmationHost: root.confirmationHost
            confirmationScreen: root.targetScreen
            onConfirmationAccepted: root.close()
        }
        Keys.onEscapePressed: {
            if (frame.menu?.pendingId)
                frame.menu.cancel(Qt.TabFocusReason);
            else
                root.close();
        }
    }
    Item {
        id: restRegion
        parent: root.window ? root.window.contentItem : null
        objectName: "sessionRestRegion"
        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
        y: root.fullHeightHost ? root.restScreenTop : Style.popupShadowPadding
        width: root.restFrameWidth
        height: Math.min((frame.menu ? frame.menu.restHeight : 0) + 2 * frame.verticalContentPadding, Math.max(1, root.screenHeight - 16))
    }
}

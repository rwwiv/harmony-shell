pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "components/PanelStyle.js" as Style

Scope {
    id: root
    property bool animationsEnabled: true
    property var adwaita: null
    required property var controller
    required property var coordinator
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
    Binding {
        target: root.controller
        property: "surfaceOpen"
        value: root.window !== null && root.window.visible && root.mappedFrameSubmitted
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
    // Retain the resting card's screen-space top edge and click region through
    // confirmation. Errors can grow the host downward without moving controls.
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
        WlrLayershell.keyboardFocus: root.shown && root.mappedFrameSubmitted && !root.screenshotBusy ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        HyprlandFocusGrab {
            // Keep Escape available until dismissal, even when the pointer
            // leaves the card or the confirmation replaces its contents.
            windows: [sessionWindow]
            active: sessionWindow.visible && root.mappedFrameSubmitted && !root.screenshotBusy
            onCleared: if (sessionWindow.visible && root.shown && !root.screenshotBusy)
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
                item: frame.menu && frame.menu.pendingId ? restRegion : null
            }
            Region {
                item: frame.textMenuSurface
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
        focusFollowsPointer: root.shown && !frame.menu?.keyboardConfirmationFocus
        objectName: "sessionFrame"
        parent: root.window ? root.window.contentItem : null
        animationsEnabled: root.animationsEnabled
        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
        y: restRegion.y
        width: Math.min(implicitWidth, Math.max(1, (root.window ? root.window.width : 800) - 2 * Style.popupShadowPadding))
        height: Math.min(implicitHeight, Math.max(1, root.screenHeight - root.restScreenTop - 8))
        popupHost: root.window ? root.window.contentItem : null
        contentComponent: SessionMenu {
            adwaita: root.adwaita
            controller: root.controller
            onConfirmationAccepted: root.close()
        }
        Keys.onEscapePressed: root.close()
    }
    Item {
        id: restRegion
        parent: root.window ? root.window.contentItem : null
        objectName: "sessionRestRegion"
        x: frame.x
        y: root.fullHeightHost ? root.restScreenTop : Style.popupShadowPadding
        width: frame.width
        height: Math.min((frame.menu ? frame.menu.restHeight : 0) + 2 * frame.verticalContentPadding, Math.max(1, root.screenHeight - 16))
    }
}

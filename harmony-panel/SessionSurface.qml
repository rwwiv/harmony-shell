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
    property bool shown: false
    property var targetScreen: null
    // Tests can load the actual host without mapping it or taking input.
    property bool presentationEnabled: true
    property bool mappedFrameSubmitted: false
    property bool keyboardOpening: false
    readonly property alias window: sessionWindow
    Binding {
        target: root.controller
        property: "surfaceOpen"
        value: sessionWindow.visible && root.mappedFrameSubmitted
    }
    SurfaceEntrance {
        id: entrance
        targetWindow: frame.Window.window
        opened: root.shown
        mappingEnabled: root.presentationEnabled
        animationsEnabled: root.animationsEnabled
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
        if (!sessionWindow.visible || !shown || mappedFrameSubmitted)
            return;
        // Match popovers: map without keyboard interactivity, then let the
        // single-window grab select this surface after its first frame.
        mappedFrameSubmitted = true;
        frame.menu.keyboardInput = keyboardOpening;
        const first = frame.menu.actionButtons()[0];
        if (first)
            first.forceActiveFocus(keyboardOpening ? Qt.TabFocusReason : Qt.OtherFocusReason);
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
    // A stable transparent host avoids native resize during confirmation.
    // Only the centered frame receives pointer input.
    // qmllint disable uncreatable-type
    PanelWindow {
        id: sessionWindow
        visible: root.shown && root.presentationEnabled
        screen: root.targetScreen
        implicitWidth: screen ? screen.width : 800
        implicitHeight: screen ? screen.height : 600
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0
        WlrLayershell.namespace: "harmony-session"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.shown && root.mappedFrameSubmitted ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        onVisibleChanged: {
            if (!visible)
                root.mappedFrameSubmitted = false;
        }
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        SessionFrame {
            id: frame
            animationsEnabled: root.animationsEnabled
            opacity: entrance.amount
            anchors.horizontalCenter: parent.horizontalCenter
            y: restRegion.y
            width: Math.min(implicitWidth, Math.max(1, sessionWindow.width - 16))
            height: Math.min(implicitHeight, Math.max(1, sessionWindow.height - y - 8))
            popupHost: sessionWindow.contentItem
            contentComponent: SessionMenu {
                controller: root.controller
                onConfirmationAccepted: root.close()
            }
            Keys.onEscapePressed: root.close()
        }
        Item {
            id: restRegion
            objectName: "sessionRestRegion"
            x: frame.x
            y: (sessionWindow.height - height) / 2
            width: frame.width
            height: Math.min((frame.menu ? frame.menu.restHeight : 0) + 2 * frame.contentPadding, Math.max(1, sessionWindow.height - 16))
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
    HyprlandFocusGrab {
        windows: [sessionWindow]
        active: sessionWindow.visible && root.mappedFrameSubmitted
        onCleared: root.close()
    }
}

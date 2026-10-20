pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland

Scope {
    id: root
    property bool animationsEnabled: true
    property bool focusFollowsPointer: false
    required property var controller
    required property var coordinator
    property bool shown: false
    property var targetScreen: null
    // Tests can load the actual host without mapping it or taking input.
    property bool presentationEnabled: true
    property bool mappedFrameSubmitted: false
    property bool keyboardOpening: false
    readonly property var window: host.item
    Binding {
        target: root.controller
        property: "surfaceOpen"
        value: root.window !== null && root.window.visible && root.mappedFrameSubmitted
    }

    function open(screen, keyboard = false) {
        focusHandoff.beginOpening(keyboard, root.window);
        targetScreen = screen;
        keyboardOpening = keyboard;
        frame.resetScroll();
        frame.menu.reset();
        shown = true;
        if (focusFollowsPointer && keyboard)
            focusHandoff.requestFocus(root.window, false);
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
    component Host: PanelWindow {
        property string surfaceNamespace: "harmony-session"
        visible: root.shown && root.presentationEnabled
        screen: root.targetScreen
        implicitWidth: screen ? screen.width : 800
        implicitHeight: screen ? screen.height : 600
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0
        WlrLayershell.namespace: surfaceNamespace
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
        focusFollowsPointer: root.focusFollowsPointer && root.shown
        objectName: "sessionFrame"
        parent: root.window ? root.window.contentItem : null
        animationsEnabled: root.animationsEnabled
        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
        y: restRegion.y
        width: Math.min(implicitWidth, Math.max(1, (root.window ? root.window.width : 800) - 16))
        height: Math.min(implicitHeight, Math.max(1, (root.window ? root.window.height : 600) - y - 8))
        popupHost: root.window ? root.window.contentItem : null
        contentComponent: SessionMenu {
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
        y: ((root.window ? root.window.height : 600) - height) / 2
        width: frame.width
        height: Math.min((frame.menu ? frame.menu.restHeight : 0) + 2 * frame.contentPadding, Math.max(1, (root.window ? root.window.height : 600) - 16))
    }
    NativeFocusHandoff {
        id: focusHandoff
        focusFollowsPointer: root.focusFollowsPointer
        targetWindow: root.window
        windows: root.window ? [root.window] : []
        outsideRole: "decision"
        outsideAdmitBars: false
        outsideSurfaces: root.window ? [
            {
                window: root.window,
                namespace: root.window.surfaceNamespace,
                items: [frame, frame.menu?.pendingId ? restRegion : null, frame.textMenuSurface]
            }
        ] : []
        outsideInnerLayers: frame.outsideInnerLayers.map(layer => ({
                    surface: focusHandoff.outsideSurfaces[0],
                    item: layer.item,
                    dismiss: layer.dismiss
                }))
        opened: root.shown
        ready: root.window !== null && root.window.visible && root.mappedFrameSubmitted
        onDismissed: root.close()
    }
}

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
    required property var captureSurface
    property bool shown: false
    property var targetScreen: null
    property bool presentationEnabled: true
    readonly property alias window: window
    SurfaceEntrance {
        id: entrance
        targetWindow: frame.Window.window
        opened: root.shown
        mappingEnabled: root.presentationEnabled
        animationsEnabled: root.animationsEnabled
    }

    function open(screen) {
        targetScreen = screen;
        frame.resetScroll();
        frame.menu.reset();
        shown = true;
        Qt.callLater(() => {
            if (root.shown)
                frame.menu.focusDuration();
        });
    }
    function close() {
        frame.menu.closeDropdown();
        shown = false;
        frame.closeTextContextMenu();
        frame.menu.confirming = false;
    }
    Connections {
        target: root.controller
        function onActionFinished(success) {
            if (success && root.controller.currentAction === "reminder.create")
                root.close();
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
        target: root.captureSurface
        function onShownChanged() {
            if (root.captureSurface.shown)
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
        id: window
        visible: root.shown && root.presentationEnabled
        screen: root.targetScreen
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0
        WlrLayershell.namespace: "harmony-reminder"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        PanelPopupFrame {
            id: frame
            animationsEnabled: root.animationsEnabled
            opacity: entrance.amount
            anchors.centerIn: parent
            width: Math.min(implicitWidth, Math.max(1, window.width - 16))
            height: Math.min(implicitHeight, Math.max(1, window.height - 16))
            popupHost: window.contentItem
            contentComponent: ReminderMenu {
                controller: root.controller
                popupHost: window.contentItem
                onDismissed: root.close()
            }
            Keys.onEscapePressed: root.close()
        }
        mask: Region {
            item: frame
            Region {
                item: frame.menu.dropdownSurface
            }
            Region {
                item: frame.menu.overflowSurface
            }
        }
    }
    // qmllint enable uncreatable-type
    HyprlandFocusGrab {
        windows: [window]
        active: window.visible
        onCleared: root.close()
    }
}

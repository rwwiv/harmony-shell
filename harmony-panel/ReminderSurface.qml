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
    readonly property var window: host.item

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
    component Host: PanelWindow {
        property string surfaceNamespace: "harmony-reminder"
        visible: root.shown && root.presentationEnabled
        screen: root.targetScreen
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0
        WlrLayershell.namespace: surfaceNamespace
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
        anchors {
            top: true
            bottom: true
            left: true
            right: true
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
    Loader {
        id: host
        sourceComponent: root.animationsEnabled ? animatedHost : staticHost
        Component {
            id: animatedHost
            Host {}
        }
        Component {
            id: staticHost
            Host {
                surfaceNamespace: "harmony-reminder-static"
            }
        }
    }
    // Preserve duration, message and confirmation when only the host changes.
    PanelPopupFrame {
        id: frame
        objectName: "reminderFrame"
        parent: root.window ? root.window.contentItem : null
        animationsEnabled: root.animationsEnabled
        anchors.centerIn: parent
        width: Math.min(implicitWidth, Math.max(1, (root.window ? root.window.width : 800) - 16))
        height: Math.min(implicitHeight, Math.max(1, (root.window ? root.window.height : 600) - 16))
        popupHost: root.window ? root.window.contentItem : null
        contentComponent: ReminderMenu {
            controller: root.controller
            popupHost: root.window ? root.window.contentItem : null
            onDismissed: root.close()
        }
        Keys.onEscapePressed: root.close()
    }
    HyprlandFocusGrab {
        windows: root.window ? [root.window] : []
        active: root.window !== null && root.window.visible
        onCleared: root.close()
    }
}

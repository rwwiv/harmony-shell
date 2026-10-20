pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import "components/PanelStyle.js" as Style

// Only this component touches the compositor. The service owns all state.
Scope {
    id: root
    required property var services
    required property var context
    readonly property alias notificationList: history

    QtObject {
        id: desktopServices
        readonly property var notificationState: root.services.notificationState
        readonly property var dndState: root.services.dndState
        readonly property var settings: root.services.settings
        readonly property bool animationsEnabled: root.services.animationsEnabled
        property var notificationScreen: null
        readonly property var monitors: Hyprland.monitors.values
        readonly property var toplevels: Hyprland.toplevels.values
        readonly property bool notificationCaptureActive: root.context.captureActive
        readonly property var notificationSurfaces: []
    }
    QtObject {
        id: popupCoordinator
        readonly property var hosts: proxies.instances
        // Native window handles cannot cross the process boundary.
        readonly property var bars: []
        readonly property var owner: root.context.popupOwner ? root.context : null
        property var notificationList: null
    }
    QtObject {
        id: history
        readonly property bool shown: list.shown
        readonly property var targetScreen: list.targetScreen
        readonly property var window: list.window

        function toggle(screen = null, keyboard = true) {
            if (shown) {
                close();
                return true;
            }
            if (root.context.exclusiveActive || root.context.captureActive)
                return false;
            return open(screen || Quickshell.screens.find(candidate => candidate.name === (Hyprland.focusedMonitor?.name || "")) || Quickshell.screens[0], keyboard);
        }
        function open(screen, keyboard = false) {
            if (root.context.exclusiveActive || root.context.captureActive)
                return false;
            return list.open(screen, keyboard);
        }
        function close() {
            list.close();
        }
    }
    Connections {
        target: root.context
        function onExclusiveActiveChanged() {
            if (root.context.exclusiveActive)
                history.close();
        }
        function onCaptureActiveChanged() {
            if (root.context.captureActive)
                history.close();
        }
    }
    Variants {
        id: proxies
        model: Quickshell.screens
        delegate: Scope {
            id: proxy
            required property var modelData
            readonly property var screen: modelData
            readonly property var descriptor: root.context.hosts.find(host => host.screenName === screen.name) || null
            readonly property alias popup: popup
            readonly property alias childPopup: childPopup

            QtObject {
                id: popup
                readonly property var screen: proxy.screen
                readonly property bool visible: proxy.descriptor?.popupVisible === true
                readonly property real reservedHeight: proxy.descriptor?.reservedHeight ?? 38
                readonly property real edgeOffset: proxy.descriptor?.edgeOffset ?? root.services.settings?.snapshot?.panel?.edgeInset ?? Style.panelEdgeInset
            }
            QtObject {
                id: childPopup
                readonly property bool visible: false
            }
            NotificationSurface {
                services: desktopServices
                panelInstance: proxy
                animationsEnabled: root.services.animationsEnabled
            }
        }
    }
    NotificationListSurface {
        id: list
        services: desktopServices
        coordinator: popupCoordinator
    }
}

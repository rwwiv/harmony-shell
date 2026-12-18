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

            QtObject {
                id: popup
                readonly property var screen: proxy.screen
                readonly property bool visible: proxy.descriptor?.popupVisible === true
                readonly property real reservedHeight: proxy.descriptor?.reservedHeight ?? 38
                readonly property real edgeOffset: proxy.descriptor?.edgeOffset ?? root.services.settings?.snapshot?.panel?.edgeInset ?? Style.panelEdgeInset
            }
            NotificationSurface {
                services: desktopServices
                panelInstance: proxy
                animationsEnabled: root.services.animationsEnabled
                onHistoryRequested: if (!root.services.requestHistory(proxy.screen.name))
                    console.warn("harmony-notifications: catch-up history unavailable screen=" + proxy.screen.name)
            }
        }
    }
}

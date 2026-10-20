pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "assets/icons" as Icons
import "components"

Scope {
    id: root
    property bool animationsEnabled: true
    property string dndHelperPath: Quickshell.shellPath("toggle_monitor.py")
    property var settings: panelSettings
    readonly property alias notificationState: state
    readonly property alias dndState: dnd
    readonly property alias shellContext: context
    readonly property alias notificationList: desktop.notificationList
    // Substituting a service-free desktop never instantiates compositor services.
    property Component desktopComponent: Component {
        NotificationDesktop {
            services: root
            context: root.shellContext
        }
    }

    PanelSettings {
        id: panelSettings
    }
    Binding {
        target: Icons.IconStyle
        property: "heavy"
        value: root.settings.snapshot.appearance.heavy
    }
    Binding {
        target: PopupStyle
        property: "roundedCorners"
        value: root.settings.snapshot.appearance.roundedCorners
    }
    Binding {
        target: PopupStyle
        property: "palette"
        value: root.settings.snapshot.appearance.popup
    }
    PersistentProperties {
        id: notificationMemory
        reloadableId: "harmonyNotifications"
        property string snapshotsJson: "[]"
        property string liveJson: "{}"
        property bool initialized: false
        property bool journalWritable: true
    }
    NotificationDndState {
        id: dnd
        helperPath: root.dndHelperPath
    }
    NotificationState {
        id: state
        dndState: dnd
        memory: notificationMemory
        sessionOnly: true
    }
    NotificationShellContext {
        id: context
    }
    NotificationRouting {
        controller: state
        dndState: dnd
        historySurface: root.notificationList
        shellContext: root.shellContext
    }
    Loader {
        id: desktop
        readonly property var implementation: item
        readonly property var notificationList: implementation?.notificationList || null
        sourceComponent: root.desktopComponent
        onStatusChanged: if (status === Loader.Error)
            console.error("harmony-notifications: desktop failed to load")
    }
}

pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "components"
import "components/scheme"
import "components/motion"
import "components/PopupPalette.js" as PopupPalette

Scope {
    id: root
    property bool animationsEnabled: MotionPreference.animationsEnabled
    property string dndHelperPath: Quickshell.shellPath("toggle_monitor.py")
    property var settings: panelSettings
    readonly property var adwaitaPopupTheme: settings.snapshot.appearance.adwaitaPopups ? adwaitaPalette : null
    readonly property alias notificationState: state
    readonly property alias dndState: dnd
    readonly property alias shellContext: context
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
    WallpaperSetting {
        id: wallpaperSetting
        config: root.settings.snapshot.wallpaper
    }
    AdwaitaPopupPalette {
        id: adwaitaPalette
        light: ColorScheme.light
    }
    Binding {
        target: PopupStyle
        property: "palette"
        // Dynamic accent from the wallpaper, then the light palette on a light desktop.
        value: PopupPalette.resolve(root.settings.snapshot.appearance.popup, ColorScheme.light, DynamicAccent.tonesFor(wallpaperSetting.image))
    }
    PersistentProperties {
        id: notificationMemory
        reloadableId: "harmonyNotifications"
        property string snapshotsJson: "[]"
        property string liveJson: "{}"
    }
    NotificationDndState {
        id: dnd
        helperPath: root.dndHelperPath
    }
    NotificationState {
        id: state
        dndState: dnd
        memory: notificationMemory
    }
    NotificationShellContext {
        id: context
        onHistoryOpenChanged: state.listOpen = historyOpen
        onHistoryMappedChanged: if (historyMapped && state.listOpen)
            state.listMapped()
    }
    NotificationRouting {
        id: routing
        controller: state
        dndState: dnd
        shellContext: root.shellContext
    }
    Loader {
        id: desktop
        sourceComponent: root.desktopComponent
        onStatusChanged: if (status === Loader.Error)
            console.error("harmony-notifications: desktop failed to load")
    }
    function requestHistory(screenName) {
        return routing.history(screenName, false);
    }
}

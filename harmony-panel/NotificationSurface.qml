pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "OsdPlacement.js" as Placement
import "components/PanelStyle.js" as Style

// Platform checks are owner-run; service-free suites never map this host.
// qmllint disable uncreatable-type
PanelWindow {
    id: root
    required property var services
    required property var panelInstance
    property bool animationsEnabled: true
    readonly property real boost: Placement.sizeBoost(root.devicePixelRatio, Style.osdReferenceScale, Style.osdMaxSizeBoost)
    readonly property real newsTop: panelInstance.popup.reservedHeight + panelInstance.popup.edgeOffset + Style.notificationExtraInset
    readonly property bool popupAbove: [panelInstance.popup, panelInstance.childPopup].concat((services.notificationSurfaces || []).map(surface => surface.window)).some(window => window && window.visible && window.screen === screen)
    readonly property var fullscreenState: fullscreen()
    readonly property bool suppressed: services.notificationCaptureActive === true || services.notificationState?.listOpen === true

    screen: panelInstance.screen
    visible: registry.selected && !suppressed && (registry.slots.some(slot => slot.card && !slot.hidden) || registry.exits.length > 0)
    color: "transparent"
    implicitWidth: screen ? screen.width : 1
    implicitHeight: screen ? screen.height : 1
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "harmony-notifications"
    // Popups stay on Overlay; lower the news host, never remove its cards.
    WlrLayershell.layer: popupAbove ? WlrLayer.Top : WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    anchors {
        top: true
        bottom: true
        right: true
    }

    function fullscreen() {
        return registry.workspaceFullscreen(screen?.name || "", services.monitors || [], Hyprland.activeToplevel, services.toplevels || []);
    }
    function resolveIcon(name, desktopEntry) {
        if (name.startsWith("/") || name.includes(":"))
            return name;
        const icon = name ? Quickshell.iconPath(name, true) : "";
        if (icon)
            return icon;
        const desktop = desktopEntry ? DesktopEntries.byId(desktopEntry.replace(/\.desktop$/, "")) : null;
        return desktop?.icon ? Quickshell.iconPath(desktop.icon, true) : "";
    }
    BandRegistry {
        id: registry
        controller: root.services.notificationState
        route: root.services
        screen: root.screen
        screens: Quickshell.screens
        focusedScreen: Hyprland.focusedMonitor?.name || ""
        sizeBoost: root.boost
        frameDevicePixelRatio: root.devicePixelRatio
        animationsEnabled: root.animationsEnabled
        dismissAnimation: root.services.settings?.snapshot?.appearance?.notificationDismissAnimation || "slide"
        captureActive: root.services.notificationCaptureActive === true
        fullscreen: root.fullscreenState
        // Admission must not depend on the backer's zero-size configure phase.
        x: root.implicitWidth - width - edgeInset
        y: root.newsTop
        availableHeight: Math.max(0, root.implicitHeight - y - 8)
        popupHost: root.contentItem
        resolveIcon: root.resolveIcon
    }
    // Each input slot includes its trailing gap; exit snapshots have no region.
    mask: Region {
        Region {
            item: registry.inputItems[0] || null
        }
        Region {
            item: registry.inputItems[1] || null
        }
        Region {
            item: registry.inputItems[2] || null
        }
        Region {
            item: registry.inputItems[3] || null
        }
        Region {
            item: registry.inputItems[4] || null
        }
        Region {
            item: registry.slots.find(slot => slot.card?.menuOpen)?.card.dropdownSurface || null
        }
    }
}
// qmllint enable uncreatable-type

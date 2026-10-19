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
    readonly property var rectangles: summonedRectangles()
    readonly property var fullscreenState: fullscreen()
    readonly property bool suppressed: services.notificationCaptureActive === true || services.notificationState?.listOpen === true

    screen: panelInstance.screen
    visible: registry.selected && !suppressed && (registry.slots.some(slot => slot.card && !slot.hidden) || registry.exits.length > 0)
    color: "transparent"
    implicitWidth: screen ? screen.width : 1
    implicitHeight: screen ? screen.height : 1
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "harmony-notifications"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    anchors {
        top: true
        bottom: true
        right: true
    }

    function fullscreen() {
        return registry.workspaceFullscreen(screen?.name || "", services.monitors || [], Hyprland.activeToplevel, services.toplevels || []);
    }
    function windowRects(window) {
        if (!window || !window.visible || window.screen !== screen || !window.mask)
            return [];
        const items = [window.mask.item].concat(Array.from(window.mask.regions).map(region => region.item)).filter(Boolean);
        return items.filter(item => item.visible && item.width > 0 && item.height > 0).map(item => {
            const point = item.mapToItem(window.contentItem, 0, 0);
            // The mapped frame, not the oversized transparent layer window.
            const left = window.anchors.right ? screen.width - window.margins.right - window.width : window.margins.left;
            const reservation = window.exclusionMode === ExclusionMode.Ignore ? 0 : window.anchors.top && window.anchors.bottom ? Math.max(0, screen.height - window.height - window.margins.top - window.margins.bottom) : root.panelInstance.popup.reservedHeight;
            const top = window.anchors.top ? window.margins.top + reservation : screen.height - window.margins.bottom - window.height;
            return Qt.rect(left + point.x, top + point.y, item.width, item.height);
        });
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
    function summonedRectangles() {
        const popups = [panelInstance.popup, panelInstance.childPopup];
        const surfaces = services.notificationSurfaces || [];
        let rectangles = [];
        for (const window of popups)
            rectangles = rectangles.concat(windowRects(window));
        for (const surface of surfaces)
            rectangles = rectangles.concat(windowRects(surface.window));
        return rectangles;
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
        bands: root.rectangles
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

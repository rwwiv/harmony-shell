pragma ComponentBehavior: Bound
import QtQuick
import QtQml.Models
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "components"
import "OsdPlacement.js" as Placement
import "components/PanelStyle.js" as Style

// Platform checks are owner-run; service-free suites never map this host.
// qmllint disable uncreatable-type
PanelWindow {
    id: root
    required property var services
    required property var panelInstance
    signal historyRequested
    property bool animationsEnabled: true
    readonly property real boost: Placement.sizeBoost(root.devicePixelRatio, Style.osdReferenceScale, Style.osdMaxSizeBoost)
    readonly property real newsTop: panelInstance.popup.reservedHeight + panelInstance.popup.edgeOffset + Style.notificationExtraInset
    readonly property bool popupAbove: panelInstance.popup.visible
    readonly property var fullscreenState: fullscreen()
    readonly property bool suppressed: services.notificationCaptureActive === true || services.notificationState?.listOpen === true
    property bool fullScreenHost: false
    readonly property real framePadding: fullScreenHost ? 0 : Style.popupShadowPadding
    readonly property real surfaceTop: fullScreenHost ? 0 : Math.max(0, newsTop - framePadding - 2 * Style.spaceRelated * boost)
    readonly property real placementHeight: Math.max(1, (screen ? screen.height : 1) - surfaceTop)
    readonly property real stackHeight: {
        let height = registry.height;
        // Reserve the disclosure target before its painted height animates.
        for (const slot of registry.slots) {
            if (slot.card?.bodyExpanded)
                height += Math.max(0, slot.card.bodyViewport.expandedHeight - slot.card.bodyViewport.height);
        }
        for (const card of registry.exits)
            height = Math.max(height, card.y + card.height);
        return height;
    }
    readonly property real fittedHeight: Math.ceil(Math.min(placementHeight, Math.max(registry.y + stackHeight + framePadding, popupPlacementHost.maximumBottom + framePadding)))
    property real retainedHeight: 0
    onFittedHeightChanged: if (visible)
        retainedHeight = Math.max(retainedHeight, fittedHeight)
    onVisibleChanged: retainedHeight = visible ? fittedHeight : 0

    screen: panelInstance.screen
    visible: registry.selected && !suppressed && (registry.slots.some(slot => slot.card && !slot.hidden) || registry.exits.length > 0)
    color: "transparent"
    // Keep the right-edge slide/swipe runway, not an entire screen of blank pixels.
    implicitWidth: fullScreenHost ? (screen ? screen.width : 1) : Math.min(screen ? screen.width : 1, Math.ceil(registry.width + registry.edgeInset + framePadding))
    implicitHeight: fullScreenHost ? (screen ? screen.height : 1) : Math.min(placementHeight, Math.max(fittedHeight, retainedHeight))
    margins.top: surfaceTop
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "harmony-notifications"
    // Popups stay on Overlay; lower the news host, never remove its cards.
    WlrLayershell.layer: popupAbove ? WlrLayer.Top : WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    anchors {
        top: true
        bottom: root.fullScreenHost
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
    function activationTarget(entry) {
        const normalize = value => String(value || "").trim().replace(/\.desktop$/, "").toLowerCase();
        const id = normalize(entry?.desktopEntry);
        if (!id)
            return null;
        const desktop = DesktopEntries.byId(String(entry.desktopEntry).trim().replace(/\.desktop$/, ""));
        const identities = [id, normalize(desktop?.startupClass)].filter(Boolean);
        const matches = ToplevelManager.toplevels.values.filter(window => {
            const application = DesktopEntries.byId(window.appId);
            return [normalize(window.appId), normalize(application?.startupClass)].some(identity => identity && identities.includes(identity));
        });
        // Let the sender choose when several windows could own this notification.
        return matches.length === 1 ? matches[0] : null;
    }
    function invokeEntry(entry, identifier) {
        // Native invocation can synchronously remove the entry and its artwork.
        const target = identifier === "default" ? activationTarget(entry) : null;
        if (!services.notificationState.invokeEntry(entry, identifier))
            return false;
        // Passive news never takes keyboard focus. Explicit default activation
        // uses the shell's toplevel request instead of relying on the sender.
        if (target && ToplevelManager.toplevels.values.includes(target) && !target.activated)
            target.activate();
        return true;
    }
    PopupPlacementHost {
        id: popupPlacementHost
        availableHeight: root.placementHeight
    }
    BandRegistry {
        id: registry
        parent: popupPlacementHost
        adwaita: root.services.adwaitaPopupTheme ?? null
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
        y: root.newsTop - root.surfaceTop
        availableHeight: Math.max(0, (root.screen ? root.screen.height : 1) - root.newsTop - Style.spaceRelated)
        popupHost: popupPlacementHost
        resolveIcon: root.resolveIcon
        invokeAction: root.invokeEntry
        onHistoryRequested: root.historyRequested()
        // BandRegistry compares paint by value. A new owner can supply identical
        // captions, but its commands must still replace any pressed/open ones.
        onChanged: {
            for (const slot of registry.slots) {
                if (slot.card)
                    slot.card.presentedActions = registry.live.find(entry => entry.key === slot.key)?.actions;
            }
        }
    }
    // Each input slot includes its trailing gap; exit snapshots have no region.
    Instantiator {
        model: registry.inputItems.length
        delegate: Region {
            required property int index
            item: registry.inputItems[index] || null
        }
        onObjectAdded: (index, object) => inputMask.regions.push(object)
    }
    mask: Region {
        id: inputMask
        Region {
            item: registry.slots.find(slot => slot.card?.menuOpen)?.card.dropdownSurface || null
        }
    }
}
// qmllint enable uncreatable-type

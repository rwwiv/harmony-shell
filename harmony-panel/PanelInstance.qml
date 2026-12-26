pragma ComponentBehavior: Bound

import QtQuick
import "components" as Shared
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "PopupPlacement.js" as PopupPlacement
import "OsdPlacement.js" as OsdPlacement
import "components/PanelStyle.js" as Style
import "InputLevel.js" as InputLevel

Scope {
    id: root
    required property var services
    required property var coordinator
    required property var screen
    property bool presentationVisible: true
    property bool animationsEnabled: true
    onAnimationsEnabledChanged: if (!animationsEnabled)
        edge?.setRevealed(edge.revealed, false)
    property bool wallpaperTrace: false
    readonly property int barHeight: 34
    property bool osdFullscreen: OsdPlacement.fullscreen(screen ? screen.name : "", services.monitors || [], services.toplevels || [], Hyprland.activeToplevel)
    readonly property bool barVisible: presentationVisible
    readonly property alias osdPresentation: osdPresentation
    readonly property alias standaloneOsd: osdHost.item
    onPresentationVisibleChanged: {
        if (!presentationVisible && coordinator && sharedPopup) {
            coordinator.dismiss(root);
            sharedPopup.cancelMapping();
        }
    }
    onScreenChanged: {
        edge?.resetReveal();
        if (coordinator && sharedPopup) {
            coordinator.dismiss(root);
            sharedPopup.cancelMapping();
        }
    }
    readonly property var workspaceSettings: services.settings ? services.settings.snapshot.workspaces : null
    readonly property int edgeInset: services.settings ? services.settings.snapshot.panel.edgeInset : Style.panelEdgeInset
    readonly property var panelSettings: services.settings?.snapshot.panel ?? null
    readonly property var reservedWidths: panelSettings?.reservedCenterWidths ?? ({})
    readonly property int reservedCenterWidth: Object.prototype.hasOwnProperty.call(reservedWidths, screen?.name)
        ? reservedWidths[screen.name] : 0
    // Substitute service-free content in hidden geometry tests, using the real host.
    property Component contentComponent: buttons
    property Component leftContentComponent: workspaces
    // Admit the sensor to the existing native grab even before dwell.
    readonly property var bar: edge.visible ? edge : panel
    readonly property alias popup: sharedPopup
    readonly property Item trayControl: content.loadedContent?.trayControl ?? null
    readonly property alias calendarControl: clockButton
    readonly property Item networkControl: content.loadedContent?.networkControl ?? null
    readonly property Item historyControl: content.loadedContent?.historyControl ?? null
    // Keep the hidden menu alive while its action handler finishes.
    // Global active references still clear immediately on dismissal.
    property var selectedControl: null
    readonly property bool ownsPopup: coordinator.owner === root
    readonly property var monitor: (services.monitors || []).find(monitor => monitor.name === root.screen?.name) ?? null
    readonly property var activeWorkspace: monitor?.activeWorkspace ?? null
    readonly property bool activeWorkspaceFullscreen: activeWorkspace?.hasFullscreen === true
    property var popupWorkspace: null
    onActiveWorkspaceChanged: {
        edge.resetReveal();
        dismissOnFullscreenWorkspace();
    }
    onActiveWorkspaceFullscreenChanged: dismissOnFullscreenWorkspace()

    function dismissOnFullscreenWorkspace() {
        // Workspace selection and its fullscreen readback can arrive separately.
        // Only dismiss a panel carried from another workspace, not one explicitly
        // opened over the current fullscreen app.
        if (!sharedPopup.opened || !popupWorkspace || !activeWorkspace || activeWorkspace === popupWorkspace || activeWorkspace.hasFullscreen !== true)
            return;
        coordinator.dismiss(root);
        sharedPopup.cancelMapping();
    }
    Component.onCompleted: coordinator.registerHost(root)
    Component.onDestruction: coordinator.unregisterHost(root)

    BarHint {
        screen: root.screen
        bar: edge.presenting ? edge : panel
        barHeight: root.barHeight
        reservedHeight: panel.exclusiveZone
        delay: root.services.settings?.snapshot.panel.hintDelayMs ?? 1500
        control: {
            if (!root.barVisible || root.coordinator.visible || root.services.moduleDragBlocked
                    || content.loadedContent?.dragging)
                return null;
            if (clockButton.visible && clockButton.hintHovered)
                return clockButton;
            if (nowPlayingButton.visible && nowPlayingButton.hintHovered)
                return nowPlayingButton;
            if (content.loadedContent?.controlsControl?.hintHovered)
                return content.loadedContent.controlsControl;
            return content.loadedContent?.hintControl ?? null;
        }
    }

    PanelPopover {
        id: sharedPopup
        continuityEnabled: root.services.settings?.snapshot.panel.popupContinuity !== false
        screenshotBusy: root.services.screenshotBusy === true
        keyboardSuspended: root.services.sessionConfirmation?.blocking === true
        animationsEnabled: root.animationsEnabled
        panelWindow: edge.presenting ? edge : panel
        reservedHeight: panel.exclusiveZone
        panelHeight: root.barHeight
        placement: "top"
        horizontalAlignment: PopupPlacement.alignmentFor(triggerItem)
        triggerItem: root.selectedControl?.popupAnchor ?? root.selectedControl
        // Retain the closing frame, not a hidden copy of notification text.
        contentComponent: root.selectedControl === root.historyControl && !root.ownsPopup && !retained
            ? null : root.selectedControl?.menuComponent ?? null
        onOpenedChanged: root.popupWorkspace = sharedPopup.opened ? root.activeWorkspace : null
        onDismissed: root.coordinator.dismiss(root)
        onOpeningFocusRequested: keyboard => {
            // PanelPopover measures its anchor immediately after this signal.
            edge.settleForInteraction();
            popupGrab.beginOpening(keyboard && !sharedPopup.modalGrab, sharedPopup);
        }
        onKeyboardFocusRequested: explicitRequest => root.focusPopup(explicitRequest)
    }

    function openHistory(keyboard, closeOnly = false) {
        const control = historyControl;
        if (!control || !root.services.notificationState?.historyAvailable || root.services.moduleDragBlocked)
            return;
        if (!closeOnly && !(coordinator.owner === root && coordinator.current === control && coordinator.visible)
                && !root.services.notificationState.history.presentable) {
            root.services.notificationState.deferHistory(root, keyboard);
            return;
        }
        sharedPopup.keyboardOpening = keyboard;
        coordinator.toggle(root, control, "notifications", closeOnly);
        // Build the cards before a retained frame can paint the empty layout.
        if (sharedPopup.opened && coordinator.current === control && sharedPopup.menu)
            sharedPopup.resetVisibleContent();
        else if (!sharedPopup.opened)
            sharedPopup.keyboardOpening = false;
    }

    function openTray(keyboard) {
        const control = trayControl;
        if (!control || !control.visible) {
            sharedPopup.keyboardOpening = false;
            return false;
        }
        sharedPopup.keyboardOpening = keyboard;
        coordinator.toggle(root, control, "tray");
        if (!sharedPopup.opened)
            sharedPopup.keyboardOpening = false;
        return sharedPopup.opened;
    }

    function openCalendar(keyboard) {
        if (!clockButton.visible) {
            sharedPopup.keyboardOpening = false;
            return false;
        }
        sharedPopup.keyboardOpening = keyboard;
        coordinator.toggle(root, clockButton, "calendar");
        if (!sharedPopup.opened)
            sharedPopup.keyboardOpening = false;
        return sharedPopup.opened;
    }

    function openNetwork(keyboard) {
        const control = networkControl;
        if (!control || !control.visible) {
            sharedPopup.keyboardOpening = false;
            return false;
        }
        sharedPopup.keyboardOpening = keyboard;
        coordinator.toggle(root, control, "network");
        if (!sharedPopup.opened)
            sharedPopup.keyboardOpening = false;
        return sharedPopup.opened;
    }

    // Admit every bar so a cross-screen click reaches its module, too.
    // Only the owner's local grab is active; popups never change screens.
    function focusPopup(explicitRequest) {
        if (!ownsPopup || !sharedPopup.opened)
            return;
        popupGrab.requestFocus(sharedPopup, explicitRequest);
    }

    NativeFocusHandoff {
        id: popupGrab
        modalGrab: sharedPopup.modalGrab
        targetWindow: sharedPopup
        windows: [sharedPopup].concat(root.coordinator.bars)
        outsideSurfaces: [sharedPopup.outsideSurface]
        outsideInnerLayers: sharedPopup.outsideInnerLayers
        opened: root.ownsPopup && sharedPopup.opened
        ready: opened && sharedPopup.mappedFrameSubmitted && !sharedPopup.screenshotBusy && !sharedPopup.keyboardSuspended
        onDismissed: {
            root.coordinator.dismiss(root);
        }
    }

    OsdPresentationState {
        id: osdPresentation
        controller: root.services.osd || null
        screen: root.screen
        available: root.services.primaryPanel === true
        animationsEnabled: root.animationsEnabled
        barVisible: root.barVisible
        fullscreen: root.osdFullscreen
    }
    Loader {
        // Layer-shell namespace cannot change after connection. Recreate only
        // this passive host when the shell's local animation opt-out changes.
        id: osdHost
        sourceComponent: root.animationsEnabled ? animatedOsd : staticOsd
        Component {
            id: animatedOsd
            OsdSurface {
                screen: root.screen
                presentation: osdPresentation
            }
        }
        Component {
            id: staticOsd
            OsdSurface {
                screen: root.screen
                presentation: osdPresentation
                surfaceNamespace: "harmony-osd-static"
            }
        }
    }

    // Platform panel and grouped margins are absent from exported metadata.
    // qmllint disable uncreatable-type unqualified unresolved-type
    PanelWindow {
        id: edge
        // Hyprland's workspace flag includes maximized windows. Only internal
        // FSMODE_FULLSCREEN covers Top; fullscreenClient can differ independently.
        readonly property var fullscreenWindow: {
            if (!root.services.fullscreenEdgeReveal || !root.monitor || !root.barVisible || root.services.moduleDragBlocked)
                return null;
            const special = root.monitor.lastIpcObject?.specialWorkspace?.address;
            return root.services.toplevels.find(window => {
                const client = window.lastIpcObject;
                if (client?.fullscreen !== 2 || !client.mapped || client.hidden || client.monitor !== root.monitor.id)
                    return false;
                return special ? client.workspace?.address === special
                    : !!root.activeWorkspace && window.workspace === root.activeWorkspace;
            }) ?? null;
        }
        property bool revealed: false
        readonly property int hoverGrace: 4
        property real slideProgress: 0
        readonly property bool graceActive: revealed && slideProgress === 1
        readonly property bool presenting: revealed || slideProgress > 0
        readonly property int exposedHeight: Math.round(root.barHeight * slideProgress)
        NumberAnimation {
            id: slide
            target: edge
            property: "slideProgress"
            duration: Style.barSlideDuration
        }
        function settleForInteraction() {
            if (presenting && (!revealed || slideProgress !== 1))
                setRevealed(true, false);
        }
        function setRevealed(show, animate = true) {
            slide.stop();
            revealed = show;
            const target = show ? 1 : 0;
            if (!animate || !root.animationsEnabled) {
                slideProgress = target;
                return;
            }
            slide.from = slideProgress;
            slide.to = target;
            slide.easing.type = show ? Easing.OutCubic : Easing.InCubic;
            slide.start();
        }
        onFullscreenWindowChanged: resetReveal()
        function resetReveal() {
            dwell.stop();
            if (revealed) {
                root.coordinator.dismiss(root);
                sharedPopup.cancelMapping();
            }
            setRevealed(false, false);
            if (fullscreenWindow && pointer.hovered && pointer.point.position.y < 1)
                dwell.restart();
        }

        screen: root.screen
        visible: !!fullscreenWindow
        WlrLayershell.namespace: "harmony-panel"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore
        anchors.top: true
        anchors.left: true
        anchors.right: true
        implicitWidth: root.screen?.width ?? 0
        implicitHeight: root.barHeight + hoverGrace
        color: "transparent"
        // Expand the input region in place. Mapping another window under a
        // stationary pointer would depend on a new Wayland enter event.
        mask: Region {
            item: edgeInput
        }
        Item {
            id: edgeInput
            width: parent.width
            // Only the settled bar gets a hover margin. Exit releases it at once.
            height: !edge.revealed ? 1 : edge.graceActive
                ? root.barHeight + edge.hoverGrace : Math.max(1, edge.exposedHeight)
            // Some button hit areas extend past the clipped artwork.
            MouseArea {
                visible: edge.graceActive
                z: 1
                y: root.barHeight
                width: parent.width
                height: edge.hoverGrace
                hoverEnabled: true
                acceptedButtons: Qt.AllButtons
                onWheel: wheel => wheel.accepted = true
            }
            HoverHandler {
                id: pointer
                enabled: edge.visible
                onHoveredChanged: {
                    if (hovered && !edge.revealed && edge.presenting)
                        edge.setRevealed(true);
                    else if (hovered && !edge.revealed)
                        dwell.restart();
                    else
                        dwell.stop();
                }
            }
            PointHandler {
                id: held
                acceptedButtons: Qt.AllButtons
            }
        }
        Timer {
            id: dwell
            interval: 180
            onTriggered: {
                if (edge.visible && pointer.hovered && pointer.point.position.y < 1)
                    edge.setRevealed(true, !sharedPopup.retained);
            }
        }
        Timer {
            interval: 120
            running: edge.revealed && !pointer.hovered && !held.active && !sharedPopup.retained && !content.loadedContent?.dragging
            onTriggered: edge.setRevealed(false)
        }
    }
    PanelWindow {
        id: panel
        screen: root.screen
        visible: root.barVisible
        onVisibleChanged: {
            if (!visible && root.coordinator && sharedPopup) {
                root.coordinator.dismiss(root);
                sharedPopup.cancelMapping();
            }
        }
        WlrLayershell.namespace: "harmony-panel"
        // Fullscreen visibility belongs to the compositor, not a layer switch.
        WlrLayershell.layer: WlrLayer.Top
        anchors {
            top: true
            left: true
            right: true
        }
        // Native margins default to zero; avoid a redundant grouped binding.
        // [native-v0.3.1: quickshell-core.qmltypes:615-622; src/core/types.hpp:72-75;
        // src/wayland/wlr_layershell/wlr_layershell.hpp:195; owner check unchanged bar placement]
        // qmllint enable uncreatable-type unqualified unresolved-type
        // Opposing anchors constrain the mapped host; this also sizes hidden hosts.
        // Content changes must never resize the native surface, even at endpoints.
        implicitWidth: root.screen ? root.screen.width : 0
        implicitHeight: root.barHeight
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: root.services.primaryPanel === true ? root.barHeight : 0
        color: "transparent"
        mask: Region {
            width: panel.width
            height: root.barHeight
        }
        Connections {
            target: root.wallpaperTrace ? panel.contentItem.Window.window : null
            function onFrameSwapped() {
                console.info("harmony wallpaper: bar first frame output=" + root.screen?.name);
                root.wallpaperTrace = false;
            }
        }
        Rectangle {
            id: frame
            // Move one visual tree, including the live tray and popup anchors.
            parent: edge.presenting ? edgeInput : panel.contentItem
            y: edge.presenting ? edge.exposedHeight - height : 0
            clip: edge.presenting
            enabled: !edge.presenting || edge.revealed
            objectName: "panelFrame"
            width: parent.width
            height: root.barHeight
            color: Shared.PopupStyle.barSurface
            // Keep a centered exclusion in logical coordinates on this output only.
            readonly property int reservedWidth: Math.min(root.reservedCenterWidth, Math.floor(width / 2))
            readonly property real reserveLeft: Math.floor((width - reservedWidth) / 2)
            readonly property real reserveRight: reserveLeft + reservedWidth
            readonly property real notchDotsX: reserveLeft - cornerIndicators.width - (Style.barNowPlayingClockGap - 4)
            readonly property bool clockOnRight: reservedWidth > 0 || root.panelSettings?.clockPosition === "right"
            readonly property real controlsX: width - content.edgeMargin - (content.loadedContent?.controlsControl?.width ?? 0)
            readonly property real rightClockX: controlsX - clockButton.width
            readonly property bool rightClockFits: clockButton.available && rightClockX >= 8 + (reservedWidth > 0
                ? reserveRight + (cornerIndicators.recordingVisible ? cornerIndicators.targetWidth : 0)
                : workspaceRight)
            // The right-aligned clock's slot already pads the text from its neighbors.
            readonly property real statusRight: clockOnRight && rightClockFits ? rightClockX : controlsX
            readonly property real workspaceInset: content.edgeMargin + 4
            readonly property real workspaceRight: workspaceInset + leftContent.width
            readonly property real unreservedMediaRight: statusRight - content.width - 8
        }
        // Follow the owning control through row moves without reserving space.
        Rectangle {
            readonly property var owner: root.ownsPopup && sharedPopup.opened ? sharedPopup.triggerItem : null
            parent: owner ?? frame
            visible: !!owner && root.services.settings?.snapshot.panel.activeUnderline !== false
            width: 16
            height: 2
            radius: 1
            // Network's fixed layout bounds are half a pixel left of its artwork.
            x: (owner?.iconCenterX ?? 0) + (owner === root.networkControl ? 0.5 : 0) - width / 2
            // The control is vertically centered in the bar, not bar-height.
            y: parent ? parent.mapFromItem(frame, 0, frame.height - height).y : 0
            z: 2
            color: Shared.PopupStyle.barForeground
        }
        Item {
            // Even an oversized workspace strip must yield the stop target.
            parent: frame
            width: Math.max(0, frame.reservedWidth > 0 ? frame.reserveLeft
                : cornerIndicators.atEdge ? content.x + content.width : frame.width - content.edgeMargin)
            height: frame.height
            clip: cornerIndicators.atEdge && leftContent.x + leftContent.width > width
            Loader {
                id: leftContent
                objectName: "panelLeftContent"
                anchors.left: parent.left
                // Match Controls' ink inset: workspaces have 4px less inner padding.
                anchors.leftMargin: frame.workspaceInset
                anchors.verticalCenter: parent.verticalCenter
                sourceComponent: root.leftContentComponent
            }
        }
        Loader {
            id: content
            parent: frame
            objectName: "panelRightContent"
            readonly property var loadedContent: item
            readonly property real edgeMargin: Math.max(0, (root.edgeInset - 4) / 2) + 4
            x: frame.statusRight - width - (cornerIndicators.atEdge ? cornerIndicators.targetWidth + 8 : 0)
            anchors.verticalCenter: frame.verticalCenter
            sourceComponent: root.contentComponent
        }
        ClockButton {
            id: clockButton
            adwaita: root.services.adwaitaPopupTheme ?? null
            parent: frame
            animationsEnabled: root.animationsEnabled
            objectName: "panelClock"
            compactPadding: frame.clockOnRight
            readonly property string popupAlignment: frame.clockOnRight ? "right" : "center"
            x: frame.clockOnRight ? frame.rightClockX : Math.round((frame.width - width) / 2)
            anchors.verticalCenter: frame.verticalCenter
            now: root.services.clock ? root.services.clock.date : new Date(NaN)
            calendarState: root.services.calendarState || null
            accountsRunner: root.services.onlineAccountsActions || null
            onClosePopupRequested: root.coordinator.dismiss(root)
            // Give the cluster only unused left padding; text and layout stay fixed.
            pointerLeftInset: !frame.clockOnRight && cornerIndicators.visible && !cornerIndicators.atEdge
                ? Math.max(0, cornerIndicators.x + cornerIndicators.width - x) : 0
            visible: frame.clockOnRight ? frame.rightClockFits : available
                && (!leftContent.item || leftContent.width === 0 || (cornerIndicators.count ? cornerIndicators.preferredX - cornerIndicators.hitPadding : x) >= frame.workspaceRight + 8)
                && x + width + 8 <= content.x
            anyPopupOpen: root.coordinator.visible
            popupActive: root.ownsPopup && root.coordinator.current === clockButton && sharedPopup.opened
            onPopupRequested: root.coordinator.toggle(root, clockButton, "calendar", clockButton.closeRequested)
            onVisibleChanged: {
                if (!visible && root.coordinator.current === clockButton)
                    root.coordinator.dismiss(root);
            }
        }
        NowPlayingButton {
            id: nowPlayingButton
            adwaita: root.services.adwaitaPopupTheme ?? null
            parent: frame
            objectName: "panelNowPlaying"
            readonly property string popupAlignment: "center"
            animationsEnabled: root.animationsEnabled
            media: root.services.media || null
            // The reservation supplies its own clearance; keep the whole hit area outside it.
            leadingTrim: frame.reservedWidth > 0 ? 6 : 0
            x: frame.reservedWidth > 0 ? frame.reserveRight
                : frame.clockOnRight ? content.x - 8 - width
                : clockButton.x + clockButton.layoutBounds.x + clockButton.layoutBounds.width + Style.barNowPlayingClockGap - layoutBounds.x
            screenWidth: root.screen ? root.screen.width : 0
            anchors.verticalCenter: frame.verticalCenter
            // An open player survives playback, artwork and source gaps.
            readonly property bool wanted: root.services.settings?.snapshot.panel.nowPlaying !== false && available
            visible: wanted && (frame.reservedWidth > 0 ? x + width + 8 <= content.x
                : frame.clockOnRight ? x >= frame.workspaceRight + 8 : clockButton.visible && x + width + 8 <= content.x)
            anyPopupOpen: root.coordinator.visible
            popupActive: root.ownsPopup && root.coordinator.current === nowPlayingButton && sharedPopup.opened
            onPopupRequested: root.coordinator.toggle(root, nowPlayingButton, "media", nowPlayingButton.closeRequested)
            onVisibleChanged: {
                if (!visible && root.coordinator.current === nowPlayingButton)
                    root.coordinator.dismiss(root);
            }
        }
        CornerIndicators {
            id: cornerIndicators
            parent: frame
            animationsEnabled: root.animationsEnabled
            objectName: "panelCornerIndicators"
            controller: root.services.recordingState || null
            dndEnabled: root.services.dndState ? root.services.dndState.enabled : null
            inhibited: root.services.idleState ? root.services.idleState.enabled : null
            // Optical compensation: 5px dots sit 4px closer than 18px Now playing artwork.
            // Exclude the clock slot and trailing dot canvas padding from the gap.
            readonly property real mediaStart: frame.unreservedMediaRight - nowPlayingButton.width
            readonly property real preferredX: frame.reservedWidth > 0 ? frame.notchDotsX
                : frame.clockOnRight ? (nowPlayingButton.wanted && mediaStart >= frame.workspaceRight + 8 ? mediaStart : frame.unreservedMediaRight) - width - 4
                : clockButton.x - width - (Style.barNowPlayingClockGap - 4) + clockButton.layoutBounds.x + 1
            // Test the unreserved layout so moving the modules cannot undo the reservation.
            readonly property bool fits: preferredX - hitPadding >= frame.workspaceRight + 8
                && preferredX + width + 8 <= (frame.reservedWidth > 0 ? frame.reserveLeft : frame.statusRight - content.width)
            readonly property bool atEdge: recordingVisible && !fits
            x: atEdge ? (frame.reservedWidth > 0 ? Math.max(frame.reserveRight + targetWidth, frame.statusRight) : Math.max(targetWidth, frame.statusRight)) - width : preferredX
            anchors.verticalCenter: frame.verticalCenter
            visible: count > 0 && (fits || atEdge)
            barHeight: root.barHeight
            anyPopupOpen: root.coordinator.visible
        }
    }

    Component {
        id: workspaces
        WorkspaceStrip {
            animationsEnabled: root.animationsEnabled
            animationMode: root.workspaceSettings ? root.workspaceSettings.animation : Style.workspaceAnimation
            animationDuration: root.workspaceSettings ? root.workspaceSettings.durationMs : Style.workspaceAnimationDuration
            workspaces: root.services.workspaces || []
            monitors: root.services.monitors || []
            screenName: root.screen ? root.screen.name : ""
            // Reserve the dots' full hit area even when no status is active.
            availableWidth: frame.reservedWidth > 0
                ? Math.max(0, frame.notchDotsX - cornerIndicators.hitPadding - 8 - frame.workspaceInset) : Infinity
            onActivationRequested: workspace => root.services.activateWorkspace(workspace)
        }
    }

    Component {
        id: buttons
        ModuleRow {
            id: systemButtons
            preference: root.services.moduleOrder
            disabledModules: root.services.settings?.snapshot.panel.disabledModules ?? []
            minimumX: frame.reservedWidth > 0 ? frame.reserveRight - content.x : -Infinity
            onModuleHidden: control => {
                if (control === trayButton)
                    trayDrawer.expanded = false;
                if (control && root.selectedControl === control) {
                    root.coordinator.dismiss(root);
                    sharedPopup.cancelMapping();
                }
            }
            animationsEnabled: root.animationsEnabled
            blocked: root.services.moduleDragBlocked
            onDragStarted: {
                edge.settleForInteraction();
                root.coordinator.dismiss();
            }
            Connections {
                target: Hyprland
                function onRawEvent(event) {
                    if (event.name !== "custom" || !systemButtons.canReorder)
                        return;
                    if (event.data === "harmony-bar-escape-v1") {
                        systemButtons.cancelPress();
                        return;
                    }
                    const match = /^harmony-ctrl-left-v1\|([^|]+)\|(\d+)$/.exec(String(event.data));
                    if (match && match[1] === root.screen?.name)
                        systemButtons.observeControlPress(Number(match[2]) - content.x);
                }
            }
            drawer: trayDrawer
            modules: ({
                tray: trayButton, tailscale: vpnButton, launcher: launcherButton,
                tunnels: tunnelsButton, bluetooth: bluetoothButton, network: networkButton,
                microphone: microphoneButton, volume: outputButton, battery: batteryButton,
                notifications: bell
            })
            readonly property alias historyControl: bell
            readonly property alias controlsControl: controlsButton
            readonly property Item trayControl: presented("tray") ? trayButton : null
            readonly property Item networkControl: presented("network") ? networkButton : null
            readonly property Item hintControl: trayDrawer.hintControl ?? hoveredModule
            property real centerPitch: Style.barIconCenterPitch
            readonly property string popupAlignment: "right"
            TrayInlineDrawer {
                id: trayDrawer
                objectName: "panelTrayDrawer"
                // Grows leftward: the tray dots keep their place at the drawer's right.
                items: root.services.trayItems || []
                currentControl: root.ownsPopup ? root.coordinator.current : null
                centerPitch: systemButtons.centerPitch
                animationsEnabled: root.animationsEnabled
                anyPopupOpen: root.coordinator.visible
                menuSourceComponent: Component {
                    TrayMenuSource {}
                }
                onMenuRequested: (button, keyboard) => {
                    sharedPopup.keyboardOpening = keyboard;
                    root.coordinator.toggle(root, button, "tray", false);
                }
                onDismissRequested: button => {
                    if (root.ownsPopup && root.coordinator.current === button)
                        root.coordinator.dismiss(root);
                }
                Connections {
                    target: trayButton
                    function onInlineChanged() {
                        if (!trayButton.inline)
                            trayDrawer.expanded = false;
                    }
                }
            }
            TrayModuleButton {
                id: trayButton
                objectName: "panelTray"
                z: 1
                animationsEnabled: root.animationsEnabled
                centerPitch: systemButtons.centerPitch
                items: root.services.trayItems || []
                trayGlyph: root.services.settings?.snapshot.appearance?.trayGlyph ?? "layers"
                backing: root.services.settings?.snapshot.appearance?.trayBacking ?? "tile"
                menuSourceComponent: Component {
                    TrayMenuSource {}
                }
                anyPopupOpen: root.coordinator.visible
                readonly property bool inline: root.services.settings?.snapshot.panel.trayInline === true
                open: inline ? trayDrawer.expanded : popupActive
                popupActive: root.ownsPopup && root.coordinator.current === trayButton && sharedPopup.opened
                onPopupRequested: {
                    if (inline)
                        trayDrawer.expanded = !trayDrawer.expanded;
                    else
                        root.coordinator.toggle(root, trayButton, "tray", trayButton.closeRequested);
                }
                onClosePopupRequested: root.coordinator.dismiss(root)
                onVisibleChanged: {
                    if (!visible && root.selectedControl === trayButton) {
                        root.coordinator.dismiss(root);
                        sharedPopup.cancelMapping();
                    }
                }
            }
            VpnButton {
                id: vpnButton
                adwaita: root.services.adwaitaPopupTheme ?? null
                objectName: "vpn"
                animationsEnabled: root.animationsEnabled
                centerPitch: systemButtons.centerPitch
                snapshot: root.services.vpnState.snapshot
                controller: root.services.vpnState
                onCopyRequested: value => Quickshell.clipboardText = value
                anyPopupOpen: root.coordinator.visible
                errorText: root.services.vpnState.errorText
                popupActive: root.ownsPopup && root.coordinator.current === vpnButton && sharedPopup.opened
                onPopupRequested: root.coordinator.toggle(root, vpnButton, "vpn", vpnButton.closeRequested)
                onClosePopupRequested: root.coordinator.dismiss(root)
            }
            CommandRunner {
                id: launcherActions
                operation: "launcher"
                timeoutSeconds: 10
            }
            LauncherButton {
                id: launcherButton
                objectName: "panelLauncher"
                animationsEnabled: root.animationsEnabled
                centerPitch: systemButtons.centerPitch
                visible: root.services.settings?.snapshot.panel.launcherButton === true
                anyPopupOpen: root.coordinator.visible
                errorText: launcherActions.errorText
                onActionRequested: command => {
                    root.coordinator.dismiss(root);
                    launcherActions.run(command);
                }
            }
            TunnelsButton {
                id: tunnelsButton
                adwaita: root.services.adwaitaPopupTheme ?? null
                objectName: "tunnels"
                animationsEnabled: root.animationsEnabled
                centerPitch: systemButtons.centerPitch
                controller: root.services.tunnelsState || null
                anyPopupOpen: root.coordinator.visible
                popupActive: root.ownsPopup && root.coordinator.current === tunnelsButton && sharedPopup.opened
                onPopupRequested: root.coordinator.toggle(root, tunnelsButton, "tunnels", tunnelsButton.closeRequested)
                onVisibleChanged: {
                    if (!visible && root.selectedControl === tunnelsButton) {
                        root.coordinator.dismiss(root);
                        sharedPopup.cancelMapping();
                    }
                }
            }
            BluetoothButton {
                adwaita: root.services.adwaitaPopupTheme ?? null
                id: bluetoothButton
                objectName: "bluetooth"
                animationsEnabled: root.animationsEnabled
                centerPitch: systemButtons.centerPitch
                controller: root.services.bluetoothWireless || null
                snapshot: root.services.bluetoothState.snapshot
                anyPopupOpen: root.coordinator.visible
                popupActive: root.ownsPopup && root.coordinator.current === bluetoothButton && sharedPopup.opened
                onPopupRequested: root.coordinator.toggle(root, bluetoothButton, "bluetooth", bluetoothButton.closeRequested)
            }
            NetworkButton {
                adwaita: root.services.adwaitaPopupTheme ?? null
                id: networkButton
                objectName: "network"
                animationsEnabled: root.animationsEnabled
                centerPitch: systemButtons.centerPitch
                controller: root.services.wifiWireless || null
                portalProbe: root.services.portalProbe || null
                vpnState: root.services.vpnState
                onClosePopupRequested: root.coordinator.dismiss(root)
                snapshot: root.services.networkState.snapshot
                anyPopupOpen: root.coordinator.visible
                popupActive: root.ownsPopup && root.coordinator.current === networkButton && sharedPopup.opened
                onPopupRequested: root.coordinator.toggle(root, networkButton, "network", networkButton.closeRequested)
            }
            InputLevelMonitor {
                id: inputLevelMonitor
                animationsEnabled: root.animationsEnabled
                node: root.services.audioInput.node
                enabled: InputLevel.wanted(microphoneButton.popupActive, root.services.audioInput.available, root.services.audioInput.muted)
            }
            AudioButton {
                id: microphoneButton
                adwaita: root.services.adwaitaPopupTheme ?? null
                objectName: "microphone"
                inputLevel: inputLevelMonitor.level
                inputLevelKnown: inputLevelMonitor.known
                animationsEnabled: root.animationsEnabled
                centerPitch: systemButtons.centerPitch
                anyPopupOpen: root.coordinator.visible
                controller: root.services.audioInput
                effectsController: root.services.easyEffects || null
                dictationController: root.services.dictationState || null
                streamRows: root.services.audioStreams.recordingRows
                streamError: root.services.audioStreams.errorText
                onStreamVolumeRequested: (streamId, volume) => root.services.audioStreams.setVolume(streamId, volume, true)
                popupActive: root.ownsPopup && root.coordinator.current === microphoneButton && sharedPopup.opened
                onPopupActiveChanged: if (popupActive)
                    root.services.easyEffects?.refresh()
                onPopupRequested: root.coordinator.toggle(root, microphoneButton, "microphone", microphoneButton.closeRequested)
            }
            AudioButton {
                id: outputButton
                adwaita: root.services.adwaitaPopupTheme ?? null
                objectName: "speaker"
                animationsEnabled: root.animationsEnabled
                centerPitch: systemButtons.centerPitch
                anyPopupOpen: root.coordinator.visible
                controller: root.services.audioOutput
                effectsController: root.services.easyEffects || null
                streamRows: root.services.audioStreams.playbackRows
                streamError: root.services.audioStreams.errorText
                onStreamVolumeRequested: (streamId, volume) => root.services.audioStreams.setVolume(streamId, volume, false)
                popupActive: root.ownsPopup && root.coordinator.current === outputButton && sharedPopup.opened
                onPopupActiveChanged: if (popupActive)
                    root.services.easyEffects?.refresh()
                onPopupRequested: root.coordinator.toggle(root, outputButton, "output", outputButton.closeRequested)
            }
            BatteryButton {
                id: batteryButton
                adwaita: root.services.adwaitaPopupTheme ?? null
                objectName: "battery"
                animationsEnabled: root.animationsEnabled
                centerPitch: systemButtons.centerPitch
                snapshot: root.services.batteryState.snapshot
                profiles: root.services.powerProfiles.profiles
                activeProfile: root.services.powerProfiles.activeProfile
                onProfileRequested: profile => root.services.powerProfiles.requestProfile(profile)
                anyPopupOpen: root.coordinator.visible
                errorText: root.services.batteryActions.errorText
                popupActive: root.ownsPopup && root.coordinator.current === batteryButton && sharedPopup.opened
                onPopupRequested: root.coordinator.toggle(root, batteryButton, "battery", batteryButton.closeRequested)
                onActionRequested: command => {
                    root.coordinator.dismiss(root);
                    root.services.batteryActions.run(command);
                }
                onNotifyRequested: message => root.services.batteryActions.run(["notify-send", "--urgency=low", "Battery", message])
            }
            NotificationButton {
                id: bell
                objectName: "panelNotifications"
                controller: root.services.notificationState
                visible: !!controller && root.services.settings?.snapshot.panel.notificationButton !== false
                animationsEnabled: root.animationsEnabled
                centerPitch: systemButtons.centerPitch
                readonly property Item popupAnchor: systemButtons.presented("notifications") ? bell : controlsButton
                popupActive: root.ownsPopup && root.coordinator.current === bell && sharedPopup.opened
                menuComponent: NotificationMenu {
                    adwaita: root.services.adwaitaPopupTheme ?? null
                    controller: bell.controller.history
                    dnd: bell.controller.dndState
                    groupSources: root.services.settings?.snapshot.appearance.notificationGrouping !== false
                    onCloseRequested: if (bell.popupActive) root.coordinator.dismiss(root)
                }
                onPopupRequested: root.openHistory(activeFocus, closeRequested)
                onSecondaryRequested: if (ready) root.services.dndState?.refresh(true)
            }
            ControlsButton {
                id: controlsButton
                parent: frame
                x: frame.controlsX
                y: (frame.height - height) / 2
                adwaita: root.services.adwaitaPopupTheme ?? null
                showNotifications: !systemButtons.presented("notifications")
                animationsEnabled: root.animationsEnabled
                centerPitch: systemButtons.centerPitch
                objectName: "panelControls"
                notificationController: root.services.notificationState || null
                onNotificationsRequested: keyboard => root.openHistory(keyboard)
                onClosePopupRequested: root.coordinator.dismiss(root)
                sessionController: root.services.sessionController ?? null
                sessionConfirmation: root.services.sessionConfirmation ?? null
                sessionScreen: root.screen
                sessionAvailable: root.services.sessionActionsAvailable === true
                weather: root.services.weather || null
                brightness: root.services.brightness || null
                stats: root.services.systemStats || null
                userName: root.services.controlsIdentity?.userName || ""
                hostName: root.services.controlsIdentity?.hostName || ""
                colorSchemeService: root.services.colorSchemeService || null
                inhibited: root.services.idleState.enabled
                dndEnabled: root.services.dndState ? root.services.dndState.enabled : null
                daemonStopped: root.services.idleState.daemonStopped === true
                idleBusy: root.services.idleState.actionBusy
                idleError: root.services.idleState.errorText
                dndError: root.services.dndState ? root.services.dndState.errorText : ""
                anyPopupOpen: root.coordinator.visible
                onPopupRequested: {
                    root.services.idleState.refresh(false);
                    root.coordinator.toggle(root, controlsButton, "controls", controlsButton.closeRequested);
                }
                popupActive: root.ownsPopup && root.coordinator.current === controlsButton && sharedPopup.opened
                onDndToggleRequested: if (root.services.dndState)
                    root.services.dndState.refresh(true)
                onIdleToggleRequested: root.services.idleState.refresh(true)
                onVisibleChanged: {
                    if (!visible && root.coordinator.current === controlsButton)
                        root.coordinator.dismiss(root);
                }
            }
        }
    }
}

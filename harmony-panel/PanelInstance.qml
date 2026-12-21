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
        if (coordinator && sharedPopup) {
            coordinator.dismiss(root);
            sharedPopup.cancelMapping();
        }
    }
    readonly property var workspaceSettings: services.settings ? services.settings.snapshot.workspaces : null
    readonly property int edgeInset: services.settings ? services.settings.snapshot.panel.edgeInset : Style.panelEdgeInset
    // Substitute service-free content in hidden geometry tests, using the real host.
    property Component contentComponent: buttons
    property Component leftContentComponent: workspaces
    readonly property alias bar: panel
    readonly property alias popup: sharedPopup
    readonly property Item trayControl: content.loadedContent?.trayControl ?? null
    readonly property alias calendarControl: clockButton
    readonly property Item networkControl: content.loadedContent?.networkControl ?? null
    readonly property Item historyControl: content.loadedContent?.historyControl ?? null
    // Keep the hidden menu alive while its action handler finishes.
    // Global active references still clear immediately on dismissal.
    property var selectedControl: null
    readonly property bool ownsPopup: coordinator.owner === root
    readonly property var activeWorkspace: (services.monitors || []).find(monitor => monitor.name === root.screen?.name)?.activeWorkspace || null
    readonly property bool activeWorkspaceFullscreen: activeWorkspace?.hasFullscreen === true
    property var popupWorkspace: null
    onActiveWorkspaceChanged: dismissOnFullscreenWorkspace()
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
        bar: panel
        delay: root.services.settings?.snapshot.panel.hintDelayMs ?? 1500
        control: {
            if (!root.barVisible || root.coordinator.visible || root.services.moduleDragBlocked
                    || content.loadedContent?.dragging)
                return null;
            if (clockButton.visible && clockButton.hintHovered)
                return clockButton;
            if (nowPlayingButton.visible && nowPlayingButton.hintHovered)
                return nowPlayingButton;
            return content.loadedContent?.hintControl ?? null;
        }
    }

    PanelPopover {
        id: sharedPopup
        continuityEnabled: root.services.settings?.snapshot.panel.popupContinuity !== false
        screenshotBusy: root.services.screenshotBusy === true
        animationsEnabled: root.animationsEnabled
        panelWindow: panel
        panelHeight: root.barHeight
        placement: "top"
        horizontalAlignment: PopupPlacement.alignmentFor(triggerItem)
        triggerItem: root.selectedControl?.popupAnchor ?? root.selectedControl
        // Retain the closing frame, not a hidden copy of notification text.
        contentComponent: root.selectedControl === root.historyControl && !root.ownsPopup && !retained
            ? null : root.selectedControl?.menuComponent ?? null
        onOpenedChanged: root.popupWorkspace = sharedPopup.opened ? root.activeWorkspace : null
        onDismissed: root.coordinator.dismiss(root)
        onOpeningFocusRequested: keyboard => popupGrab.beginOpening(keyboard && !sharedPopup.modalGrab, sharedPopup)
        onKeyboardFocusRequested: explicitRequest => root.focusPopup(explicitRequest)
    }

    function openHistory(keyboard, closeOnly = false) {
        const control = historyControl;
        if (!control || !root.services.notificationState?.historyAvailable || root.services.moduleDragBlocked)
            return;
        sharedPopup.keyboardOpening = keyboard;
        coordinator.toggle(root, control, "notifications", closeOnly);
        if (!sharedPopup.opened)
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
        ready: opened && sharedPopup.mappedFrameSubmitted && !sharedPopup.screenshotBusy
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
            item: frame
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
            objectName: "panelFrame"
            anchors.top: parent.top
            width: parent.width
            height: root.barHeight
            color: Shared.PopupStyle.barSurface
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
            x: (owner?.iconCenterX ?? 0) + (owner?.glyphOffsetX ?? 0) + (owner === root.networkControl ? 0.5 : 0) - width / 2
            // The control is vertically centered in the bar, not bar-height.
            y: parent ? parent.mapFromItem(frame, 0, frame.height - height).y : 0
            z: 2
            color: Shared.PopupStyle.barForeground
        }
        Item {
            // Even an oversized workspace strip must yield the stop target.
            width: Math.max(0, frame.width - content.anchors.rightMargin)
            height: frame.height
            clip: cornerIndicators.atEdge && leftContent.x + leftContent.width > width
            Loader {
                id: leftContent
                objectName: "panelLeftContent"
                anchors.left: parent.left
                // Match Controls' ink inset: workspaces have 4px less inner padding.
                anchors.leftMargin: content.edgeMargin + 4
                anchors.verticalCenter: parent.verticalCenter
                sourceComponent: root.leftContentComponent
            }
        }
        Loader {
            id: content
            objectName: "panelRightContent"
            readonly property var loadedContent: item
            anchors.right: parent.right
            readonly property real edgeMargin: Math.max(0, (root.edgeInset - 4) / 2) + 4
            anchors.rightMargin: cornerIndicators.atEdge ? cornerIndicators.edgeInset + cornerIndicators.targetWidth + 8 : edgeMargin
            anchors.verticalCenter: frame.verticalCenter
            sourceComponent: root.contentComponent
        }
        ClockButton {
            id: clockButton
            animationsEnabled: root.animationsEnabled
            objectName: "panelClock"
            readonly property string popupAlignment: "center"
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: frame.verticalCenter
            now: root.services.clock ? root.services.clock.date : new Date(NaN)
            calendarState: root.services.calendarState || null
            accountsRunner: root.services.onlineAccountsActions || null
            onClosePopupRequested: root.coordinator.dismiss(root)
            // Give the cluster only unused left padding; text and layout stay fixed.
            pointerLeftInset: cornerIndicators.visible && !cornerIndicators.atEdge ? Math.max(0, cornerIndicators.x + cornerIndicators.width - x) : 0
            // Hide rather than move off-center when either group reaches us.
            visible: available && (!leftContent.item || leftContent.width === 0 || (cornerIndicators.count ? cornerIndicators.preferredX - cornerIndicators.hitPadding : x) >= leftContent.x + leftContent.width + 8) && x + width + 8 <= content.x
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
            objectName: "panelNowPlaying"
            readonly property string popupAlignment: "center"
            animationsEnabled: root.animationsEnabled
            media: root.services.media || null
            anchors.left: clockButton.right
            // Measure from ink: subtract both buttons' slot padding.
            anchors.leftMargin: Style.barNowPlayingClockGap - (clockButton.width - clockButton.layoutBounds.x - clockButton.layoutBounds.width) - layoutBounds.x
            screenWidth: root.screen ? root.screen.width : 0
            anchors.verticalCenter: frame.verticalCenter
            // An open player survives playback, artwork and source gaps.
            readonly property bool wanted: root.services.settings?.snapshot.panel.nowPlaying !== false && available
            // Like the clock, hide rather than crowd the status icons.
            visible: wanted && clockButton.visible && x + width + 8 <= content.x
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
            animationsEnabled: root.animationsEnabled
            objectName: "panelCornerIndicators"
            controller: root.services.recordingState || null
            dndEnabled: root.services.dndState ? root.services.dndState.enabled : null
            inhibited: root.services.idleState ? root.services.idleState.enabled : null
            // Optical compensation: 5px dots sit 4px closer than 18px Now playing artwork.
            // Exclude the clock slot and trailing dot canvas padding from the gap.
            readonly property real preferredX: clockButton.x - width - (Style.barNowPlayingClockGap - 4) + clockButton.layoutBounds.x + 1
            // Test the unreserved layout so moving the modules cannot undo the reservation.
            readonly property bool fits: preferredX - hitPadding >= leftContent.x + leftContent.width + 8 && preferredX + width + 8 <= frame.width - content.edgeMargin - content.width
            readonly property bool atEdge: recordingVisible && !fits
            readonly property real edgeInset: Math.min(content.edgeMargin, Math.max(0, frame.width - targetWidth))
            x: atEdge ? frame.width - edgeInset - width : preferredX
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
            onActivationRequested: workspace => root.services.activateWorkspace(workspace)
        }
    }

    Component {
        id: buttons
        ModuleRow {
            id: systemButtons
            preference: root.services.moduleOrder
            animationsEnabled: root.animationsEnabled
            blocked: root.services.moduleDragBlocked
            onDragStarted: root.coordinator.dismiss()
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
                notifications: bell, controls: controlsButton
            })
            readonly property alias historyControl: bell
            readonly property alias trayControl: trayButton
            readonly property alias networkControl: networkButton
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
                objectName: "battery"
                // Light percentage text before narrow 和 reads as a hole at the full pitch.
                trailingTrim: systemButtons.visibleAfter(batteryButton) === controlsButton ? Style.barControlsAfterBatteryTrim : 0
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
                // The battery's wider artwork leaves less visible space on this side.
                glyphOffsetX: systemButtons.visibleAfter(outputButton) === bell && systemButtons.visibleAfter(bell) === batteryButton ? -3 : 0
                readonly property Item popupAnchor: visible ? bell : controlsButton
                popupActive: root.ownsPopup && root.coordinator.current === bell && sharedPopup.opened
                menuComponent: NotificationMenu {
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
                showNotifications: !bell.visible
                animationsEnabled: root.animationsEnabled
                centerPitch: systemButtons.centerPitch
                objectName: "panelControls"
                notificationController: root.services.notificationState || null
                onNotificationsRequested: keyboard => root.openHistory(keyboard)
                sessionController: root.services.sessionController ?? null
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

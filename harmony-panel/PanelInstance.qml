pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "PopupPlacement.js" as PopupPlacement
import "OsdPlacement.js" as OsdPlacement
import "components/PanelStyle.js" as Style
import "Bluetooth.js" as BluetoothView
import "InputLevel.js" as InputLevel

Scope {
    id: root
    required property var services
    required property var coordinator
    required property var screen
    property bool presentationVisible: true
    property bool animationsEnabled: true
    readonly property bool focusFollowsPointer: services.settings?.snapshot?.interaction?.focusFollowsPointer === true
    readonly property int barHeight: 38
    // panel.studyLayout chooses Controls and the bar; without settings the study shows.
    readonly property bool desktopStudyEnabled: services.settings?.snapshot.panel.studyLayout !== false
    signal captureRequested(string mode, var screen)
    onCaptureRequested: (mode, screen) => root.services.requestCapture(screen, mode)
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
    // Dismiss before the menu and the two modules swap: this handler connects
    // before the row's bindings, so it runs first (MotionPropagationFixture).
    onDesktopStudyEnabledChanged: {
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
    readonly property alias childPopup: connectivityPopup
    Loader {
        active: root.services.primaryPanel === true && !!root.services.notificationState && root.services.notificationState.remote !== true
        sourceComponent: Component {
            NotificationSurface {
                services: root.services
                panelInstance: root
                animationsEnabled: root.animationsEnabled
            }
        }
    }
    readonly property Item trayControl: content.loadedContent?.trayControl ?? null
    readonly property alias calendarControl: clockButton
    readonly property Item networkControl: content.loadedContent?.networkControl ?? null
    // Keep the hidden menu alive while its action handler finishes (notably Mixer).
    // Global active references still clear immediately on dismissal.
    property var selectedControl: null
    onSelectedControlChanged: connectivityPopup.close(false)
    readonly property bool ownsPopup: coordinator.owner === root
    Component.onCompleted: coordinator.registerHost(root)
    Component.onDestruction: coordinator.unregisterHost(root)

    PanelPopover {
        id: sharedPopup
        animationsEnabled: root.animationsEnabled
        childPopup: connectivityPopup
        focusFollowsPointer: root.focusFollowsPointer
        panelWindow: panel
        panelHeight: root.barHeight
        placement: "top"
        horizontalAlignment: PopupPlacement.alignmentFor(root.selectedControl)
        triggerItem: root.selectedControl
        contentComponent: root.selectedControl ? root.selectedControl.menuComponent : null
        onDismissed: root.coordinator.dismiss(root)
        onOpeningFocusRequested: keyboard => popupGrab.beginOpening(keyboard, sharedPopup)
        onKeyboardFocusRequested: explicitRequest => root.focusPopup(sharedPopup, explicitRequest)
    }

    ConnectivityPopover {
        id: connectivityPopup
        animationsEnabled: root.animationsEnabled
        parentPopup: sharedPopup
        focusFollowsPointer: root.focusFollowsPointer
        onOpeningFocusRequested: keyboard => popupGrab.beginOpening(keyboard, connectivityPopup)
        onKeyboardFocusRequested: explicitRequest => root.focusPopup(connectivityPopup, explicitRequest)
    }
    Connections {
        target: sharedPopup.menu
        ignoreUnknownSignals: true
        function onDetailsRequested(destination, origin) {
            connectivityPopup.open(destination === "bluetooth" ? bluetoothDetails : tailscaleDetails, origin);
        }
        function onTrayMenuRequested() {
            connectivityPopup.close(false);
            sharedPopup.requestKeyboardFocus(false);
        }
    }
    Component {
        id: bluetoothDetails
        BluetoothMenu {
            animationsEnabled: root.animationsEnabled
            controller: root.services.bluetoothWireless || null
            bluetoothState: BluetoothView.view(root.services.bluetoothState.snapshot)
            errorText: root.services.bluetoothState.errorText || root.services.bluetoothActions.errorText
            failure: root.services.bluetoothActions.failure
            onActionRequested: {
                root.coordinator.dismiss(root);
                root.services.bluetoothActions.run(["launch-bluetooth"]);
            }
        }
    }
    Component {
        id: tailscaleDetails
        VpnMenu {
            animationsEnabled: root.animationsEnabled
            controller: root.services.vpnState
            onCopyRequested: value => Quickshell.clipboardText = value
        }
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
    function focusPopup(popup, explicitRequest = true) {
        if (!ownsPopup || !sharedPopup.opened || !popup.opened)
            return;
        popupGrab.requestFocus(popup, explicitRequest);
    }

    NativeFocusHandoff {
        id: popupGrab
        focusFollowsPointer: root.focusFollowsPointer
        windows: [sharedPopup, connectivityPopup].concat(root.coordinator.bars)
        outsideSurfaces: [sharedPopup.outsideSurface].concat(connectivityPopup.opened ? [connectivityPopup.outsideSurface] : [])
        outsideInnerLayers: connectivityPopup.opened ? connectivityPopup.outsideInnerLayers.concat(sharedPopup.outsideInnerLayers, [
            {
                surface: connectivityPopup.outsideSurface,
                item: connectivityPopup.frame,
                dismiss: () => connectivityPopup.close(false)
            }
        ]) : sharedPopup.outsideInnerLayers
        opened: root.ownsPopup && sharedPopup.opened
        ready: opened && (!root.focusFollowsPointer || sharedPopup.mappedFrameSubmitted)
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
        // Top avoids bottom-layer blur-cache invalidation during normal use.
        // Hyprland 0.56.2 maps new Top surfaces above existing fullscreen windows.
        // Bottom keeps fullscreen above the bar even after hide/show or reload.
        WlrLayershell.layer: root.osdFullscreen ? WlrLayer.Bottom : WlrLayer.Top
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
        Rectangle {
            id: frame
            objectName: "panelFrame"
            anchors.top: parent.top
            width: parent.width
            height: root.barHeight
            color: Qt.rgba(28 / 255, 25 / 255, 23 / 255, 0.5)
        }
        Loader {
            id: leftContent
            objectName: "panelLeftContent"
            anchors.left: parent.left
            // Align workspace characters, accounting for the tile's 8px inner inset.
            anchors.leftMargin: root.edgeInset + 4 + Style.barCornerGap - 8
            anchors.verticalCenter: frame.verticalCenter
            sourceComponent: root.leftContentComponent
        }
        Loader {
            id: content
            objectName: "panelRightContent"
            readonly property var loadedContent: item
            anchors.right: parent.right
            // Reserve the corner stripe even when all indicators are hidden.
            // The trailing module already supplies half the optical icon gap.
            anchors.rightMargin: Math.max(Math.max(8, root.edgeInset - 4), cornerIndicators.reservationInset + 4 + Style.barCornerGap - (loadedContent?.cornerPadding ?? Style.barIconGap / 2))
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
            // Hide rather than move off-center when either group reaches us.
            visible: available && (!leftContent.item || leftContent.width === 0 || x >= leftContent.x + leftContent.width + 8) && x + width + 8 <= content.x
            anyPopupOpen: root.coordinator.visible
            popupActive: root.ownsPopup && root.coordinator.current === clockButton && sharedPopup.opened
            onPopupRequested: root.coordinator.toggle(root, clockButton, "calendar", clockButton.closeRequested)
            onVisibleChanged: {
                if (!visible && root.coordinator.current === clockButton)
                    root.coordinator.dismiss(root);
            }
        }
        CornerIndicators {
            id: cornerIndicators
            animationsEnabled: root.animationsEnabled
            objectName: "panelCornerIndicators"
            controller: root.services.recordingState || null
            onCaptureRequested: root.captureRequested("screenshot", root.screen)
            dndEnabled: root.services.dndState ? root.services.dndState.enabled : null
            inhibited: root.services.idleState ? root.services.idleState.enabled : null
            anchors.right: parent.right
            reservationInset: Math.max(12, (root.edgeInset - 4) / 2)
            // Expand paint into existing edge padding, never move the modules.
            anchors.rightMargin: Math.max(2, Math.min(reservationInset + 2 - width / 2, parent.width - Math.max(0, content.x + (content.loadedContent?.recordingHitStart ?? content.width)) - width))
            anchors.verticalCenter: frame.verticalCenter
            hitLeft: Math.max(0, content.x + (content.loadedContent?.recordingHitStart ?? content.width)) - x
            rightHitWidth: anchors.rightMargin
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
        Row {
            id: systemButtons
            readonly property alias trayControl: trayButton
            readonly property alias networkControl: networkButton
            property real centerPitch: Style.barIconCenterPitch
            readonly property string popupAlignment: "right"
            readonly property var trailingModule: children.filter(child => child.visible && child.width > 0).reduce((last, child) => !last || child.x + child.width > last.x + last.width ? child : last, null)
            readonly property real recordingHitStart: !trailingModule ? width : trailingModule.x + (trailingModule === batteryButton ? batteryButton.visibleContentRight + 2 : trailingModule.width)
            // Reserve a possible 28px inverse tile, even while currently unmuted.
            // Reordering or hiding the battery must not put that tile under a dot.
            readonly property real cornerPadding: {
                const modules = children.filter(child => child.visible && child.width > 0);
                if (!modules.length)
                    return Style.barIconGap / 2;
                const last = modules[modules.length - 1];
                return Math.min(last.width - last.opticalBounds.x - last.opticalBounds.width, Math.max(0, (last.width - last.height) / 2));
            }
            spacing: 0
            TrayModuleButton {
                id: trayButton
                objectName: "panelTray"
                animationsEnabled: root.animationsEnabled
                centerPitch: systemButtons.centerPitch
                items: root.services.trayItems || []
                trayGlyph: root.services.settings?.snapshot.appearance?.trayGlyph ?? "layers"
                backing: root.services.settings?.snapshot.appearance?.trayBacking ?? "tile"
                menuSourceComponent: Component {
                    TrayMenuSource {}
                }
                anyPopupOpen: root.coordinator.visible
                popupActive: root.ownsPopup && root.coordinator.current === trayButton && sharedPopup.opened
                onPopupRequested: root.coordinator.toggle(root, trayButton, "tray", trayButton.closeRequested)
                onClosePopupRequested: root.coordinator.dismiss(root)
                onVisibleChanged: {
                    if (!visible && root.selectedControl === trayButton) {
                        root.coordinator.dismiss(root);
                        sharedPopup.cancelMapping();
                    }
                }
            }
            CommandRunner {
                id: launcherActions
                operation: "launcher"
                timeoutSeconds: 10
            }
            LauncherButton {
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
            ControlsButton {
                id: controlsButton
                animationsEnabled: root.animationsEnabled
                centerPitch: systemButtons.centerPitch
                objectName: "panelControls"
                connectivityEnabled: !root.desktopStudyEnabled
                desktopStudyEnabled: root.desktopStudyEnabled
                recordingController: root.services.recordingState || null
                captureController: root.services.captureState || null
                notificationController: root.services.notificationState || null
                onNotificationsRequested: keyboard => {
                    root.coordinator.dismiss(root);
                    if (root.services.notificationState?.remote === true) {
                        if (!root.services.notificationState.requestHistory(root.screen.name, keyboard))
                            console.warn("harmony-shell notifications: history request not admitted screen=" + root.screen.name);
                    } else {
                        root.services.notificationList?.toggle(root.screen, keyboard);
                    }
                }
                onCaptureRequested: mode => root.captureRequested(mode, root.screen)
                onSessionRequested: keyboard => root.services.requestSession(root.screen, keyboard)
                onReminderRequested: root.services.requestReminder(root.screen)
                trayItems: root.services.trayItems || []
                trayMenuSourceComponent: Component {
                    TrayMenuSource {}
                }
                bluetoothController: root.services.bluetoothState
                vpnController: root.services.vpnState
                bluetoothActionError: root.services.bluetoothActions.errorText
                inhibited: root.services.idleState.enabled
                dndEnabled: root.services.dndState ? root.services.dndState.enabled : null
                dndShown: root.services.dndState ? (root.services.dndState.shown === undefined ? root.services.dndState.enabled : root.services.dndState.shown) : null
                dndOwnChange: root.services.dndState ? root.services.dndState.ownChange === true : false
                soundSyncFailed: root.services.dndState ? root.services.dndState.soundSyncFailed === true : false
                daemonStopped: root.services.idleState.daemonStopped === true
                idleBusy: root.services.idleState.actionBusy
                dndBusy: root.services.dndState ? root.services.dndState.actionBusy : false
                idleError: root.services.idleState.errorText
                dndError: root.services.dndState ? root.services.dndState.errorText : ""
                anyPopupOpen: root.coordinator.visible
                onPopupRequested: {
                    root.services.idleState.refresh(false);
                    if (root.services.dndState)
                        root.services.dndState.refresh(false);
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
            VpnButton {
                id: vpnButton
                objectName: "vpn"
                animationsEnabled: root.animationsEnabled
                centerPitch: systemButtons.centerPitch
                visible: root.desktopStudyEnabled || !controlsButton.connectivityEnabled
                snapshot: root.services.vpnState.snapshot
                controller: root.services.vpnState
                onCopyRequested: value => Quickshell.clipboardText = value
                anyPopupOpen: root.coordinator.visible
                errorText: root.services.vpnState.errorText
                popupActive: root.ownsPopup && root.coordinator.current === vpnButton && sharedPopup.opened
                onPopupRequested: root.coordinator.toggle(root, vpnButton, "vpn", vpnButton.closeRequested)
            }
            BluetoothButton {
                id: bluetoothButton
                objectName: "bluetooth"
                animationsEnabled: root.animationsEnabled
                centerPitch: systemButtons.centerPitch
                controller: root.services.bluetoothWireless || null
                visible: root.desktopStudyEnabled || !controlsButton.connectivityEnabled
                snapshot: root.services.bluetoothState.snapshot
                anyPopupOpen: root.coordinator.visible
                errorText: root.services.bluetoothActions.errorText
                failure: root.services.bluetoothActions.failure
                popupActive: root.ownsPopup && root.coordinator.current === bluetoothButton && sharedPopup.opened
                onPopupRequested: root.coordinator.toggle(root, bluetoothButton, "bluetooth", bluetoothButton.closeRequested)
                onActionRequested: command => {
                    root.coordinator.dismiss(root);
                    root.services.bluetoothActions.run(command);
                }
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
                errorText: root.services.networkActions.errorText
                failure: root.services.networkActions.failure || ""
                popupActive: root.ownsPopup && root.coordinator.current === networkButton && sharedPopup.opened
                onPopupRequested: root.coordinator.toggle(root, networkButton, "network", networkButton.closeRequested)
                onActionRequested: command => {
                    root.coordinator.dismiss(root);
                    root.services.networkActions.run(command);
                }
            }
            InputLevelMonitor {
                id: inputLevelMonitor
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
                dictationController: root.services.dictationState || null
                streamRows: root.services.audioStreams.recordingRows
                streamError: root.services.audioStreams.errorText
                onStreamVolumeRequested: (streamId, volume) => root.services.audioStreams.setVolume(streamId, volume, true)
                popupActive: root.ownsPopup && root.coordinator.current === microphoneButton && sharedPopup.opened
                onPopupRequested: root.coordinator.toggle(root, microphoneButton, "microphone", microphoneButton.closeRequested)
                onClosePopupRequested: root.coordinator.dismiss(root)
            }
            AudioButton {
                id: outputButton
                objectName: "speaker"
                animationsEnabled: root.animationsEnabled
                centerPitch: systemButtons.centerPitch
                anyPopupOpen: root.coordinator.visible
                controller: root.services.audioOutput
                streamRows: root.services.audioStreams.playbackRows
                streamError: root.services.audioStreams.errorText
                onStreamVolumeRequested: (streamId, volume) => root.services.audioStreams.setVolume(streamId, volume, false)
                popupActive: root.ownsPopup && root.coordinator.current === outputButton && sharedPopup.opened
                onPopupRequested: root.coordinator.toggle(root, outputButton, "output", outputButton.closeRequested)
                onClosePopupRequested: root.coordinator.dismiss(root)
            }
            BatteryButton {
                id: batteryButton
                objectName: "battery"
                pointerRightInset: cornerIndicators.recordingVisible && systemButtons.trailingModule === batteryButton ? Math.max(0, x + width - systemButtons.recordingHitStart) : 0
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
        }
    }
}

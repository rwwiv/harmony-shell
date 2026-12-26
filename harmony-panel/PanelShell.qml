pragma ComponentBehavior: Bound

import QtQuick
import "assets/icons" as Icons
import "components"
import "components/scheme"
import "components/motion"
import "components/PopupPalette.js" as PopupPalette
import "RuntimePaths.js" as Paths
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris
import Quickshell.Services.SystemTray

Scope {
    id: root
    property string panelDirectory: Quickshell.shellPath(".")
    property string helperDirectory: Paths.helpers(panelDirectory, Quickshell.env("HOME"), Quickshell.env("XDG_DATA_HOME"), Quickshell.env("HARMONY_HELPER_ROOT"), Quickshell.env("HARMONY_SHARE_ROOT"))
    property string notificationServicePath: Quickshell.shellPath("../notifications.qml")
    property string screenshotServicePath: Quickshell.shellPath("../screenshot.qml")
    property bool animationsEnabled: MotionPreference.animationsEnabled
    // Stable, explicit injection boundary. No provider is owned by a screen.
    readonly property alias audioStreams: audioStreams
    readonly property alias easyEffects: easyEffects
    readonly property alias media: media
    readonly property alias weather: weather
    readonly property alias brightness: brightness
    readonly property alias systemStats: systemStats
    readonly property alias sessionController: sessionState
    readonly property alias sessionConfirmation: sessionConfirmation
    readonly property bool screenshotBusy: screenshotSurface.busy
    readonly property bool sessionActionsAvailable: primaryPanel && !screenshotBusy
    readonly property alias controlsIdentity: controlsIdentity
    readonly property var colorSchemeService: ColorScheme
    readonly property var adwaitaPopupTheme: panelSettings.snapshot.appearance.adwaitaPopups ? adwaitaPalette : null
    AdwaitaPopupPalette {
        id: adwaitaPalette
        light: ColorScheme.light
    }
    readonly property alias audioInput: audioInput
    readonly property alias audioOutput: audioOutput
    readonly property alias osd: osd
    readonly property alias powerProfiles: powerProfiles
    readonly property alias batteryState: batteryState
    readonly property alias networkState: networkState
    readonly property alias portalProbe: portalProbe
    readonly property alias bluetoothState: bluetoothState
    readonly property alias bluetoothWireless: bluetoothWirelessService
    readonly property alias wifiWireless: networkManagerController
    readonly property alias vpnState: vpnState
    readonly property alias tunnelsState: tunnelsState
    readonly property var dndState: notificationState?.dndState ?? null
    readonly property var notificationState: notificationsLoader.item
    readonly property bool notificationCaptureActive: screenshotSurface.busy && !screenshotSurface.captureIncludesNotifications
    readonly property alias idleState: idleState
    readonly property alias recordingState: recordingService
    readonly property bool nativeScreenshot: Quickshell.env("HARMONY_NATIVE_SCREENSHOT") !== "0"
    readonly property bool primaryPanel: Quickshell.env("HARMONY_PANEL_PRIMARY") === "1"
    readonly property bool externalWallpaper: primaryPanel && Quickshell.env("HARMONY_WALLPAPER_EXTERNAL") === "1"
    readonly property bool nativeWallpaper: primaryPanel && !externalWallpaper && Quickshell.env("HARMONY_NATIVE_WALLPAPER") === "1"
    readonly property bool harmonyWallpaper: nativeWallpaper || externalWallpaper
    readonly property alias clock: clock
    readonly property var calendarState: calendarService.active ? calendarService : null
    readonly property var dictationState: dictationService.active ? dictationService : null
    readonly property alias settings: panelSettings
    readonly property alias moduleOrder: moduleOrder
    readonly property bool moduleDragBlocked: screenshotSurface.busy || sessionHost.shown || keybindsHost.shown
    Binding {
        target: Icons.IconStyle
        property: "heavy"
        value: panelSettings.snapshot.appearance.heavy
    }
    Binding {
        target: PopupStyle
        property: "roundedCorners"
        value: panelSettings.snapshot.appearance.roundedCorners
    }
    Binding {
        target: PopupStyle
        property: "sliderTrackHeight"
        value: panelSettings.snapshot.appearance.sliderTrackHeight
    }
    Binding {
        target: PopupStyle
        property: "sliderHoverThumb"
        value: panelSettings.snapshot.appearance.sliderHoverThumb
    }
    Binding {
        target: PopupStyle
        property: "palette"
        // Dynamic accent from the wallpaper, then the light palette on a light desktop.
        value: PopupPalette.resolve(panelSettings.snapshot.appearance.popup, ColorScheme.light, DynamicAccent.tones)
    }
    // The panel alone runs matugen, and only while the accent is dynamic.
    readonly property bool dynamicAccent: panelSettings.snapshot.appearance.popup.accent.color === "dynamic"
    Binding {
        target: DynamicAccent
        property: "startupImage"
        value: wallpaperSetting.image
        when: root.harmonyWallpaper
    }
    Binding {
        target: DynamicAccent
        property: "helper"
        value: root.helperDirectory + "/dynamic_accent.py"
        when: root.dynamicAccent && (!root.harmonyWallpaper || wallpaperSetting.image !== "")
    }
    WallpaperSetting {
        id: wallpaperSetting
        config: panelSettings.snapshot.wallpaper
        rotate: root.nativeWallpaper
    }
    DesktopWallpaper {
        id: desktopWallpaper
        enabled: root.nativeWallpaper
        imagePath: wallpaperSetting.image
        animate: root.animationsEnabled
    }
    // Legacy awww tools can still refresh the accent during migration.
    IpcHandler {
        target: "wallpaper"
        function next(): string {
            return root.externalWallpaper ? "external" : wallpaperSetting.next();
        }
        function changed(image: string): void {
            if (!root.harmonyWallpaper && root.dynamicAccent)
                DynamicAccent.refresh(image);
        }
    }
    Binding {
        target: ColorScheme
        property: "applyHelper"
        value: root.helperDirectory + "/color_scheme_apply.py"
    }
    readonly property var trayItems: SystemTray.items.values
    readonly property var workspaces: Hyprland.workspaces.values
    readonly property var monitors: Hyprland.monitors.values
    readonly property var toplevels: Hyprland.toplevels.values
    readonly property bool fullscreenEdgeReveal: primaryPanel && panelSettings.snapshot.panel.fullscreenEdgeReveal
    // Quickshell refreshes workspaces on fullscreen events, but the internal
    // mode lives in j/clients. Coalesce event bursts once for all outputs.
    Timer {
        id: refreshFullscreen
        interval: 50
        running: root.fullscreenEdgeReveal
        onTriggered: {
            Hyprland.refreshMonitors();
            Hyprland.refreshToplevels();
        }
    }
    Connections {
        target: Hyprland
        enabled: root.fullscreenEdgeReveal
        function onRawEvent(event) {
            if (["fullscreen", "openwindow", "workspacev2", "movewindowv2", "moveworkspacev2", "activespecial", "monitoraddedv2", "monitorremoved"].includes(event.name))
                refreshFullscreen.restart();
        }
    }
    function activateWorkspace(workspace) {
        // A stale delegate must not target a workspace that has disappeared.
        if (!workspace || !root.workspaces.includes(workspace)) {
            console.warn("Workspace activation skipped: workspace no longer exists");
            return;
        }
        workspace.activate();
    }
    readonly property alias batteryActions: batteryActions
    readonly property alias onlineAccountsActions: onlineAccountsActions
    readonly property var audioSource: Pipewire.defaultAudioSource
    readonly property var audioSink: Pipewire.defaultAudioSink
    // Track defaults once, independently of their visual controls.
    PwObjectTracker {
        objects: [root.audioSource, root.audioSink]
    }
    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }
    CalendarState {
        id: calendarService
        helperPath: root.helperDirectory + "/google_calendar_monitor.py"
        monthFadeTogether: panelSettings.snapshot.appearance.calendarMonthFadeTogether !== false
        now: clock.date
        active: Quickshell.env("HARMONY_CALENDAR_EVENTS") !== "0"
    }
    DictationState {
        id: dictationService
        workerCommand: ["python3", "-B", root.helperDirectory + "/dictation_worker.py", "--enabled"]
        active: panelSettings.snapshot.dictation.enabled
    }
    DictationRouting {
        controller: dictationService
    }
    PanelSettings {
        id: panelSettings
        onLoadedChanged: {
            if (loaded && root.harmonyWallpaper) {
                const wallpaper = snapshot.wallpaper;
                console.info("harmony wallpaper: settings ready mode=" + (wallpaper.folder ? "folder" : wallpaper.image ? "image" : "unset"));
            }
        }
    }
    ModuleOrder {
        id: moduleOrder
        enabled: panelSettings.snapshot.panel.reorderModules
    }
    AudioStreamState {
        id: audioStreams
    }
    MediaState {
        id: media
    }
    WeatherState {
        id: weather
        helperPath: root.helperDirectory + "/weather_monitor.py"
    }
    BrightnessState {
        id: brightness
    }
    BackendHost {
        id: shellBackend
        // Keep the existing worker available during staged rollout.
        enabled: root.primaryPanel && Quickshell.env("HARMONY_SHELL_BACKEND") === "1"
        helperPath: root.helperDirectory + "/shell_backend.py"
        statsActive: systemStats.active
    }
    SystemStats {
        id: systemStats
        helperPath: root.helperDirectory + "/system_monitor.py"
        backend: shellBackend.enabled ? shellBackend : null
    }
    EasyEffectsState {
        id: easyEffects
        helperPath: root.helperDirectory + "/easyeffects_presets.py"
    }
    AudioDeviceState {
        id: audioInput
        pipewire: Pipewire
        node: root.audioSource
        microphone: true
        logicalRoutes: panelSettings.snapshot.audio.logicalInputs
        pickerOpen: popovers.activeKind === "microphone"
        otherRouteBusy: audioOutput.routeBusy
    }
    AudioDeviceState {
        id: audioOutput
        pipewire: Pipewire
        node: root.audioSink
        logicalRoutes: panelSettings.snapshot.audio.logicalOutputs
        pickerOpen: popovers.activeKind === "output"
        otherRouteBusy: audioInput.routeBusy
    }
    AudioMuteLeds {
        helperPath: root.helperDirectory + "/audio_mute_led.py"
        active: root.primaryPanel
    }
    PowerProfileState {
        id: powerProfiles
    }
    Loader {
        active: root.primaryPanel && panelSettings.snapshot.power.lowBattery.enabled
        sourceComponent: LowBatteryPolicy {
            helperPath: root.helperDirectory + "/power_policy.py"
            lowPercent: panelSettings.snapshot.power.lowBattery.lowPercent
            recoverPercent: panelSettings.snapshot.power.lowBattery.recoverPercent
        }
    }
    BatteryState {
        id: batteryState
    }
    NetworkState {
        id: networkState
        helperPath: root.helperDirectory + "/network_monitor.py"
        wirelessController: networkManagerController
    }
    PortalProbe {
        id: portalProbe
        helperPath: root.helperDirectory + "/captive_probe.py"
        noticeHelperPath: root.helperDirectory + "/portal_notice.py"
        noticeIconDirectory: root.panelDirectory + "/assets/icons"
        vpnState: root.vpnState
        network: networkState
        settings: panelSettings
    }
    BluetoothState {
        id: bluetoothState
    }
    WirelessController {
        id: bluetoothWirelessService
        helperPath: root.helperDirectory + "/wireless_control.py"
        popupAgentEnabled: root.primaryPanel && panelSettings.snapshot.bluetooth.popupAgent
    }
    NetworkManagerController {
        id: networkManagerController
    }
    VpnState {
        id: vpnState
        processCommand: ["python3", "-B", root.helperDirectory + "/vpn_monitor.py"]
    }
    TunnelsState {
        id: tunnelsState
        active: panelSettings.snapshot.panel.tunnels === true
    }
    Loader {
        id: notificationsLoader
        active: root.primaryPanel
        sourceComponent: NotificationStatus {
            id: notificationStatus
            servicePath: root.notificationServicePath
            historyOpen: popovers.visible && popovers.activeKind === "notifications"
            property var pendingHost: null
            property bool pendingKeyboard: false
            function deferHistory(host, keyboard) {
                pendingKeyboard = keyboard;
                pendingHost = pendingHost === host ? null : host;
                if (pendingHost)
                    history.refresh();
            }
            function resumeHistory() {
                const host = pendingHost;
                if (!host || !history.presentable)
                    return;
                pendingHost = null;
                if (popovers.hosts.includes(host))
                    host.openHistory(pendingKeyboard);
            }
            Timer {
                interval: 3000
                running: !!notificationStatus.pendingHost
                onTriggered: {
                    if (!notificationStatus.history.presentable)
                        notificationStatus.history.failed();
                    notificationStatus.resumeHistory();
                }
            }
            Connections {
                target: notificationStatus.history
                function onPresentableChanged() { Qt.callLater(notificationStatus.resumeHistory); }
            }
            Connections {
                target: popovers
                function onCurrentChanged() { notificationStatus.pendingHost = null; }
            }
            Connections {
                target: root
                function onModuleDragBlockedChanged() { notificationStatus.pendingHost = null; }
            }
            onHistoryRequested: (screenName, keyboard) => {
                if (root.moduleDragBlocked)
                    return;
                if (historyOpen) {
                    popovers.dismiss();
                    return;
                }
                const name = screenName || Hyprland.focusedMonitor?.name;
                const host = popovers.hosts.find(candidate => candidate.screen?.name === name) ?? (!screenName ? popovers.hosts[0] : null);
                if (host)
                    host.openHistory(keyboard);
            }
            onHistoryAvailableChanged: if (!historyAvailable) {
                pendingHost = null;
                if (historyOpen)
                    popovers.dismiss();
            }
            contextJson: JSON.stringify({
                hosts: popovers.hosts.filter(host => host.screen).map(host => ({
                    screenName: host.screen.name,
                    popupVisible: host.popup.visible || [sessionHost, keybindsHost].some(surface => surface.window?.visible && surface.window.screen === host.screen),
                    reservedHeight: host.popup.reservedHeight,
                    edgeOffset: host.popup.edgeOffset
                })),
                captureActive: root.notificationCaptureActive,
                screenshotActive: screenshotSurface.busy && screenshotSurface.captureIncludesNotifications,
                exclusiveActive: sessionHost.shown || keybindsHost.shown || root.notificationCaptureActive,
                // Older notification services require this field to admit capture context.
                popupOwner: popovers.owner !== null,
                historyOpen: historyOpen,
                historyMapped: historyOpen && history.mapped
            })
        }
    }
    IdleState {
        id: idleState
        helperDirectory: root.helperDirectory
        nativeIdle: panelSettings.snapshot.idle.enabled
    }
    RecordingState {
        id: recordingService
        helperPath: root.helperDirectory + "/recording_status.py"
    }
    CommandRunner {
        id: batteryActions
        operation: "battery action"
    }
    CommandRunner {
        id: onlineAccountsActions
        operation: "Online Accounts"
    }
    PopupCoordinator {
        id: popovers
    }
    // Action helpers stay resident when their menu windows close.
    ControlsIdentity {
        id: controlsIdentity
    }
    SessionState {
        id: sessionState
        active: root.primaryPanel
        helperPath: root.helperDirectory + "/session_menu.py"
    }
    SessionRouting {
        coordinator: popovers
        surface: sessionHost
        screens: Quickshell.screens
        focusedScreen: Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
    }
    SessionSurface {
        id: sessionHost
        adwaita: root.adwaitaPopupTheme
        screenshotBusy: screenshotSurface.busy
        animationsEnabled: root.animationsEnabled
        controller: sessionState
        coordinator: popovers
        confirmationHost: sessionConfirmation
    }
    SessionConfirmationSurface {
        id: sessionConfirmation
        adwaita: root.adwaitaPopupTheme
        enabled: root.sessionActionsAvailable
        animationsEnabled: root.animationsEnabled
    }
    KeybindsSurface {
        id: keybindsHost
        compositor: Hyprland
        enabled: root.primaryPanel && Quickshell.env("HARMONY_KEYBINDS") !== "0"
        coordinator: popovers
        sessionSurface: sessionHost
        screenshotBusy: screenshotSurface.busy
    }
    ScreenshotService {
        id: screenshotWorker
        helperPath: root.helperDirectory + "/screenshot.py"
        active: root.primaryPanel && root.nativeScreenshot
    }
    ScreenshotLauncher {
        id: screenshotSurface
        entrypointPath: root.screenshotServicePath
        helperPath: root.helperDirectory + "/screenshot.py"
        screenshotService: screenshotWorker
        palette: PopupStyle.palette
        notificationBridge: root.notificationState
        includeNotifications: panelSettings.snapshot.notifications.includeInScreenshots
        onBusyChanged: if (busy && !captureIncludesNotifications) {
            // Also retire a closing frame before the worker freezes the screen.
            for (const host of popovers.hosts) {
                if (host.historyControl && host.selectedControl === host.historyControl)
                    host.popup.cancelMapping();
            }
        }
        onSaved: result => screenshotPreview.present(result)
        onFinished: success => {
            if (!success && previewEnabled)
                screenshotPreview.reportError("Screenshot failed", errorText);
        }
    }
    ScreenshotPreview {
        id: screenshotPreview
        animationsEnabled: root.animationsEnabled
        helperPath: root.helperDirectory + "/screenshot.py"
        screenshotService: screenshotWorker
        focusedScreen: Hyprland.focusedMonitor?.name || ""
        suppressed: screenshotSurface.busy || !screenshotSurface.previewEnabled
    }
    IpcHandler {
        target: "screenshot"
        function capture(): bool {
            if (!root.nativeScreenshot || screenshotSurface.busy)
                return false;
            // Keep the current view mapped for the frozen frame. Its input
            // handoff follows busy, including startup failure and cancellation.
            return screenshotSurface.open();
        }
        function profile(): bool {
            if (!capture())
                return false;
            screenshotSurface.profiling = true;
            return true;
        }
        function outline(style: string): bool {
            if (screenshotSurface.busy || !["white", "accent"].includes(style))
                return false;
            screenshotSurface.outlineStyle = style;
            return true;
        }
        function preview(enabled: bool): bool {
            if (screenshotSurface.busy)
                return false;
            screenshotSurface.previewEnabled = enabled;
            return true;
        }
        function status(): string {
            return JSON.stringify({ busy: screenshotSurface.busy, preview: screenshotSurface.previewEnabled, listenerReady: screenshotWorker.ready, notificationContextSynced: screenshotSurface.notificationBridge === null || screenshotSurface.notificationBridge.contextSynced, error: screenshotSurface.errorText });
        }
    }
    BarVisibility {
        id: barVisibility
        coordinator: popovers
        moduleOrder: root.moduleOrder
    }
    CalendarRouting {
        coordinator: popovers
        sessionSurface: sessionHost
        screenshotBusy: screenshotSurface.busy
        screens: Quickshell.screens
        focusedScreen: Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
        barShown: barVisibility.shown
    }
    NetworkRouting {
        coordinator: popovers
        sessionSurface: sessionHost
        screenshotBusy: screenshotSurface.busy
        screens: Quickshell.screens
        focusedScreen: Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
        barShown: barVisibility.shown
    }
    TrayRouting {
        coordinator: popovers
        sessionSurface: sessionHost
        screenshotBusy: screenshotSurface.busy
        screens: Quickshell.screens
        focusedScreen: Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
        trayItems: root.trayItems
        barShown: barVisibility.shown
    }
    OsdState {
        id: osd
        screens: Quickshell.screens
        focusedScreen: Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
        audioInput: root.audioInput
        audioOutput: root.audioOutput
    }
    OsdAudioObserver {
        id: osdAudioObserver
        controller: osd
    }
    OsdMediaObserver {
        id: osdMediaObserver
        controller: osd
        players: media.players
        playbackStates: ({playing: MprisPlaybackState.Playing, paused: MprisPlaybackState.Paused, stopped: MprisPlaybackState.Stopped})
    }
    // Start Python with the shell, never in a key/button handler.
    OsdBrightnessObserver {
        id: osdBrightnessObserver
        controller: osd
        helperPath: root.helperDirectory + "/osd_brightness.py"
        enabled: root.primaryPanel
    }
    OsdKeyboardObserver {
        controller: osd
        helperPath: root.helperDirectory + "/osd_keyboard.py"
        active: root.primaryPanel && Quickshell.env("HARMONY_KEYBOARD_OSD") !== "0"
        commandPending: osdBrightnessObserver.desired?.kind === "keyboard"
            && osdBrightnessObserver.desired.serial === osd.sequence
    }
    OsdLockObserver {
        controller: osd
        helperPath: root.helperDirectory + "/osd_lock_state.py"
        active: root.primaryPanel
    }
    OsdRouting {
        id: osdRouting
        controller: osd
        audioObserver: osdAudioObserver
        mediaObserver: osdMediaObserver
        brightnessObserver: osdBrightnessObserver
        layoutSupported: root.primaryPanel
    }
    OsdInput {
        router: osdRouting
        eventSource: Hyprland
        active: root.primaryPanel
    }
    KeylightState {
        helperPath: root.helperDirectory + "/keylight_listener.py"
        enabled: root.primaryPanel
    }
    Variants {
        model: Quickshell.screens
        delegate: PanelInstance {
            animationsEnabled: root.animationsEnabled
            wallpaperTrace: root.harmonyWallpaper
            required property var modelData
            screen: modelData
            services: root
            coordinator: popovers
            presentationVisible: barVisibility.shown
        }
    }
}

pragma ComponentBehavior: Bound

import QtQuick
import "assets/icons" as Icons
import "components"
import "components/scheme"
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
    property bool animationsEnabled: true
    // Stable, explicit injection boundary. No provider is owned by a screen.
    readonly property alias audioStreams: audioStreams
    readonly property alias easyEffects: easyEffects
    readonly property alias media: media
    readonly property alias weather: weather
    readonly property alias brightness: brightness
    readonly property alias systemStats: systemStats
    readonly property alias controlsIdentity: controlsIdentity
    readonly property var colorSchemeService: ColorScheme
    readonly property alias audioInput: audioInput
    readonly property alias audioOutput: audioOutput
    readonly property alias osd: osd
    readonly property alias powerProfiles: powerProfiles
    readonly property alias batteryState: batteryState
    readonly property alias networkState: networkState
    readonly property alias portalProbe: portalProbe
    readonly property alias bluetoothState: bluetoothState
    readonly property var bluetoothWireless: nativeWireless ? bluetoothWirelessService : null
    readonly property var wifiWireless: nativeWireless ? (nativeNetworkManager ? networkManagerLoader.item : wifiWirelessService) : null
    readonly property bool nativeWireless: Quickshell.env("HARMONY_NATIVE_WIRELESS_CONTROLS") !== "0"
    readonly property bool nativeNetworkManager: Quickshell.env("HARMONY_NETWORK_BACKEND") === "networkmanager"
    readonly property alias vpnState: vpnState
    readonly property alias tunnelsState: tunnelsState
    readonly property var dndState: notificationService ? notificationState?.dndState || null : dndLoader.item
    readonly property var notificationState: notificationsLoader.item
    readonly property var notificationList: notificationListLoader.item
    property var notificationScreen: null
    readonly property bool notificationCaptureActive: screenshotSurface.busy
    readonly property var notificationSurfaces: [sessionHost, keybindsHost]
    property bool notificationCheckDone: !primaryPanel
    property bool notificationService: false
    readonly property alias idleState: idleState
    readonly property alias recordingState: recordingService
    readonly property bool nativeScreenshot: Quickshell.env("HARMONY_NATIVE_SCREENSHOT") !== "0"
    readonly property bool primaryPanel: Quickshell.env("HARMONY_PANEL_PRIMARY") === "1"
    readonly property alias clock: clock
    readonly property var calendarState: calendarService.active ? calendarService : null
    readonly property var dictationState: dictationService.active ? dictationService : null
    readonly property alias settings: panelSettings
    readonly property bool focusFollowsPointer: panelSettings.snapshot.interaction.focusFollowsPointer
    // Each PanelInstance applies the layout; log each change once, not per screen.
    readonly property bool studyLayout: panelSettings.snapshot.panel.studyLayout
    onStudyLayoutChanged: console.info("harmony-panel: layout studyLayout=" + studyLayout)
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
        property: "helper"
        value: root.helperDirectory + "/dynamic_accent.py"
        when: root.dynamicAccent
    }
    // awww-rand: qs ipc --path ~/.local/share/harmony/panel.qml call wallpaper changed <image>
    IpcHandler {
        target: "wallpaper"
        function changed(image: string): void {
            if (root.dynamicAccent)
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
    function activateWorkspace(workspace) {
        // A stale delegate must not target a workspace that has disappeared.
        if (!workspace || !root.workspaces.includes(workspace)) {
            console.warn("Workspace activation skipped: workspace no longer exists");
            return;
        }
        workspace.activate();
    }
    function requestSession(screen, keyboard = false) {
        if (!Quickshell.screens.includes(screen)) {
            console.warn("harmony-panel: Session handoff skipped, screen unavailable", screen ? screen.name : "");
            return false;
        }
        popovers.dismiss();
        keybindsHost.close();
        sessionHost.open(screen, keyboard);
        return true;
    }
    readonly property alias bluetoothActions: bluetoothActions
    readonly property alias batteryActions: batteryActions
    readonly property alias networkActions: networkActions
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
        // Google Calendar through GNOME Online Accounts; calendar_monitor.py is the EDS reader.
        helperPath: root.helperDirectory + "/google_calendar_monitor.py"
        protocolV2: Quickshell.env("HARMONY_CALENDAR_V2") !== "0"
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
    SystemStats {
        id: systemStats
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
    }
    AudioDeviceState {
        id: audioOutput
        pipewire: Pipewire
        node: root.audioSink
    }
    AudioMuteLeds {
        helperPath: root.helperDirectory + "/audio_mute_led.py"
        active: root.primaryPanel
    }
    PowerProfileState {
        id: powerProfiles
    }
    BatteryState {
        id: batteryState
    }
    NetworkState {
        id: networkState
        helperPath: root.helperDirectory + "/network_monitor.py"
        networkManager: root.nativeNetworkManager
        wirelessController: networkManagerLoader.item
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
        helperPath: root.helperDirectory + "/bluetooth_power.py"
        wirelessController: root.bluetoothWireless
    }
    WirelessController {
        id: bluetoothWirelessService
        helperPath: root.helperDirectory + "/wireless_control.py"
        kind: "bluetooth"
        active: root.nativeWireless
    }
    WirelessController {
        id: wifiWirelessService
        helperPath: root.helperDirectory + "/wireless_control.py"
        kind: "wifi"
        active: root.nativeWireless && !root.nativeNetworkManager
    }
    Loader {
        id: networkManagerLoader
        active: root.nativeNetworkManager
        sourceComponent: Component {
            NetworkManagerController {}
        }
    }
    VpnState {
        id: vpnState
        processCommand: ["python3", "-B", root.helperDirectory + "/vpn_monitor.py"]
    }
    TunnelsState {
        id: tunnelsState
        active: panelSettings.snapshot.panel.tunnels === true
    }
    PersistentProperties {
        id: notificationMemory
        reloadableId: "harmonyNotifications"
        property string snapshotsJson: "[]"
        property string liveJson: "{}"
        property bool initialized: false
        property bool journalWritable: true
    }
    FileView {
        id: notificationServiceFlag
        path: root.primaryPanel ? (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/harmony/notification-service" : ""
        printErrors: false
        preload: false
        blockLoading: true
        Component.onCompleted: if (root.primaryPanel)
            notificationServiceFlag.text()
        onLoaded: {
            root.notificationService = true;
            root.notificationCheckDone = true;
        }
        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound) {
                // An unreadable opt-in marker must not make the shell compete
                // with a service that systemd may already have started.
                root.notificationService = true;
                console.warn("harmony-panel notifications: service flag read failed", FileViewError.toString(error));
            }
            root.notificationCheckDone = true;
        }
    }
    Loader {
        id: dndLoader
        active: root.primaryPanel && root.notificationCheckDone && !root.notificationService
        sourceComponent: nativeDnd
    }
    Component {
        id: nativeDnd
        NotificationDndState {
            helperPath: root.helperDirectory + "/toggle_monitor.py"
        }
    }
    Loader {
        id: notificationsLoader
        active: root.primaryPanel && root.notificationCheckDone && (root.notificationService || root.dndState !== null)
        sourceComponent: root.notificationService ? externalNotifications : legacyNotifications
    }
    Component {
        id: externalNotifications
        NotificationStatus {
            servicePath: root.notificationServicePath
            contextJson: JSON.stringify({
                hosts: popovers.hosts.filter(host => host.screen).map(host => ({
                    screenName: host.screen.name,
                    popupVisible: host.popup.visible || host.childPopup.visible || [sessionHost, keybindsHost].some(surface => surface.window?.visible && surface.window.screen === host.screen),
                    reservedHeight: host.popup.reservedHeight,
                    edgeOffset: host.popup.edgeOffset
                })),
                captureActive: root.notificationCaptureActive,
                exclusiveActive: sessionHost.shown || keybindsHost.shown || root.notificationCaptureActive,
                popupOwner: popovers.owner !== null
            })
        }
    }
    Component {
        id: legacyNotifications
        NotificationState {
            id: notifications
            dndState: root.dndState
            memory: notificationMemory
            NotificationRouting {
                controller: notifications
                dndState: root.dndState
                historySurface: root.notificationList
            }
        }
    }
    IdleState {
        id: idleState
        helperDirectory: root.helperDirectory
    }
    RecordingState {
        id: recordingService
        helperPath: root.helperDirectory + "/recording_status.py"
    }
    CommandRunner {
        id: bluetoothActions
        operation: "Bluetooth controls"
    }
    CommandRunner {
        id: batteryActions
        operation: "battery action"
    }
    CommandRunner {
        id: networkActions
        operation: "network controls"
    }
    CommandRunner {
        id: onlineAccountsActions
        operation: "Online Accounts"
    }
    PopupCoordinator {
        id: popovers
    }
    Loader {
        id: notificationListLoader
        active: !root.notificationService
        sourceComponent: Component {
            NotificationListSurface {
                services: root
                coordinator: popovers
            }
        }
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
        focusFollowsPointer: root.focusFollowsPointer
        animationsEnabled: root.animationsEnabled
        controller: sessionState
        coordinator: popovers
    }
    KeybindsSurface {
        id: keybindsHost
        compositor: Hyprland
        enabled: root.primaryPanel && Quickshell.env("HARMONY_KEYBINDS") !== "0"
        coordinator: popovers
        sessionSurface: sessionHost
        screenshotBusy: screenshotSurface.busy
        focusFollowsPointer: root.focusFollowsPointer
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
        notificationBridge: root.notificationService ? root.notificationState : null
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
        suppressed: root.notificationCaptureActive || !screenshotSurface.previewEnabled
    }
    IpcHandler {
        target: "screenshot"
        function capture(): bool {
            if (!root.nativeScreenshot || screenshotSurface.busy)
                return false;
            popovers.dismiss();
            keybindsHost.close();
            sessionHost.close();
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
            required property var modelData
            screen: modelData
            services: root
            coordinator: popovers
            presentationVisible: barVisibility.shown
        }
    }
}

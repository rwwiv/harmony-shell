pragma ComponentBehavior: Bound

import QtQuick
import "assets/icons" as Icons
import "components"
import "CaptureRules.js" as CaptureRules
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Wayland

Scope {
    id: root
    property bool animationsEnabled: true
    // Stable, explicit injection boundary. No provider is owned by a screen.
    readonly property alias audioStreams: audioStreams
    readonly property alias audioInput: audioInput
    readonly property alias audioOutput: audioOutput
    readonly property alias osd: osd
    readonly property alias powerProfiles: powerProfiles
    readonly property alias batteryState: batteryState
    readonly property alias networkState: networkState
    readonly property alias bluetoothState: bluetoothState
    readonly property var bluetoothWireless: nativeWireless ? bluetoothWirelessService : null
    readonly property var wifiWireless: nativeWireless ? wifiWirelessService : null
    readonly property bool nativeWireless: Quickshell.env("HARMONY_NATIVE_WIRELESS_CONTROLS") !== "0"
    readonly property alias vpnState: vpnState
    readonly property alias dndState: dndState
    readonly property alias idleState: idleState
    readonly property alias recordingState: recordingService
    readonly property alias captureState: captureService
    readonly property bool primaryPanel: Quickshell.env("HARMONY_PANEL_PRIMARY") === "1"
    readonly property alias clock: clock
    readonly property var calendarState: calendarService.active ? calendarService : null
    readonly property var dictationState: dictationService.active ? dictationService : null
    readonly property alias settings: panelSettings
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
        property: "palette"
        value: panelSettings.snapshot.appearance.popup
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
    function requestCapture(screen, mode) {
        if (!Quickshell.screens.includes(screen) || !CaptureRules.allowed(mode, recordingService.active, recordingService.stopBusy, captureService.busy, captureHost.launchPending))
            return false;
        popovers.dismiss();
        sessionHost.close();
        captureHost.open(screen, mode);
        return true;
    }
    function requestSession(screen) {
        if (!Quickshell.screens.includes(screen)) {
            console.warn("harmony-panel: Session handoff skipped, screen unavailable", screen ? screen.name : "");
            return false;
        }
        popovers.dismiss();
        sessionHost.open(screen);
        return true;
    }
    readonly property alias bluetoothActions: bluetoothActions
    readonly property alias batteryActions: batteryActions
    readonly property alias networkActions: networkActions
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
        now: clock.date
        active: Quickshell.env("HARMONY_CALENDAR_EVENTS") !== "0"
    }
    DictationState {
        id: dictationService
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
    PowerProfileState {
        id: powerProfiles
    }
    BatteryState {
        id: batteryState
    }
    NetworkState {
        id: networkState
    }
    BluetoothState {
        id: bluetoothState
        wirelessController: root.bluetoothWireless
    }
    WirelessController {
        id: bluetoothWirelessService
        kind: "bluetooth"
        active: root.nativeWireless
    }
    WirelessController {
        id: wifiWirelessService
        kind: "wifi"
        active: root.nativeWireless
    }
    VpnState {
        id: vpnState
    }
    DndState {
        id: dndState
    }
    IdleState {
        id: idleState
        inhibitorWindow: idleHost
    }
    // Root-owned, independent of bar visibility and per-monitor delegates.
    // Nonzero dimensions avoid compositor-dependent zero-size handling.
    // qmllint disable uncreatable-type
    PanelWindow {
        id: idleHost
        visible: idleState.enabled === true && Quickshell.screens.length > 0
        screen: Quickshell.screens[0] ?? null
        implicitWidth: 1
        implicitHeight: 1
        color: "transparent"
        mask: Region {}
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0
        focusable: false
        anchors.top: true
        anchors.left: true
        WlrLayershell.namespace: "harmony-idle-inhibitor"
    }
    // qmllint enable uncreatable-type
    RecordingState {
        id: recordingService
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
    PopupCoordinator {
        id: popovers
    }
    SessionState {
        id: sessionState
    }
    SessionRouting {
        coordinator: popovers
        surface: sessionHost
        screens: Quickshell.screens
        focusedScreen: Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
    }
    SessionSurface {
        id: sessionHost
        animationsEnabled: root.animationsEnabled
        controller: sessionState
        coordinator: popovers
    }
    CaptureState {
        id: captureService
        launchPending: captureHost.launchPending
    }
    CaptureSurface {
        id: captureHost
        animationsEnabled: root.animationsEnabled
        controller: captureService
        coordinator: popovers
        sessionSurface: sessionHost
    }
    CaptureRouting {
        coordinator: popovers
        surface: captureHost
        sessionSurface: sessionHost
        screens: Quickshell.screens
        focusedScreen: Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
    }
    ReminderState {
        id: reminderState
    }
    ReminderSurface {
        id: reminderSurface
        animationsEnabled: root.animationsEnabled
        controller: reminderState
        coordinator: popovers
        sessionSurface: sessionHost
        captureSurface: captureHost
    }
    ReminderRouting {
        coordinator: popovers
        surface: reminderSurface
        sessionSurface: sessionHost
        captureSurface: captureHost
        screens: Quickshell.screens
        focusedScreen: Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
    }
    BarVisibility {
        id: barVisibility
        coordinator: popovers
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
    OsdRouting {
        controller: osd
        audioObserver: osdAudioObserver
        layoutSupported: root.primaryPanel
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

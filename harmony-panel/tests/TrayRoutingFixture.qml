// Production routes, coordinator, hosts and strip; platform surfaces are inert.
// qmllint disable import unused-imports unqualified
import QtQuick
import QtTest
import ".."
import "../components"

TestCase {
    id: tests
    name: "TrayRouting"
    when: true
    visible: true
    width: 1200
    height: 800
    QtObject {
        id: leftScreen
        property string name: "left"
        property int width: 1200
        property int height: 800
    }
    QtObject {
        id: rightScreen
        property string name: "right"
        property int width: 1200
        property int height: 800
    }
    QtObject {
        id: settingsStub
        property var snapshot: ({panel: {edgeInset: 12, studyLayout: true}})
    }
    QtObject {
        id: fixtureServices
        property var settings: settingsStub
        property var trayItems: []
        property var clock: ({date: new Date(2026, 8, 30)})
        property var dndState: ({enabled: false, actionBusy: false, errorText: "", refresh: () => {}})
        property var idleState: ({enabled: false, actionBusy: false, errorText: "", refresh: () => {}})
        property var vpnState: ({snapshot: null, errorText: "", available: false, actionBusy: false, pending: () => false, shownValue: () => null})
        property var bluetoothState: ({snapshot: null, enabled: null, canToggle: false, actionBusy: false})
        property var networkState: ({snapshot: {available: false}})
        property var batteryState: ({snapshot: {ready: true, present: true, percentage: 0.5, state: "Discharging", onBattery: true}})
        property var bluetoothActions: ({errorText: "", failure: ""})
        property var networkActions: ({errorText: ""})
        property var batteryActions: ({errorText: ""})
        property var powerProfiles: ({profiles: [], activeProfile: ""})
        property var audioStreams: ({recordingRows: [], playbackRows: [], errorText: ""})
        property var audioInput: ({node: {audio: {volume: 1}}, microphone: true, available: true, muted: false, deviceName: "Fixture", deviceRows: [], actionError: ""})
        property var audioOutput: ({node: {audio: {volume: 1}}, microphone: false, available: true, muted: false, deviceName: "Fixture", deviceRows: [], actionError: ""})
    }
    PopupCoordinator { id: fixtureCoordinator }
    Connections {
        target: fixtureCoordinator
        function onActiveKindChanged() {
            if (fixtureCoordinator.activeKind === "tray")
                tests.compare(tests.calls.slice(-3), ["session", "capture", "reminder"]);
        }
    }
    PanelInstance {
        id: leftHost
        screen: leftScreen
        services: fixtureServices
        coordinator: fixtureCoordinator
        animationsEnabled: false
        osdFullscreen: false
    }
    PanelInstance {
        id: rightHost
        screen: rightScreen
        services: fixtureServices
        coordinator: fixtureCoordinator
        animationsEnabled: false
        osdFullscreen: false
    }
    property var calls: []
    component Surface: QtObject {
        required property string name
        property bool shown: true
        function close() {
            tests.calls = tests.calls.concat([name]);
            shown = false;
        }
    }
    Surface { id: session; name: "session" }
    Surface {
        id: capture
        name: "capture"
        property bool launchPending: false
        property var controller: ({busy: false})
    }
    Surface { id: reminder; name: "reminder" }
    TrayRouting {
        id: route
        coordinator: fixtureCoordinator
        sessionSurface: session
        captureSurface: capture
        reminderHost: reminder
        screens: [leftScreen, rightScreen]
        focusedScreen: "right"
        trayItems: fixtureServices.trayItems
    }
    Component { id: noTray; Row {} }
    readonly property var inertLeft: leftHost
    readonly property var inertRight: rightHost
    readonly property var coordinator: fixtureCoordinator
    readonly property var services: fixtureServices
    readonly property var settings: settingsStub
    function init() {
        // Inert Item windows need a visible parent, unlike native top levels.
        inertLeft.popup.parent = tests;
        inertRight.popup.parent = tests;
        route.screens = [leftScreen, rightScreen];
        route.focusedScreen = "right";
        route.barShown = true;
        capture.launchPending = false;
        capture.controller = {busy: false};
        settings.snapshot = {panel: {edgeInset: 12, studyLayout: true}};
        services.trayItems = [
            {id: "first", title: "First", tooltipTitle: "First status", status: 0, icon: ""},
            {id: "second", title: "Second", tooltipTitle: "Second status", status: 0, icon: ""}
        ];
        session.shown = capture.shown = reminder.shown = true;
        calls = [];
    }
    function cleanup() {
        console.info("TRAY_ROUTING_TEST", qtest_results.functionName, qtest_results.failed ? "FAIL" : "PASS");
        coordinator.dismiss();
        leftHost.popup.cancelMapping();
        rightHost.popup.cancelMapping();
    }
    function cleanupTestCase() {
        console.info("TRAY_ROUTING_RESULTS", qtest_results.passCount, qtest_results.failCount, qtest_results.skipCount);
    }
    function toggleIpc(handler) {
        return handler.toggle();
    }
    function test_focused_open_first_frame_ring_quiet_tooltip_and_arrow() {
        compare(route.ipc.target, "tray");
        verify(toggleIpc(route.ipc));
        compare(coordinator.owner, rightHost);
        compare(coordinator.current, rightHost.trayControl);
        compare(rightHost.popup.triggerItem, rightHost.trayControl);
        compare(coordinator.activeKind, "tray");
        verify(rightHost.popup.opened);
        compare(calls, ["session", "capture", "reminder"]);
        const strip = rightHost.popup.menu;
        tryVerify(() => strip.cellAt(0).activeFocus);
        verify(strip.cellAt(0).visualFocus);
        verify(strip.cellAt(0).tile.visualFocus);
        verify(!strip.cellAt(0).tooltip.visible);
        compare(strip.cellAt(0).Accessible.name, "First status");
        compare(rightHost.popup.keyboardOpening, false);
        wait(0);
        verify(strip.cellAt(0).visualFocus);
        keyClick(Qt.Key_Left);
        compare(strip.focusGroup.currentIndex, 1);
        verify(strip.cellAt(1).tooltip.visible);
        compare(strip.cellAt(1).tooltip.opacity, 1);
        verify(toggleIpc(route.ipc));
        verify(!rightHost.popup.opened);
        compare(calls, ["session", "capture", "reminder"]);
    }
    function test_switch_keeps_mapping_and_replays_entrance() {
        rightHost.animationsEnabled = true;
        const controls = findChild(rightHost.bar, "panelControls");
        coordinator.toggle(rightHost, controls, "controls");
        rightHost.popup.frameSubmitted();
        tryCompare(rightHost.popup, "presentationOpacity", 1);
        verify(route.toggle());
        compare(coordinator.owner, rightHost);
        compare(coordinator.activeKind, "tray");
        verify(rightHost.popup.retained);
        compare(rightHost.popup.presentationOpacity, 0);
        compare(rightHost.popup.menu.frameVariant, "osd");
        tryVerify(() => rightHost.popup.presentationOpacity > 0 && rightHost.popup.presentationOpacity < 1);
        rightHost.animationsEnabled = false;
    }
    function test_cross_screen_tray_closes_before_all_open_guards() {
        verify(route.toggle());
        route.focusedScreen = "left";
        route.barShown = false;
        route.screens = [];
        // The route snapshot may lag the host's registration snapshot.
        route.trayItems = [];
        capture.launchPending = true;
        verify(route.toggle());
        verify(!rightHost.popup.opened);
        verify(!leftHost.popup.opened);
        compare(calls, ["session", "capture", "reminder"]);
        route.trayItems = Qt.binding(() => services.trayItems);
    }
    function test_retained_fade_is_not_logically_open_and_other_screen_is_retired() {
        rightHost.animationsEnabled = true;
        verify(route.toggle());
        rightHost.popup.frameSubmitted();
        tryCompare(rightHost.popup, "presentationOpacity", 1);
        verify(route.toggle());
        verify(rightHost.popup.retained);
        verify(!rightHost.popup.opened);
        route.focusedScreen = "left";
        verify(route.toggle());
        compare(coordinator.owner, leftHost);
        verify(leftHost.popup.opened);
        verify(!rightHost.popup.retained);
        rightHost.animationsEnabled = false;
    }
    function test_no_apps_or_hidden_bar_or_headless_preserves_surfaces() {
        services.trayItems = [];
        verify(!route.toggle());
        services.trayItems = [{id: "fixture", status: 0}];
        route.barShown = false;
        verify(!route.toggle());
        route.barShown = true;
        route.screens = [];
        verify(!route.toggle());
        compare(calls, []);
        verify(session.shown && capture.shown && reminder.shown);
        verify(!coordinator.visible);
    }
    function test_missing_host_or_loaded_trigger_preserves_surfaces() {
        const hosts = coordinator.hosts;
        coordinator.hosts = [leftHost];
        verify(!route.toggle());
        coordinator.hosts = hosts;
        const original = rightHost.contentComponent;
        wait(0);
        rightHost.contentComponent = noTray;
        compare(rightHost.trayControl, null);
        verify(!route.toggle());
        verify(!rightHost.openTray(true));
        compare(rightHost.popup.keyboardOpening, false);
        rightHost.contentComponent = original;
        wait(0);
        services.trayItems = [];
        route.trayItems = [{id: "stale", status: 0}];
        verify(!rightHost.trayControl.visible);
        verify(!route.toggle());
        route.trayItems = Qt.binding(() => services.trayItems);
        compare(calls, []);
        verify(session.shown && capture.shown && reminder.shown);
    }
    function test_capture_handoff_and_busy_refuse_before_surface_closes() {
        capture.launchPending = true;
        verify(!route.toggle());
        capture.launchPending = false;
        capture.controller = {busy: true};
        verify(!route.toggle());
        compare(calls, []);
        verify(session.shown && capture.shown && reminder.shown);
        verify(!coordinator.visible);
    }
    function test_unknown_focus_falls_back_and_legacy_layout_is_admitted() {
        route.focusedScreen = "gone";
        settings.snapshot = {panel: {edgeInset: 12, studyLayout: false}};
        verify(route.toggle());
        compare(coordinator.owner, leftHost);
        compare(leftHost.popup.triggerItem, leftHost.trayControl);
        verify(leftHost.popup.opened);
    }
    function test_pointer_reopening_clears_keyboard_ring_and_quiet_tooltip() {
        verify(route.toggle());
        tryVerify(() => rightHost.popup.menu.cellAt(0).visualFocus);
        verify(route.toggle());
        findChild(rightHost.bar, "panelTray").activate();
        verify(rightHost.popup.opened);
        const strip = rightHost.popup.menu;
        tryCompare(rightHost.popup, "contentResetPending", false);
        verify(strip.cellAt(0).activeFocus);
        verify(!strip.keyboardMode);
        verify(!strip.cellAt(0).visualFocus);
        verify(!strip.cellAt(0).tooltip.visible);
    }
}

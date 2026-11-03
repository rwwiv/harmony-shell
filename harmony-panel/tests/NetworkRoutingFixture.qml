// Production route, coordinator and bar hosts; platform surfaces are inert.
// qmllint disable import unused-imports unqualified
import QtQuick
import QtTest
import ".."
import "../components"

TestCase {
    id: tests
    name: "NetworkRouting"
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
    NetworkPanelFixture { id: networkFixture; visible: false }
    QtObject {
        id: fixtureServices
        property var settings: settingsStub
        property var trayItems: []
        property var clock: ({date: new Date(2026, 9, 1)})
        property var dndState: ({enabled: false, actionBusy: false, errorText: "", refresh: () => {}})
        property var idleState: ({enabled: false, actionBusy: false, errorText: "", refresh: () => {}})
        property var vpnState: ({snapshot: null, errorText: "", available: false, actionBusy: false, pending: () => false, shownValue: () => null})
        property var bluetoothState: ({snapshot: null, enabled: null, canToggle: false, actionBusy: false})
        property var networkState: ({snapshot: networkFixture.panel.networkState})
        property var wifiWireless: networkFixture.backend
        property var batteryState: ({snapshot: {ready: true, present: true, percentage: 0.5, state: "Discharging", onBattery: true}})
        property var bluetoothActions: ({errorText: "", failure: ""})
        property var networkActions: ({errorText: "", failure: ""})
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
            if (fixtureCoordinator.activeKind === "network" && tests.expectExclusion)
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
    property bool expectExclusion: true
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
    NetworkRouting {
        id: route
        coordinator: fixtureCoordinator
        sessionSurface: session
        captureSurface: capture
        reminderHost: reminder
        screens: [leftScreen, rightScreen]
        focusedScreen: "right"
    }
    Component { id: emptyGroup; Item { width: 30; height: 30 } }
    readonly property var coordinator: fixtureCoordinator
    readonly property var inertLeft: leftHost
    readonly property var inertRight: rightHost
    function init() {
        inertLeft.popup.parent = tests;
        inertRight.popup.parent = tests;
        coordinator.hosts = [leftHost, rightHost];
        route.screens = [leftScreen, rightScreen];
        route.focusedScreen = "right";
        route.barShown = true;
        capture.launchPending = false;
        capture.controller = {busy: false};
        settingsStub.snapshot = {panel: {edgeInset: 12, studyLayout: true}};
        fixtureServices.wifiWireless = networkFixture.backend;
        networkFixture.backend.calls = [];
        session.shown = capture.shown = reminder.shown = true;
        expectExclusion = true;
        calls = [];
    }
    function cleanup() {
        console.info("NETWORK_ROUTING_TEST", qtest_results.functionName, qtest_results.failed ? "FAIL" : "PASS");
        coordinator.dismiss();
        leftHost.popup.cancelMapping();
        rightHost.popup.cancelMapping();
        leftHost.animationsEnabled = rightHost.animationsEnabled = false;
    }
    function cleanupTestCase() {
        console.info("NETWORK_ROUTING_RESULTS", qtest_results.passCount, qtest_results.failCount, qtest_results.skipCount);
    }
    function focusedCommand(host, name) {
        tryCompare(host.popup, "contentResetPending", false);
        const command = findChild(host.popup.menu, "chooseNetworkAction");
        compare(command.text, name);
        tryVerify(() => command.activeFocus);
        compare(command.focusReason, Qt.TabFocusReason);
        verify(command.visualFocus);
        verify(findChild(command, "popupFocusRing").visible);
        compare(host.popup.menu.actions.page, "overview");
        compare(host.popup.keyboardOpening, false);
    }
    function toggleIpc(handler) {
        return handler.toggle();
    }
    function test_focused_open_first_focused_frame_and_second_call() {
        compare(route.ipc.target, "network");
        verify(toggleIpc(route.ipc));
        compare(coordinator.owner, rightHost);
        compare(coordinator.current, rightHost.networkControl);
        compare(rightHost.popup.triggerItem, rightHost.networkControl);
        compare(coordinator.activeKind, "network");
        verify(rightHost.popup.opened);
        compare(calls, ["session", "capture", "reminder"]);
        focusedCommand(rightHost, "Choose network");
        compare(networkFixture.backend.calls, []);
        verify(toggleIpc(route.ipc));
        verify(!rightHost.popup.opened);
        compare(calls, ["session", "capture", "reminder"]);
    }
    function test_reopen_picker_returns_to_overview_without_another_scan() {
        verify(route.toggle());
        focusedCommand(rightHost, "Choose network");
        rightHost.popup.menu.chooseNetwork();
        compare(rightHost.popup.menu.actions.page, "nearby");
        compare(networkFixture.backend.calls.length, 1);
        compare(networkFixture.backend.calls[0].action, "scan");
        verify(route.toggle());
        verify(!rightHost.popup.opened);
        verify(route.toggle());
        focusedCommand(rightHost, "Choose network");
        compare(networkFixture.backend.calls.length, 1);
    }
    function test_switch_keeps_mapping_and_replays_entrance() {
        rightHost.animationsEnabled = true;
        coordinator.toggle(rightHost, findChild(rightHost.bar, "panelControls"), "controls");
        rightHost.popup.frameSubmitted();
        tryCompare(rightHost.popup, "presentationOpacity", 1);
        verify(route.toggle());
        compare(coordinator.owner, rightHost);
        compare(coordinator.activeKind, "network");
        verify(rightHost.popup.retained);
        compare(rightHost.popup.presentationOpacity, 0);
        tryVerify(() => rightHost.popup.presentationOpacity > 0 && rightHost.popup.presentationOpacity < 1);
    }
    function test_open_network_closes_before_every_open_guard() {
        verify(route.toggle());
        route.focusedScreen = "left";
        route.barShown = false;
        route.screens = [];
        coordinator.hosts = [];
        capture.launchPending = true;
        capture.controller = {busy: true};
        verify(route.toggle());
        verify(!rightHost.popup.opened && !leftHost.popup.opened);
        compare(calls, ["session", "capture", "reminder"]);
    }
    function test_other_screen_popover_is_retired() {
        coordinator.toggle(leftHost, findChild(leftHost.bar, "panelControls"), "controls");
        verify(route.toggle());
        compare(coordinator.owner, rightHost);
        verify(rightHost.popup.opened);
        verify(!leftHost.popup.opened && !leftHost.popup.retained);
    }
    function assertRefused() {
        verify(!route.toggle());
        compare(calls, []);
        verify(session.shown && capture.shown && reminder.shown);
        verify(!coordinator.visible);
        compare(rightHost.popup.keyboardOpening, false);
    }
    function test_hidden_bar_headless_and_missing_host_preserve_surfaces() {
        route.barShown = false;
        assertRefused();
        route.barShown = true;
        route.screens = [];
        assertRefused();
        route.screens = [leftScreen, rightScreen];
        coordinator.hosts = [leftHost];
        assertRefused();
    }
    function test_missing_network_control_refuses_without_side_effects() {
        const original = rightHost.contentComponent;
        rightHost.contentComponent = emptyGroup;
        wait(0);
        compare(rightHost.networkControl, null);
        assertRefused();
        verify(!rightHost.openNetwork(true));
        compare(rightHost.popup.keyboardOpening, false);
        rightHost.contentComponent = original;
    }
    function test_capture_handoff_and_busy_preserve_existing_popover_and_surfaces() {
        const controls = findChild(rightHost.bar, "panelControls");
        coordinator.toggle(rightHost, controls, "controls");
        capture.launchPending = true;
        verify(!route.toggle());
        capture.launchPending = false;
        capture.controller = {busy: true};
        verify(!route.toggle());
        compare(coordinator.current, controls);
        verify(rightHost.popup.opened);
        compare(calls, []);
        verify(session.shown && capture.shown && reminder.shown);
    }
    function test_unknown_focus_falls_back_in_legacy_layout() {
        route.focusedScreen = "gone";
        settingsStub.snapshot = {panel: {edgeInset: 12, studyLayout: false}};
        verify(route.toggle());
        compare(coordinator.owner, leftHost);
        compare(leftHost.popup.triggerItem, leftHost.networkControl);
        verify(leftHost.popup.opened);
    }
    function test_absent_wifi_controller_keeps_overview_and_settings_focus() {
        fixtureServices.wifiWireless = null;
        verify(route.toggle());
        focusedCommand(rightHost, "Open Network settings");
        compare(rightHost.popup.menu.controller, null);
        verify(!findChild(rightHost.popup.menu, "wifiPower").visible);
        compare(networkFixture.backend.calls, []);
    }
    function test_accessible_network_reopening_clears_ring_without_bar_changes() {
        const control = inertRight.networkControl;
        const before = [control.width, control.height, control.hint, control.Accessible.name, control.Accessible.description];
        verify(route.toggle());
        focusedCommand(rightHost, "Choose network");
        verify(route.toggle());
        expectExclusion = false;
        control.Accessible.pressAction();
        verify(rightHost.popup.opened);
        compare(coordinator.current, control);
        tryCompare(rightHost.popup, "contentResetPending", false);
        const command = findChild(rightHost.popup.menu, "chooseNetworkAction");
        tryVerify(() => command.activeFocus);
        verify(!command.visualFocus);
        verify(!findChild(command, "popupFocusRing").visible);
        compare([control.width, control.height, control.hint, control.Accessible.name, control.Accessible.description], before);
        compare(calls, ["session", "capture", "reminder"]);
    }
}

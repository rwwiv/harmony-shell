// Production route, coordinator and clock hosts; platform surfaces are inert.
// qmllint disable import unused-imports unqualified
import QtQuick
import QtTest
import ".."
import "../components"

TestCase {
    id: tests
    name: "CalendarRouting"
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
        property var clock: ({date: new Date(2026, 9, 1)})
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
            if (fixtureCoordinator.activeKind === "calendar" && tests.expectExclusion)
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
    CalendarRouting {
        id: route
        coordinator: fixtureCoordinator
        sessionSurface: session
        captureSurface: capture
        reminderHost: reminder
        screens: [leftScreen, rightScreen]
        focusedScreen: "right"
    }
    Component { id: wideGroup; Item { width: 800; height: 30 } }
    readonly property var inertLeft: leftHost
    readonly property var inertRight: rightHost
    readonly property var coordinator: fixtureCoordinator
    readonly property var services: fixtureServices
    readonly property var settings: settingsStub
    function init() {
        inertLeft.popup.parent = tests;
        inertRight.popup.parent = tests;
        route.screens = [leftScreen, rightScreen];
        route.focusedScreen = "right";
        route.barShown = true;
        capture.launchPending = false;
        capture.controller = {busy: false};
        settings.snapshot = {panel: {edgeInset: 12, studyLayout: true}};
        services.clock = {date: new Date(2026, 9, 1)};
        session.shown = capture.shown = reminder.shown = true;
        expectExclusion = true;
        calls = [];
    }
    function cleanup() {
        console.info("CALENDAR_ROUTING_TEST", qtest_results.functionName, qtest_results.failed ? "FAIL" : "PASS");
        coordinator.dismiss();
        leftHost.popup.cancelMapping();
        rightHost.popup.cancelMapping();
        leftHost.animationsEnabled = rightHost.animationsEnabled = false;
    }
    function cleanupTestCase() {
        console.info("CALENDAR_ROUTING_RESULTS", qtest_results.passCount, qtest_results.failCount, qtest_results.skipCount);
    }
    function toggleIpc(handler) {
        return handler.toggle();
    }
    function test_focused_open_first_focused_frame_and_second_call() {
        compare(route.ipc.target, "calendar");
        verify(toggleIpc(route.ipc));
        compare(coordinator.owner, rightHost);
        compare(coordinator.current, rightHost.calendarControl);
        compare(rightHost.popup.triggerItem, rightHost.calendarControl);
        compare(coordinator.activeKind, "calendar");
        verify(rightHost.popup.opened);
        compare(calls, ["session", "capture", "reminder"]);
        tryCompare(rightHost.popup, "contentResetPending", false);
        const today = findChild(rightHost.popup.menu, "calendarDay4");
        verify(today.today && today.selected && today.activeFocus);
        compare(today.focusReason, Qt.TabFocusReason);
        verify(today.visualFocus);
        verify(findChild(today, "popupFocusRing").visible);
        compare(rightHost.popup.keyboardOpening, false);
        verify(toggleIpc(route.ipc));
        verify(!rightHost.popup.opened);
        compare(calls, ["session", "capture", "reminder"]);
    }
    function test_switch_keeps_mapping_and_replays_entrance() {
        rightHost.animationsEnabled = true;
        coordinator.toggle(rightHost, findChild(rightHost.bar, "panelControls"), "controls");
        rightHost.popup.frameSubmitted();
        tryCompare(rightHost.popup, "presentationOpacity", 1);
        verify(route.toggle());
        compare(coordinator.owner, rightHost);
        compare(coordinator.activeKind, "calendar");
        verify(rightHost.popup.retained);
        compare(rightHost.popup.presentationOpacity, 0);
        tryVerify(() => rightHost.popup.presentationOpacity > 0 && rightHost.popup.presentationOpacity < 1);
    }
    function test_open_calendar_closes_before_every_open_guard() {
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
        coordinator.hosts = [leftHost, rightHost];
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
        coordinator.hosts = [leftHost, rightHost];
    }
    function test_clock_collision_with_either_group_refuses_without_side_effects() {
        for (const property of ["contentComponent", "leftContentComponent"]) {
            const original = rightHost[property];
            rightHost[property] = wideGroup;
            wait(0);
            verify(!rightHost.calendarControl.visible);
            assertRefused();
            verify(!rightHost.openCalendar(true));
            compare(rightHost.popup.keyboardOpening, false);
            rightHost[property] = original;
            wait(0);
            verify(rightHost.calendarControl.visible);
        }
    }
    function test_missing_time_refuses_without_side_effects() {
        services.clock = {date: new Date(NaN)};
        verify(!rightHost.calendarControl.available);
        verify(!rightHost.calendarControl.visible);
        assertRefused();
        verify(!rightHost.openCalendar(true));
        compare(rightHost.popup.keyboardOpening, false);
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
        settings.snapshot = {panel: {edgeInset: 12, studyLayout: false}};
        verify(route.toggle());
        compare(coordinator.owner, leftHost);
        compare(leftHost.popup.triggerItem, leftHost.calendarControl);
        verify(leftHost.popup.opened);
    }
    function test_accessible_clock_reopening_clears_keyboard_ring_without_bar_changes() {
        const clock = rightHost.calendarControl;
        const before = [clock.width, clock.height, clock.hint, clock.Accessible.name, clock.Accessible.description];
        verify(route.toggle());
        tryCompare(rightHost.popup, "contentResetPending", false);
        verify(findChild(rightHost.popup.menu, "calendarDay4").visualFocus);
        verify(route.toggle());
        expectExclusion = false;
        clock.Accessible.pressAction();
        verify(rightHost.popup.opened);
        compare(coordinator.current, clock);
        tryCompare(rightHost.popup, "contentResetPending", false);
        const today = findChild(rightHost.popup.menu, "calendarDay4");
        verify(today.activeFocus);
        verify(!today.visualFocus);
        verify(!findChild(today, "popupFocusRing").visible);
        compare([clock.width, clock.height, clock.hint, clock.Accessible.name, clock.Accessible.description], before);
        compare(calls, ["session", "capture", "reminder"]);
    }
}

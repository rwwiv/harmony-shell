// Production host lifecycle with inert platform surfaces/grab, never Wayland.
// qmllint disable import unused-imports unqualified
import QtQuick
import QtTest
import Quickshell.Wayland
import ".."

TestCase {
    id: testCase
    name: "SessionFocus"
    visible: true
    when: true
    QtObject {
        id: screenStub
        property int width: 800
        property int height: 600
    }
    PopupCoordinator {
        id: fixtureCoordinator
    }
    QtObject {
        id: fixtureController
        property bool busy: false
        property bool checking: false
        property string errorText: ""
        property var rows: [
            {
                id: "session.restart",
                text: "Restart",
                available: true,
                confirmation: "Restart?"
            },
            {
                id: "session.lock",
                text: "Lock",
                available: true,
                confirmation: ""
            }
        ]
        property int calls: 0
        property bool accept: true
        signal actionFinished(bool success)
        function refresh() {
        }
        function activate() {
            calls++;
            if (!accept) {
                errorText = "Restart could not be completed.";
                return false;
            }
            busy = true;
            return true;
        }
    }
    SessionSurface {
        id: surface
        controller: fixtureController
        coordinator: fixtureCoordinator
    }
    // The runner injects these fake-only APIs into the copied production
    // surface/host. Keep the production lifecycle properties statically typed.
    readonly property var inertSurface: surface
    readonly property var inertWindow: surface.window
    function initTestCase() {
        // The inert Item host needs a visual parent; real PanelWindow owns one.
        inertWindow.parent = testCase;
    }
    function cleanup() {
        surface.close();
        surface.presentationEnabled = true;
        fixtureController.calls = 0;
        fixtureController.busy = false;
        fixtureController.accept = true;
        fixtureController.errorText = "";
    }
    function cleanupTestCase() {
        console.info("SESSION_FOCUS_RESULTS", qtest_results.passCount, qtest_results.failCount, qtest_results.skipCount);
    }
    function test_mapping_precedes_keyboard_and_grab_with_or_without_animation() {
        const grab = inertSurface.testGrab;
        for (const animated of [true, false]) {
            surface.animationsEnabled = animated;
            surface.open(screenStub);
            verify(surface.window.visible);
            compare(inertWindow.keyboardFocus, WlrKeyboardFocus.None);
            verify(!grab.active);
            surface.frameSubmitted();
            compare(inertWindow.keyboardFocus, WlrKeyboardFocus.OnDemand);
            verify(grab.active);
            compare(grab.windows.length, 1);
            compare(grab.windows[0], surface.window);
            surface.frameSubmitted();
            verify(grab.active);
            surface.close();
            verify(!grab.active);
            verify(!surface.mappedFrameSubmitted);
            compare(inertWindow.keyboardFocus, WlrKeyboardFocus.None);
            surface.frameSubmitted();
            verify(!surface.mappedFrameSubmitted);
        }
    }
    function test_unmapped_open_never_acquires_input() {
        surface.presentationEnabled = false;
        surface.open(screenStub);
        surface.frameSubmitted();
        verify(!surface.window.visible);
        verify(!surface.mappedFrameSubmitted);
        verify(!inertSurface.testGrab.active);
    }
    function test_confirmation_acceptance_closes_before_completion() {
        surface.presentationEnabled = false;
        surface.open(screenStub);
        const menu = inertWindow.children[0].menu;
        menu.choose(fixtureController.rows[0]);
        findChild(menu, "sessionConfirm").clicked();
        compare(fixtureController.calls, 1);
        verify(fixtureController.busy);
        verify(!surface.shown);
        verify(!surface.window.visible);
    }
    function test_confirmation_rejection_keeps_error_and_host() {
        surface.presentationEnabled = false;
        surface.open(screenStub);
        const menu = inertWindow.children[0].menu;
        menu.choose(fixtureController.rows[0]);
        fixtureController.accept = false;
        findChild(menu, "sessionConfirm").clicked();
        compare(fixtureController.calls, 1);
        verify(surface.shown);
        compare(menu.pendingId, "");
        compare(fixtureController.errorText, "Restart could not be completed.");
    }
    function test_confirmation_cancel_keeps_host_without_activation() {
        surface.presentationEnabled = false;
        surface.open(screenStub);
        const menu = inertWindow.children[0].menu;
        menu.choose(fixtureController.rows[0]);
        findChild(menu, "sessionCancel").clicked();
        verify(surface.shown);
        compare(menu.pendingId, "");
        compare(fixtureController.calls, 0);
    }
    function test_direct_action_waits_for_successful_completion() {
        surface.presentationEnabled = false;
        surface.open(screenStub);
        const menu = inertWindow.children[0].menu;
        menu.choose(fixtureController.rows[1]);
        compare(fixtureController.calls, 1);
        verify(fixtureController.busy);
        verify(surface.shown);
        fixtureController.actionFinished(false);
        verify(surface.shown);
        fixtureController.actionFinished(true);
        verify(!surface.shown);
    }
    function test_grab_dismissal_closes_surface_and_reopen_needs_new_frame() {
        surface.open(screenStub);
        surface.frameSubmitted();
        const grab = inertSurface.testGrab;
        grab.cleared();
        verify(!surface.shown);
        verify(!surface.window.visible);
        verify(!grab.active);
        surface.open(screenStub);
        verify(!grab.active);
        surface.close();
        surface.frameSubmitted();
        verify(!grab.active);
    }
}

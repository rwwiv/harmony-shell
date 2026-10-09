// Production host lifecycle with inert platform surfaces/grab, never Wayland.
// qmllint disable import unused-imports unqualified
import QtQuick
import QtTest
import Quickshell.Wayland
import "."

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
        id: coordinator
    }
    QtObject {
        id: controller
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
        controller: controller
        coordinator: coordinator
    }
    function initTestCase() {
        // The inert Item host needs a visual parent; real PanelWindow owns one.
        surface.window.parent = testCase;
    }
    function cleanup() {
        surface.close();
        surface.presentationEnabled = true;
        controller.calls = 0;
        controller.busy = false;
        controller.accept = true;
        controller.errorText = "";
    }
    function cleanupTestCase() {
        console.info("SESSION_FOCUS_RESULTS", qtest_results.passCount, qtest_results.failCount, qtest_results.skipCount);
    }
    function test_mapping_precedes_keyboard_and_grab_with_or_without_animation() {
        const grab = surface.testGrab;
        for (const animated of [true, false]) {
            surface.animationsEnabled = animated;
            surface.open(screenStub);
            verify(surface.window.visible);
            compare(surface.window.keyboardFocus, WlrKeyboardFocus.None);
            verify(!grab.active);
            surface.frameSubmitted();
            compare(surface.window.keyboardFocus, WlrKeyboardFocus.OnDemand);
            verify(grab.active);
            compare(grab.windows.length, 1);
            compare(grab.windows[0], surface.window);
            surface.frameSubmitted();
            verify(grab.active);
            surface.close();
            verify(!grab.active);
            verify(!surface.mappedFrameSubmitted);
            compare(surface.window.keyboardFocus, WlrKeyboardFocus.None);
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
        verify(!surface.testGrab.active);
    }
    function test_confirmation_acceptance_closes_before_completion() {
        surface.presentationEnabled = false;
        surface.open(screenStub);
        const menu = surface.window.children[0].menu;
        menu.choose(controller.rows[0]);
        findChild(menu, "sessionConfirm").clicked();
        compare(controller.calls, 1);
        verify(controller.busy);
        verify(!surface.shown);
        verify(!surface.window.visible);
    }
    function test_confirmation_rejection_keeps_error_and_host() {
        surface.presentationEnabled = false;
        surface.open(screenStub);
        const menu = surface.window.children[0].menu;
        menu.choose(controller.rows[0]);
        controller.accept = false;
        findChild(menu, "sessionConfirm").clicked();
        compare(controller.calls, 1);
        verify(surface.shown);
        compare(menu.pendingId, "");
        compare(controller.errorText, "Restart could not be completed.");
    }
    function test_confirmation_cancel_keeps_host_without_activation() {
        surface.presentationEnabled = false;
        surface.open(screenStub);
        const menu = surface.window.children[0].menu;
        menu.choose(controller.rows[0]);
        findChild(menu, "sessionCancel").clicked();
        verify(surface.shown);
        compare(menu.pendingId, "");
        compare(controller.calls, 0);
    }
    function test_direct_action_waits_for_successful_completion() {
        surface.presentationEnabled = false;
        surface.open(screenStub);
        const menu = surface.window.children[0].menu;
        menu.choose(controller.rows[1]);
        compare(controller.calls, 1);
        verify(controller.busy);
        verify(surface.shown);
        controller.actionFinished(false);
        verify(surface.shown);
        controller.actionFinished(true);
        verify(!surface.shown);
    }
    function test_grab_dismissal_closes_surface_and_reopen_needs_new_frame() {
        surface.open(screenStub);
        surface.frameSubmitted();
        const grab = surface.testGrab;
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

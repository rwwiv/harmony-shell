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
    when: windowShown
    width: 1000
    height: 800
    QtObject {
        id: screenStub
        property int width: 800
        property int height: 600
        property string name: "test"
    }
    PopupCoordinator {
        id: fixtureCoordinator
    }
    QtObject {
        id: fixtureController
        property bool busy: false
        property bool surfaceOpen: false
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
            },
            { id: "session.suspend", text: "Sleep", available: true, confirmation: "" },
            { id: "session.logout", text: "Log out", available: true, confirmation: "Log out?" },
            { id: "session.shutdown", text: "Shut down", available: true, confirmation: "Shut down?"
            }
        ]
        property int calls: 0
        property bool accept: true
        signal actionFinished(bool success)
        function refresh() {
            errorText = "";
        }
        function dismiss() {
            errorText = "";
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
    SessionRouting {
        id: routing
        coordinator: fixtureCoordinator
        surface: surface
        screens: [screenStub]
        focusedScreen: screenStub.name
    }
    // The runner injects these fake-only APIs into the copied production
    // surface/host. Keep the production lifecycle properties statically typed.
    readonly property var inertSurface: surface
    readonly property var inertWindow: surface.window
    Binding {
        target: testCase.inertWindow
        property: "parent"
        value: testCase
    }
    function cleanup() {
        surface.close();
        surface.presentationEnabled = true;
        fixtureController.calls = 0;
        fixtureController.busy = false;
        fixtureController.accept = true;
        fixtureController.errorText = "";
        screenStub.height = 600;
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
    function test_opt_out_recreates_only_host_and_requires_a_fresh_mapped_frame() {
        surface.animationsEnabled = true;
        surface.open(screenStub, true);
        surface.frameSubmitted();
        const frame = findChild(surface, "sessionFrame");
        const menu = frame.menu;
        menu.choose(fixtureController.rows[0]);
        for (const animated of [false, true]) {
            const oldWindow = surface.window;
            surface.animationsEnabled = animated;
            verify(surface.window !== oldWindow);
            compare(inertWindow.layerNamespace, animated ? "harmony-session" : "harmony-session-static");
            verify(surface.shown && inertWindow.visible);
            compare(findChild(surface, "sessionFrame"), frame);
            compare(frame.parent, inertWindow.contentItem);
            compare(frame.opacity, 1);
            compare(menu.pendingId, "session.restart");
            verify(!surface.mappedFrameSubmitted);
            verify(!inertSurface.testGrab.active);
            compare(inertWindow.keyboardFocus, WlrKeyboardFocus.None);
            compare(inertWindow.mask.item, frame);
            surface.frameSubmitted();
            verify(inertSurface.testGrab.active);
            compare(inertSurface.testGrab.windows[0], inertWindow);
            compare(inertWindow.keyboardFocus, WlrKeyboardFocus.OnDemand);
            compare(fixtureController.calls, 0);
        }
    }
    function test_confirmation_acceptance_closes_before_completion() {
        surface.presentationEnabled = false;
        surface.open(screenStub);
        const menu = findChild(surface, "sessionFrame").menu;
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
        const menu = findChild(surface, "sessionFrame").menu;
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
        const menu = findChild(surface, "sessionFrame").menu;
        menu.choose(fixtureController.rows[0]);
        findChild(menu, "sessionCancel").clicked();
        verify(surface.shown);
        compare(menu.pendingId, "");
        compare(fixtureController.calls, 0);
    }
    function test_direct_action_waits_for_successful_completion() {
        surface.presentationEnabled = false;
        surface.open(screenStub);
        const menu = findChild(surface, "sessionFrame").menu;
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

    function test_pointer_keyboard_and_opposite_modality_reopen_focus_lock() {
        for (const keyboard of [true, false, true, false]) {
            surface.open(screenStub, keyboard);
            surface.frameSubmitted();
            const menu = findChild(surface, "sessionFrame").menu;
            const first = findChild(menu, "session.lock");
            verify(first.activeFocus);
            compare(first.visualFocus, keyboard);
            compare(findChild(first, "popupFocusRing").visible, keyboard);
            if (!keyboard) {
                keyClick(Qt.Key_Left);
                compare(menu.keyboardInput, true);
                compare(findChild(menu, "sessionFocusGroup").currentIndex, 0);
                compare(first.focusReason, Qt.TabFocusReason);
                verify(first.activeFocus && first.visualFocus);
                verify(findChild(first, "popupFocusRing").visible);
                keyClick(Qt.Key_Down);
                verify(findChild(menu, "session.suspend").visualFocus);
            }
            surface.close();
        }
        compare(fixtureController.calls, 0);
    }

    function test_ipc_routing_opens_with_keyboard_modality_and_second_toggle_closes() {
        verify(routing.toggle());
        verify(surface.keyboardOpening);
        surface.frameSubmitted();
        const first = findChild(findChild(surface, "sessionFrame").menu, "session.lock");
        verify(first.activeFocus && first.visualFocus);
        verify(findChild(first, "popupFocusRing").visible);
        verify(routing.toggle());
        verify(!surface.shown);
        compare(fixtureController.calls, 0);
    }

    function test_top_anchor_retained_mask_and_downward_failure() {
        surface.animationsEnabled = false;
        surface.open(screenStub, false);
        surface.frameSubmitted();
        const frame = findChild(surface, "sessionFrame");
        const menu = frame.menu;
        const rest = findChild(inertWindow, "sessionRestRegion");
        compare(frame.height, 297);
        const anchor = frame.y;
        compare(anchor, (screenStub.height - frame.height) / 2);
        const restHeight = rest.height;
        const firstY = findChild(menu, "session.lock").mapToItem(inertWindow, 0, 0).y;
        fixtureController.errorText = "Lock could not be completed.";
        verify(waitForRendering(frame));
        verify(frame.height > restHeight);
        compare(frame.y, anchor);
        compare(rest.height, restHeight);
        compare(findChild(menu, "session.lock").mapToItem(inertWindow, 0, 0).y, firstY);
        fixtureController.errorText = Array(30).join("Lock could not be completed. ");
        verify(waitForRendering(frame));
        compare(frame.y, anchor);
        verify(frame.y + frame.height <= screenStub.height - 8);
        fixtureController.errorText = "";
        menu.choose(fixtureController.rows[0]);
        verify(waitForRendering(frame));
        compare(frame.y, anchor);
        verify(frame.height < restHeight);
        compare(inertWindow.mask.item, frame);
        compare(inertWindow.mask.regions.length, 2);
        compare(inertWindow.mask.regions[0].item, rest);
        compare(inertWindow.mask.regions[1].item, frame.textMenuSurface);
        mouseClick(inertWindow, rest.x + rest.width / 2, rest.y + rest.height - 10);
        verify(surface.shown);
        compare(menu.pendingId, "session.restart");
        compare(fixtureController.calls, 0);
        menu.cancel();
        compare(inertWindow.mask.regions[0].item, null);
        compare(frame.y, anchor);
    }

    function test_clearance_in_common_host_after_constrained_scroll_and_focus_reveal() {
        screenStub.height = 200;
        surface.animationsEnabled = false;
        surface.open(screenStub, true);
        surface.frameSubmitted();
        const frame = findChild(surface, "sessionFrame");
        const menu = frame.menu;
        const viewport = findChild(frame, "popupViewport");
        const shutdown = findChild(menu, "session.shutdown");
        shutdown.forceActiveFocus(Qt.TabFocusReason);
        tryVerify(() => viewport.contentY > 0);
        const triggers = ["logout", "restart", "shutdown"].map(id => {
            const button = findChild(menu, "session." + id);
            return button.mapToItem(inertWindow, Qt.rect(0, 0, button.width, button.height));
        });
        const anchor = frame.y;
        menu.choose(fixtureController.rows[4], Qt.TabFocusReason);
        verify(waitForRendering(frame));
        wait(20);
        compare(frame.y, anchor);
        const confirm = findChild(menu, "sessionConfirm");
        const verb = confirm.mapToItem(inertWindow, Qt.rect(0, 0, confirm.width, confirm.height));
        const overlaps = triggers.some(rect => verb.x < rect.x + rect.width && verb.x + verb.width > rect.x && verb.y < rect.y + rect.height && verb.y + verb.height > rect.y);
        verify(overlaps, "the constrained scrolled fixture exercises the fallback guard");
        verify(menu.confirmationGuarded);
        confirm.clicked();
        compare(fixtureController.calls, 0);
        compare(menu.pendingId, "session.shutdown");
        verify(findChild(menu, "sessionCancel").activeFocus);
    }
}

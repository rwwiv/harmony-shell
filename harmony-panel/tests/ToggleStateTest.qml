import QtQuick
import QtTest
import ".."

TestCase {
    id: testCase
    name: "ToggleBackend"
    when: windowShown
    visible: true
    width: 400
    height: 300
    Component {
        id: factory
        Item {
            property alias controller: toggleController
            property alias tile: modeTile
            property alias controls: controlsButton
            ToggleState {
                id: toggleController
            }
            ControlsButton {
                id: controlsButton
                dndEnabled: toggleController.enabled
                dndShown: toggleController.shown
                dndOwnChange: toggleController.ownChange
            }
            ControlsTile {
                id: modeTile
                width: 160
                text: "Do not disturb"
                modeEnabled: toggleController.shown
                ownChange: toggleController.ownChange
                busy: toggleController.pending
                onClicked: toggleController.refresh(true)
            }
        }
    }
    function snapshot(process, enabled, requestId, actionError, busy) {
        process.stdout.read(JSON.stringify({
            enabled: enabled,
            requestId: requestId,
            actionError: actionError || "",
            error: "",
            busy: busy || false
        }));
    }
    function setup() {
        const host = createTemporaryObject(factory, testCase);
        const process = findChild(host, "toggleProcess");
        verify(process);
        verify(host.controller.started);
        snapshot(process, false, 0);
        verify(waitForRendering(host.tile));
        return {
            host: host,
            process: process,
            state: host.controller,
            tile: host.tile
        };
    }
    function test_two_presses_one_replay_no_settlement_motion() {
        const f = setup();
        mouseClick(f.tile);
        compare(f.state.shown, true);
        compare(f.state.enabled, false);
        verify(f.state.pending && f.tile.enabled);
        compare(f.process.writes.length, 1);
        wait(35);
        verify(f.tile.stateAmount > 0 && f.tile.stateAmount < 1);
        f.state.refresh(true); // IPC and bindings use the same inversion.
        compare(f.state.shown, false);
        compare(f.process.writes.length, 1);
        tryCompare(f.tile, "stateAmount", 0);
        snapshot(f.process, true, 1);
        compare(f.state.shown, false);
        verify(f.state.pending);
        compare(f.process.writes.length, 2);
        compare(JSON.parse(f.process.writes[0]).enabled, true);
        compare(JSON.parse(f.process.writes[1]).enabled, false);
        compare(f.tile.stateAmount, 0);
        snapshot(f.process, false, 2);
        compare(f.state.shown, false);
        verify(!f.state.pending);
        compare(f.process.writes.length, 2);
        wait(40);
        compare(f.tile.stateAmount, 0);
    }
    function test_failure_returns_and_second_press_retargets() {
        const f = setup();
        f.state.refresh(true);
        tryCompare(f.tile, "stateAmount", 1);
        snapshot(f.process, false, 1, "write failed");
        compare(f.state.actionError, "Could not turn DND on.");
        compare(f.state.errorText, f.state.actionError);
        compare(f.state.shown, false);
        compare(f.tile.stateAmount, 1);
        wait(35);
        verify(f.tile.stateAmount > 0 && f.tile.stateAmount < 1);
        const middle = f.tile.stateAmount;
        f.state.refresh(true);
        compare(f.tile.stateAmount, middle);
        compare(f.state.actionError, "");
        tryCompare(f.tile, "stateAmount", 1);
        snapshot(f.process, true, 2);
        f.state.refresh(true);
        tryCompare(f.tile, "stateAmount", 0);
        snapshot(f.process, true, 3, "write failed");
        compare(f.state.actionError, "Could not turn DND off.");
        tryCompare(f.tile, "stateAmount", 1);
    }
    function test_observation_jumps_after_own_change_and_during_blend() {
        const f = setup();
        f.state.refresh(true);
        snapshot(f.process, true, 1);
        wait(35);
        verify(f.tile.stateAmount > 0 && f.tile.stateAmount < 1);
        snapshot(f.process, false, 1);
        compare(f.tile.stateAmount, 0);
        snapshot(f.process, true, 1);
        compare(f.tile.stateAmount, 1);
        verify(!f.state.ownChange);
        compare(f.process.writes.length, 1);
    }
    function test_unknown_refuses_and_stale_ack_never_replays() {
        const f = setup();
        f.state.refresh(true);
        f.state.refresh(true);
        snapshot(f.process, false, 0);
        verify(f.state.pending);
        compare(f.process.writes.length, 1);
        snapshot(f.process, null, 1, "write failed");
        compare(f.state.shown, null);
        compare(f.state.actionError, "DND change not confirmed.");
        compare(f.state.errorText, "DND status unavailable.");
        verify(!f.tile.enabled);
        compare(f.tile.statusText, "Unknown");
        f.state.refresh(true);
        compare(f.process.writes.length, 1);
    }
    function test_failure_names_sent_request_not_latest_intent() {
        const f = setup();
        f.state.refresh(true);
        f.state.refresh(true);
        snapshot(f.process, false, 1, "write failed");
        compare(f.state.actionError, "Could not turn DND on.");
        compare(f.state.shown, false);
        verify(!f.state.pending);
        compare(f.process.writes.length, 1);
    }
    function test_study_and_legacy_hosts_propagate_ownership() {
        for (const study of [false, true]) {
            const f = setup();
            f.host.controls.desktopStudyEnabled = study;
            const menu = createTemporaryObject(f.host.controls.menuComponent, testCase, {
                inhibited: false
            });
            verify(menu);
            const tile = findChild(menu, "dndToggle");
            verify(waitForRendering(tile));
            f.state.refresh(true);
            compare(tile.modeEnabled, true);
            wait(35);
            verify(tile.stateAmount > 0 && tile.stateAmount < 1);
            snapshot(f.process, true, 1);
            snapshot(f.process, false, 1);
            compare(tile.stateAmount, 0);
            const idle = findChild(menu, "idleToggle");
            menu.idleToggleRequested.connect(() => {
                menu.inhibited = !menu.inhibited;
            });
            mouseClick(idle);
            compare(menu.inhibited, true);
            wait(35);
            verify(idle.stateAmount > 0 && idle.stateAmount < 1);
            menu.inhibited = false;
            compare(idle.stateAmount, 0);
        }
    }
}

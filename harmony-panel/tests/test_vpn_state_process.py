"""Production VpnState with private fake-monitor integration and stub Process coverage."""

import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

from test_vpn_monitor import PANEL, fixture


def run_controller_tests(body, count):
    with tempfile.TemporaryDirectory(prefix="vpn-state-", dir="/tmp/opencode") as directory:
        root = Path(directory)
        tests = root / "tests"
        tests.mkdir()
        for name in ("VpnState.qml", "VpnExitSelection.qml", "Vpn.js"):
            (root / name).symlink_to(PANEL / name)
        shutil.copy2(PANEL / "tests/TailscaleFixture.js", tests / "TailscaleFixture.js")
        core = root / "imports/Quickshell"
        io = core / "Io"
        io.mkdir(parents=True)
        (core / "qmldir").write_text("module Quickshell\nScope 1.0 Scope.qml\nsingleton Quickshell 1.0 Quickshell.qml\n")
        (core / "Scope.qml").write_text("import QtQuick\nItem {}\n")
        (core / "Quickshell.qml").write_text('pragma Singleton\nimport QtQuick\nQtObject { function shellPath(path) { return path; } }\n')
        (io / "qmldir").write_text("module Quickshell.Io\nProcess 1.0 Process.qml\nSplitParser 1.0 SplitParser.qml\n")
        (io / "SplitParser.qml").write_text("import QtQuick\nQtObject { signal read(string data) }\n")
        # Persistent process: no command is executed. Start notifications follow
        # native v0.3.1 process.cpp:268-272: started, then runningChanged(true).
        # Stop exercises only runningChanged(false), the signal VpnState owns;
        # no exited handler is installed by this controller.
        (io / "Process.qml").write_text('''import QtQuick
QtObject {
    property var command: []
    property bool stdinEnabled: false
    property bool running: true
    property QtObject stdout
    property QtObject stderr
    property var writes: []
    signal started
    function start() { started(); if (!running) running = true; else runningChanged(); }
    function write(line) { writes = writes.concat([JSON.parse(line)]); }
    function signal(number) { running = false; }
}
''')
        (tests / "tst_Backend.qml").write_text('''import QtQuick
import QtTest
import ".."
import "TailscaleFixture.js" as Tailscale
TestCase {
    id: testCase
    name: "VpnController"
    property var controller
    property var process
    Component { id: factory; VpnState {} }
    function init() {
        controller = createTemporaryObject(factory, testCase);
        process = findChild(controller, "vpnProcess");
        process.start();
        observe(Tailscale.snapshot());
    }
    function observe(snapshot, requestId, actionError, error) {
        process.stdout.read(JSON.stringify({snapshot: snapshot, requestId: requestId || 0,
            actionError: actionError || "", error: error || ""}));
    }
    function settle(actionError) {
        const request = process.writes[process.writes.length - 1];
        const snapshot = JSON.parse(JSON.stringify(controller.snapshot));
        if (!actionError) {
            if (request.action === "enabled") snapshot.tailscale = request.value ? "connected" : "disconnected";
            else if (request.action === "switch") {
                snapshot.profile = request.value;
                snapshot.tailnet = "work.test";
                snapshot.accounts.forEach(row => row.selected = row.id === request.value);
                snapshot.exitNode = "";
            } else snapshot[{"accept-dns": "acceptDns", "accept-routes": "acceptRoutes",
                "exit-node": "exitNode", "exit-node-allow-lan-access": "allowLan"}[request.action]] = request.value;
        }
        observe(snapshot, request.requestId, actionError);
    }
''' + body + "\n}\n")
        result = subprocess.run(
            ["/usr/lib/qt6/bin/qmltestrunner", "-import", str(root / "imports"), "-input", str(tests)],
            env=os.environ | {"QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "rhi", "QSG_RHI_BACKEND": "opengl"},
            capture_output=True, text=True, timeout=30, check=False,
        )
        output = result.stdout + result.stderr
        if result.returncode != 0 or f"{count + 2} passed, 0 failed" not in output:
            raise AssertionError(output)
        return output


class VpnStateProcessTests(unittest.TestCase):
    def test_failed_disable_restore_and_account_scope(self):
        with tempfile.TemporaryDirectory(prefix="vpn-state-", dir="/tmp/opencode") as directory:
            root = Path(directory)
            for name in ("VpnState.qml", "VpnExitSelection.qml", "Vpn.js", "vpn_monitor.py"):
                shutil.copy2(PANEL / name, root / name)
            shutil.copy2(PANEL / "tests/VpnFakeMonitor.py", root / "VpnFakeMonitor.py")
            initial = fixture()
            initial["status"]["BackendState"] = "Running"
            initial["prefs"]["exit-node"] = "100.64.0.2"
            (root / "fixture.json").write_text(json.dumps(initial))
            (root / "runtime").mkdir(mode=0o700)
            (root / "shell.qml").write_text('''
import QtQuick
import Quickshell
Scope {
    id: root
    property int step: 0
    VpnState {
        id: controller
        processCommand: ["/usr/bin/python3", "-B", Quickshell.shellPath("VpnFakeMonitor.py")]
    }
    function check(ok, name) {
        if (!ok) { console.error("FAILED", name); Qt.quit(); }
    }
    Timer {
        interval: 30; running: true; repeat: true
        onTriggered: {
            if (!controller.available || controller.actionBusy) return;
            if (root.step === 0) {
                root.check(controller.exitSelection.selected.id === "node1", "observed choice");
                controller.exitSelection.toggle();
                root.check(controller.actionBusy && controller.exitSelection.routing && !controller.exitSelection.shownRouting, "pending disable retains confirmation and shows intent");
            } else if (root.step === 1) {
                root.check(controller.exitSelection.routing && controller.exitSelection.shownRouting && !!controller.actionError, "failed disable restores paint");
                controller.exitSelection.toggle();
            } else if (root.step === 2) {
                root.check(!controller.exitSelection.routing && controller.exitSelection.selected.id === "node1", "disabled retains choice");
                controller.exitSelection.choose("100.64.0.2", "node1");
                root.check(controller.requestId === 2 && !controller.actionBusy, "off choice never writes route");
                controller.invalidate();
                root.check(!controller.available && controller.exitSelection.selected.id === "node1", "unknown retains memory");
                controller.exitSelection.toggle();
                root.check(controller.requestId === 2, "unknown never writes");
            } else if (root.step === 3) {
                root.check(!controller.exitSelection.routing && controller.exitSelection.selected.id === "node1", "helper restart retains memory without active route");
                controller.exitSelection.toggle();
            } else if (root.step === 4) {
                root.check(controller.exitSelection.routing && controller.requestId === 3, "identity validated restore");
                controller.request("switch", "two");
            } else {
                root.check(controller.snapshot.profile === "two" && !controller.exitSelection.selected, "no foreign choice");
                controller.exitSelection.toggle();
                root.check(controller.requestId === 4, "no silent fallback");
                console.log("VPN_STATE_PROCESS_PASS"); Qt.quit();
            }
            root.step++;
        }
    }
    Timer { interval: 10000; running: true; onTriggered: { console.error("FAILED deadline"); Qt.quit(); } }
}
''')
            result = subprocess.run(
                ["quickshell", "--path", str(root)],
                env=os.environ | {"QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software",
                                  "XDG_RUNTIME_DIR": str(root / "runtime"),
                                  "XDG_CACHE_HOME": str(root / "cache"), "XDG_STATE_HOME": str(root / "state")},
                capture_output=True, text=True, timeout=15, check=False,
            )
            output = result.stdout + result.stderr
            self.assertEqual(result.returncode, 0, output)
            self.assertIn("VPN_STATE_PROCESS_PASS", output)
            self.assertNotIn("FAILED", output)
            self.assertNotIn("ERROR", output)

    def test_latest_intent_serialization_failure_and_identity(self):
        run_controller_tests('''
    function test_two_presses_replay_once_no_settle_movement() {
        controller.toggle(); compare(controller.shown, false); compare(controller.statusWord, "Disconnecting…");
        controller.toggle(); compare(controller.shown, true); compare(process.writes.length, 1);
        const movement = []; controller.shownChanged.connect(() => movement.push(controller.shown));
        settle(); compare(controller.shown, true); compare(process.writes.length, 2);
        compare(process.writes[1].value, true);
        settle(); compare(controller.shown, true); compare(controller.enabled, true); compare(process.writes.length, 2);
        compare(movement, []);
    }
    function test_three_presses_no_replay_no_settle_movement() {
        controller.toggle(); controller.toggle(); controller.toggle(); compare(controller.shown, false);
        const movement = []; controller.shownChanged.connect(() => movement.push(controller.shown));
        settle(); compare(controller.shown, false); compare(controller.enabled, false); compare(process.writes.length, 1);
        compare(movement, []);
    }
    function test_all_setting_toggles_invert_shown_and_replay_only_latest() {
        for (const action of ["accept-dns", "accept-routes", "exit-node-allow-lan-access", "exit-node"]) {
            const original = controller.shownValue(action);
            const before = process.writes.length;
            function flip() {
                if (action === "exit-node") controller.exitSelection.toggle();
                else controller.request(action, !controller.shownValue(action));
            }
            flip(); flip(); settle(); compare(process.writes.length, before + 2);
            compare(controller.shownValue(action), original); settle(); compare(controller.shownValue(action), original);
            flip(); flip(); flip(); const desired = controller.shownValue(action);
            settle(); compare(process.writes.length, before + 3); compare(controller.shownValue(action), desired);
            observe(Tailscale.snapshot());
        }
    }
    function test_queued_cancel_sends_nothing() {
        controller.request("accept-dns", false);
        controller.request("accept-routes", true); compare(controller.shownValue("accept-routes"), true);
        controller.request("accept-routes", false); compare(controller.shownValue("accept-routes"), false);
        settle(); compare(process.writes.length, 1); verify(!controller.pending("accept-routes"));
    }
    function test_dns_then_routing_serial_after_settle() {
        controller.request("accept-dns", false); controller.exitSelection.toggle();
        compare(controller.exitSelection.shownRouting, false); compare(controller.exitSelection.routing, true);
        compare(process.writes.length, 1); settle(); compare(process.writes.length, 2);
        compare(process.writes[1].action, "exit-node"); compare(process.writes[1].value, "");
        settle(); compare(controller.exitSelection.shownRouting, false); compare(process.writes.length, 2);
    }
    function test_queued_account_keeps_confirmed_until_own_dispatch() {
        controller.request("accept-dns", false); controller.request("switch", "two");
        compare(controller.shownValue("switch"), "one"); verify(controller.pending("switch"));
        compare(controller.inFlight.action, "accept-dns"); settle();
        compare(controller.inFlight.action, "switch"); compare(controller.shownValue("switch"), "one");
        settle(); compare(controller.snapshot.profile, "two"); compare(controller.exitSelection.selected, null);
    }
    function test_queued_account_cancel_and_unavailable_drop_without_dispatch() {
        controller.request("accept-dns", false); controller.request("switch", "two"); controller.request("switch", "one");
        settle(); compare(process.writes.length, 1); compare(controller.snapshot.profile, "one");
        controller.request("accept-dns", true); controller.request("accept-routes", true);
        observe(null, controller.requestId, "", "service-unavailable");
        compare(process.writes.length, 2); compare(Object.keys(controller.queued).length, 0);
        compare(controller.shownValue("accept-routes"), false); verify(!!controller.actionError);
    }
    function test_failed_write_rolls_back_without_retrying_same_intent() {
        controller.request("accept-dns", false); controller.request("accept-dns", false);
        settle("permission-denied"); compare(controller.shownValue("accept-dns"), true);
        verify(controller.actionError.includes("permission denied")); compare(process.writes.length, 1);
    }
    function test_interleaved_failure_drops_matching_intent_before_successor() {
        controller.request("accept-dns", false);
        controller.request("accept-routes", true);
        controller.request("accept-dns", true); controller.request("accept-dns", false);
        settle("permission-denied"); compare(process.writes.length, 2);
        compare(controller.inFlight.action, "accept-routes");
        verify(!controller.pending("accept-dns")); compare(controller.shownValue("accept-dns"), true);
        settle(); compare(process.writes.length, 2); verify(!controller.actionBusy);
        controller.request("accept-dns", false); compare(process.writes.length, 3);
        settle(); compare(controller.snapshot.acceptDns, false);
    }
    function test_failure_allows_new_later_intent_behind_successor() {
        controller.request("accept-dns", false); controller.request("accept-routes", true);
        controller.request("accept-dns", true); controller.request("accept-dns", false);
        settle("permission-denied"); compare(process.writes.length, 2);
        controller.request("accept-dns", false);
        settle(); compare(process.writes.length, 3); compare(controller.inFlight.action, "accept-dns");
        settle(); compare(controller.snapshot.acceptDns, false); compare(process.writes.length, 3);
    }
    function routeOffWithSecondNodeOnline() {
        const snapshot = Tailscale.snapshot(); snapshot.exitNode = ""; snapshot.exits[1].online = true;
        observe(snapshot); compare(controller.exitSelection.selected.id, "node1");
    }
    function test_enable_in_flight_then_choice_queues_identity_holds_selection() {
        routeOffWithSecondNodeOnline(); controller.exitSelection.toggle();
        compare(process.writes[0].exitNodeId, "node1");
        controller.exitSelection.choose("100.64.0.3", "node2");
        compare(process.writes.length, 1); compare(controller.exitSelection.selected.id, "node1");
        compare(controller.queued["exit-node"].identity, "node2");
        settle(); compare(process.writes.length, 2); compare(process.writes[1].value, "100.64.0.3");
        compare(process.writes[1].exitNodeId, "node2"); compare(controller.exitSelection.selected.id, "node1");
        settle(); compare(controller.exitSelection.selected.id, "node2"); compare(process.writes.length, 2);
    }
    function test_dns_then_queued_enable_then_choice_dispatches_only_latest_identity() {
        routeOffWithSecondNodeOnline(); controller.request("accept-dns", false);
        controller.exitSelection.toggle(); controller.exitSelection.choose("100.64.0.3", "node2");
        compare(process.writes.length, 1); compare(controller.exitSelection.selected.id, "node1");
        compare(controller.queued["exit-node"].identity, "node2");
        settle(); compare(process.writes.length, 2); compare(process.writes[1].exitNodeId, "node2");
        compare(process.writes[1].value, "100.64.0.3"); compare(controller.exitSelection.selected.id, "node1");
        settle(); compare(controller.exitSelection.selected.id, "node2"); compare(process.writes.length, 2);
    }
    function test_inactive_choice_survives_older_enable_and_queued_disable() {
        routeOffWithSecondNodeOnline(); controller.exitSelection.toggle(); controller.exitSelection.toggle();
        controller.exitSelection.choose("100.64.0.3", "node2");
        compare(controller.exitSelection.selected.id, "node2"); compare(process.writes.length, 1);
        settle(); compare(process.writes.length, 2); compare(process.writes[1].value, "");
        compare(controller.exitSelection.routing, true); compare(controller.exitSelection.selected.id, "node1");
        settle(); compare(controller.exitSelection.routing, false); compare(controller.exitSelection.selected.id, "node2");
        compare(process.writes.length, 2); controller.exitSelection.toggle();
        compare(process.writes[2].value, "100.64.0.3"); compare(process.writes[2].exitNodeId, "node2");
        settle(); compare(controller.exitSelection.selected.id, "node2");
    }
    function test_failed_queued_disable_keeps_active_readback_separate_from_inactive_choice() {
        routeOffWithSecondNodeOnline(); controller.exitSelection.toggle(); controller.exitSelection.toggle();
        controller.exitSelection.choose("100.64.0.3", "node2"); settle(); settle("unconfirmed");
        compare(controller.exitSelection.routing, true); compare(controller.exitSelection.shownRouting, true);
        compare(controller.exitSelection.selected.id, "node1");
        compare(controller.exitSelection.remembered[controller.exitSelection.owner].id, "node2");
        compare(process.writes.length, 2); verify(!!controller.actionError);
        controller.exitSelection.toggle(); settle(); compare(controller.exitSelection.selected.id, "node2");
        controller.exitSelection.toggle(); compare(process.writes[3].exitNodeId, "node2"); settle();
    }
    function test_restore_during_queued_disable_uses_inactive_choice_not_active_readback() {
        routeOffWithSecondNodeOnline(); controller.exitSelection.toggle(); controller.exitSelection.toggle();
        controller.exitSelection.choose("100.64.0.3", "node2"); settle();
        compare(controller.exitSelection.selected.id, "node1"); controller.exitSelection.toggle();
        compare(process.writes.length, 2); settle(); compare(process.writes.length, 3);
        compare(process.writes[2].exitNodeId, "node2"); compare(process.writes[2].value, "100.64.0.3");
        settle(); compare(controller.exitSelection.selected.id, "node2");
    }
    function test_inactive_choice_hold_does_not_override_fresh_external_or_foreign_readback() {
        routeOffWithSecondNodeOnline(); controller.exitSelection.toggle(); controller.exitSelection.toggle();
        controller.exitSelection.choose("100.64.0.3", "node2"); settle(); settle("unconfirmed");
        observe(JSON.parse(JSON.stringify(controller.snapshot)));
        compare(controller.exitSelection.remembered[controller.exitSelection.owner].id, "node1");
        controller.request("switch", "two"); settle(); compare(controller.exitSelection.selected, null);
        controller.exitSelection.toggle(); compare(process.writes.length, 3);
    }
    function test_inactive_choice_hold_clears_on_owner_change_without_foreign_replay() {
        routeOffWithSecondNodeOnline(); controller.exitSelection.toggle(); controller.exitSelection.toggle();
        controller.exitSelection.choose("100.64.0.3", "node2");
        const foreign = Tailscale.snapshot(); foreign.profile = "two"; foreign.tailnet = "work.test";
        observe(foreign); compare(controller.exitSelection.heldOwner, "");
        compare(controller.exitSelection.selected.id, "node1");
        settle(); compare(process.writes.length, 1); verify(!controller.actionBusy);
        compare(controller.exitSelection.remembered[controller.exitSelection.owner].id, "node1");
        foreign.exitNode = ""; observe(foreign); controller.exitSelection.toggle();
        compare(process.writes.length, 2); compare(process.writes[1].profile, "two");
        compare(process.writes[1].exitNodeId, "node1"); settle();
    }
    function test_queue_revalidates_account_tailnet_and_exact_route_identity() {
        controller.request("accept-dns", false); controller.exitSelection.choose("100.64.0.2", "node1");
        const snapshot = Tailscale.snapshot(); snapshot.exits[0].id = "replacement";
        observe(snapshot); settle(); compare(process.writes.length, 1); verify(!!controller.actionError);
        controller.request("accept-dns", true); controller.request("accept-routes", true);
        const foreign = Tailscale.snapshot(); foreign.profile = "two"; foreign.tailnet = "work.test";
        observe(foreign); settle(); compare(process.writes.length, 2); verify(controller.actionError.includes("Account changed"));
    }
    function test_stop_and_invalid_response_drop_queue_never_replay() {
        controller.request("accept-dns", false); controller.request("accept-routes", true);
        process.signal(15); verify(!controller.available); verify(!controller.actionBusy);
        compare(Object.keys(controller.queued).length, 0); verify(!!controller.actionError);
        process.start(); observe(Tailscale.snapshot()); compare(process.writes.length, 1);
        controller.request("accept-dns", false); controller.request("accept-routes", true);
        process.stdout.read("invalid"); verify(controller.failed); compare(Object.keys(controller.queued).length, 0);
        compare(controller.statusCode, "unavailable"); compare(process.writes.length, 2);
    }
    function test_correlated_settle_and_status_code_precedence() {
        controller.request("accept-dns", false); controller.request("accept-routes", true);
        observe(Tailscale.snapshot(), 99); verify(controller.actionBusy); compare(process.writes.length, 1);
        settle(); compare(process.writes.length, 2); settle();
        observe(null, 0, "", "service-unavailable"); compare(controller.statusCode, "service-unavailable");
        compare(controller.statusWord, "Not running"); verify(!controller.available);
    }
    function test_failed_route_restore_and_account_owned_memory() {
        controller.exitSelection.toggle(); compare(controller.exitSelection.shownRouting, false);
        settle("unconfirmed"); compare(controller.exitSelection.shownRouting, true); compare(controller.exitSelection.selected.id, "node1");
        controller.exitSelection.toggle(); settle(); compare(controller.exitSelection.routing, false);
        controller.exitSelection.choose("100.64.0.2", "node1"); compare(process.writes.length, 2);
        controller.exitSelection.toggle(); settle(); compare(controller.exitSelection.routing, true);
        controller.request("switch", "two"); settle(); compare(controller.exitSelection.selected, null);
        controller.exitSelection.toggle(); compare(process.writes.length, 4);
    }
''', 21)


if __name__ == "__main__":
    unittest.main()

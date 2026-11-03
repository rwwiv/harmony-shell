import QtQuick
import QtTest
import ".." as Panel

TestCase {
    id: suite
    name: "PortalProbeBackend"
    Component {
        id: fixture
        Item {
            id: host
            property alias probe: probe
            property alias helper: helper
            property alias network: network
            property alias settings: settings
            property alias notice: notice
            property alias vpn: vpn
            QtObject {
                id: vpn
                property bool available: true
                property var snapshot: ({exitNode: "", tailscale: "connected"})
            }
            QtObject {
                id: notice
                property bool running: false
                property var command: []
                property var writes: []
                property var signals: []
                property int starts: 0
                property bool autoPost: true
                property bool autoReady: true
                property bool autoExit: true
                signal started
                signal exited(int exitCode, int exitStatus)
                onRunningChanged: if (running) {
                    starts++;
                    Qt.callLater(() => {
                        if (running) {
                            started();
                            if (autoReady)
                                probe.receiveNotice('{"event":"ready"}');
                        }
                    });
                }
                function write(line) {
                    writes = writes.concat([JSON.parse(line)]);
                    if (autoPost)
                        probe.receiveNotice('{"event":"posted","id":42}');
                }
                function signal(value) {
                    signals = signals.concat([value]);
                    if (autoExit)
                        Qt.callLater(finish);
                }
                function finish() {
                    running = false;
                    exited(0, 0);
                }
            }
            QtObject {
                id: network
                property var snapshot: ({available: false})
            }
            QtObject {
                id: settings
                property var snapshot: ({network: {captivePortalCheck: false}})
            }
            QtObject {
                id: helper
                property bool running: false
                property var command: []
                property int starts: 0
                property var signals: []
                signal exited(int exitCode, int exitStatus)
                onRunningChanged: if (running) starts++
                function signal(value) { signals = signals.concat([value]); }
                function finish(result, code) {
                    probe.receive(JSON.stringify({result: result, code: code, elapsedMs: 3}));
                    running = false;
                    exited(0, 0);
                }
            }
            Panel.PortalProbe {
                id: probe
                network: host.network
                settings: host.settings
                helper: host.helper
                noticeHelper: host.notice
                vpnState: host.vpn
                noticeHelperPath: "/never-executed/portal_notice.py"
                noticeIconDirectory: "/fake/icons"
                noticeLockPath: "/fake/runtime/portal.lock"
                postedMs: 80
                acquiringMs: 400
                followUpMs: [60, 120, 180]
                helperPath: "/never-executed/captive_probe.py"
                retryMs: 60
                reopenMs: 100
                termMs: 250
                killMs: 50
            }
        }
    }
    function make() {
        return createTemporaryObject(fixture, suite);
    }
    function portal(h) {
        enable(h);
        h.helper.finish("portal", "body-portal");
        tryCompare(h.notice, "starts", 1);
        tryCompare(h.probe, "noticeId", 42);
    }
    function test_one_card_per_association() {
        const h = make();
        portal(h);
        compare(h.notice.command, ["python3", "-B", "/never-executed/portal_notice.py", "--lock", "/fake/runtime/portal.lock"]);
        compare(h.notice.writes, [{summary: "Wi-Fi needs sign-in", body: "secret-ssid", icon: "/fake/icons/notice-wifi.svg", action: true, replaces: 0}]);
        h.probe.opened();
        compare(h.notice.starts, 1);
    }
    function test_no_card_with_key_off_or_unknown_or_online() {
        const h = make();
        h.network.snapshot = snapshot();
        wait(10);
        compare(h.notice.starts, 0);
        enable(h);
        h.helper.finish("unknown", "connect-failed");
        wait(10);
        compare(h.notice.starts, 0);
        h.probe.start();
        h.helper.finish("online", "ok");
        wait(10);
        compare(h.notice.starts, 0);
    }
    function test_repeated_portal_posts_nothing() {
        const h = make();
        portal(h);
        h.probe.start();
        h.helper.finish("portal", "body-portal");
        wait(10);
        compare(h.notice.starts, 1);
        compare(h.notice.writes.length, 1);
        compare(h.notice.signals.length, 0);
    }
    function test_dismissal_suppresses_the_association() {
        const h = make();
        portal(h);
        h.probe.receiveNotice('{"event":"closed","reason":2}');
        tryCompare(h.notice, "running", false);
        h.probe.start();
        h.helper.finish("portal", "body-portal");
        wait(10);
        compare(h.notice.starts, 1);
    }
    function test_new_association_closes_the_old_card_first() {
        const h = make();
        portal(h);
        h.notice.autoExit = false;
        h.network.snapshot = snapshot("next-secret-ssid");
        h.helper.finish("portal", "body-portal");
        tryCompare(h.notice, "signals", [15]);
        compare(h.notice.starts, 1);
        h.notice.finish();
        tryCompare(h.notice, "starts", 2);
        tryCompare(h.probe, "noticeId", 42);
        compare(h.notice.writes[1].body, "next-secret-ssid");
        compare(h.notice.writes[1].replaces, 0);
    }
    function test_online_closes_the_card() {
        const h = make();
        portal(h);
        h.probe.start();
        h.helper.finish("online", "ok");
        tryCompare(h.notice, "signals", [15]);
        tryCompare(h.notice, "running", false);
        compare(h.notice.starts, 1);
    }
    function test_predecessor_retirement_does_not_consume_posting_budget() {
        const h = make();
        portal(h);
        h.notice.autoExit = false;
        h.notice.autoReady = false;
        h.notice.autoPost = false;
        h.network.snapshot = snapshot("next-secret-ssid");
        h.helper.finish("portal", "body-portal");
        tryCompare(h.notice, "signals", [15, 9]);
        h.notice.finish();
        tryCompare(h.notice, "starts", 2);
        wait(120);
        compare(h.notice.writes.length, 1);
        compare(h.notice.signals, [15, 9]);
        h.probe.receiveNotice('{"event":"ready"}');
        compare(h.notice.writes.length, 2);
        wait(30);
        h.probe.receiveNotice('{"event":"ready"}');
        compare(h.notice.writes.length, 2);
        h.probe.receiveNotice('{"event":"posted","id":43}');
        wait(100);
        compare(h.notice.signals, [15, 9]);
    }
    function test_cold_start_waits_for_readiness_and_cancel_ignores_late_ready() {
        const h = make();
        h.notice.autoReady = false;
        h.notice.autoExit = false;
        enable(h);
        h.helper.finish("portal", "body-portal");
        tryCompare(h.notice, "starts", 1);
        wait(120);
        compare(h.notice.writes.length, 0);
        compare(h.notice.signals, []);
        h.settings.snapshot = {network: {captivePortalCheck: false}};
        h.probe.receiveNotice('{"event":"ready"}');
        compare(h.notice.writes.length, 0);
        compare(h.notice.signals, [15]);
        tryCompare(h.notice, "signals", [15, 9]);
    }
    function test_acquisition_is_bounded_without_a_post() {
        const h = make();
        h.notice.autoReady = false;
        h.notice.autoExit = false;
        h.probe.acquiringMs = 60;
        enable(h);
        h.helper.finish("portal", "body-portal");
        tryCompare(h.notice, "signals", [15, 9]);
        compare(h.notice.writes.length, 0);
    }
    function test_online_closes_owning_association_after_immediate_route_transfer() {
        const h = make();
        h.network.snapshot = dual("wlan0");
        h.settings.snapshot = {network: {captivePortalCheck: true}};
        h.helper.finish("portal", "body-portal");
        tryCompare(h.probe, "noticeId", 42);
        const association = h.probe.selectedAssociation;
        h.probe.launcher = url => true;
        verify(h.probe.openSignIn());
        h.probe.start();
        h.helper.finish("online", "ok");
        h.network.snapshot = dual("wlan1");
        verify(h.probe.selectedAssociation !== association);
        tryCompare(h.notice, "signals", [15]);
        compare(h.probe.followAssociation, -1);
    }
    function test_exit_node_card_has_no_action_and_is_replaced_when_it_clears() {
        const h = make();
        h.vpn.snapshot = {exitNode: "exit", tailscale: "connecting"};
        h.settings.snapshot = {network: {captivePortalCheck: true}, appearance: {heavy: true}};
        h.network.snapshot = snapshot();
        h.helper.finish("portal", "body-portal");
        tryCompare(h.probe, "noticeId", 42);
        compare(h.notice.writes[0].action, false);
        compare(h.notice.writes[0].body, "secret-ssid\nTurn off Tailscale's exit node to sign in.");
        compare(h.notice.writes[0].icon, "/fake/icons/notice-wifi-heavy.svg");
        h.vpn.snapshot = {exitNode: "", tailscale: "connected"};
        tryCompare(h.notice, "writes", [h.notice.writes[0], {summary: "Wi-Fi needs sign-in", body: "secret-ssid", icon: "/fake/icons/notice-wifi-heavy.svg", action: true, replaces: 42}]);
        compare(h.notice.starts, 1);
    }
    function test_follow_ups_at_20_60_180s_after_open_sign_in_stop_at_online() {
        const h = make();
        portal(h);
        h.probe.launcher = url => true;
        compare(h.probe.followUpMs, [60, 120, 180]);
        verify(h.probe.openSignIn());
        compare(h.helper.starts, 1);
        tryCompare(h.helper, "starts", 2);
        h.helper.finish("portal", "body-portal");
        tryCompare(h.helper, "starts", 3);
        h.helper.finish("portal", "body-portal");
        tryCompare(h.helper, "starts", 4);
        h.helper.finish("portal", "body-portal");
        wait(80);
        compare(h.helper.starts, 4);
        h.probe.receiveNotice('{"event":"action","key":"default"}');
        tryCompare(h.helper, "starts", 5);
        h.helper.finish("online", "ok");
        tryCompare(h.probe, "followAssociation", -1);
        wait(180);
        compare(h.helper.starts, 5);
    }
    function test_monitor_not_current_keeps_the_card() {
        const h = make();
        portal(h);
        h.network.snapshot = {available: false};
        wait(20);
        compare(h.notice.running, true);
        compare(h.notice.signals.length, 0);
        h.network.snapshot = {available: true, interfaces: []};
        tryCompare(h.notice, "signals", [15]);
    }
    function test_key_off_closes_the_card() {
        const h = make();
        portal(h);
        h.settings.snapshot = {network: {captivePortalCheck: false}};
        tryCompare(h.notice, "signals", [15]);
        tryCompare(h.notice, "running", false);
        h.settings.snapshot = {network: {captivePortalCheck: true}};
        h.helper.finish("portal", "body-portal");
        wait(10);
        compare(h.notice.starts, 1);
    }
    function test_no_posted_line_in_5s_sends_sigterm_then_sigkill() {
        const h = make();
        h.notice.autoPost = false;
        h.notice.autoExit = false;
        enable(h);
        h.helper.finish("portal", "body-portal");
        tryCompare(h.notice, "starts", 1);
        compare(h.notice.signals, []);
        tryCompare(h.notice, "signals", [15]);
        tryCompare(h.notice, "signals", [15, 9]);
        h.notice.finish();
        wait(10);
        compare(h.notice.starts, 1);
    }
    function test_sign_in_launch_uses_only_the_probe_url_and_reports_start() {
        const h = make();
        const urls = [];
        h.probe.launcher = url => { urls.push(url); return true; };
        verify(!h.probe.openSignIn());
        compare(urls.length, 0);
        enable(h);
        h.helper.finish("portal", "body-portal");
        verify(h.probe.openSignIn());
        compare(urls, ["http://ping.archlinux.org/nm-check.txt"]);
        h.probe.launcher = url => false;
        ignoreWarning("harmony-panel portal: browser launch failed");
        verify(!h.probe.openSignIn());
    }
    Component {
        id: missingFixture
        Panel.PortalProbe {
            helperPath: "/missing/captive_probe.py"
            noticeHelperPath: "/missing/portal_notice.py"
            noticeIconDirectory: "/fake/icons"
            noticeLockPath: "/fake/runtime/portal.lock"
        }
    }
    function snapshot(name = "secret-ssid", families = [4], addresses = [{}], iface = "wlan0") {
        return {available: true, connected: true, interfaces: [{available: true, connected: true, kind: "wifi", name: name, interface: iface, primaryFamilies: families, addresses: addresses}]};
    }
    function enable(host) {
        host.network.snapshot = snapshot();
        host.settings.snapshot = {network: {captivePortalCheck: true}};
    }
    function dual(primary) {
        const first = snapshot("first", primary === "wlan0" ? [4] : [], [{}], "wlan0");
        const second = snapshot("second", primary === "wlan1" ? [4] : [], [{}], "wlan1");
        return {available: true, connected: true, interfaces: first.interfaces.concat(second.interfaces)};
    }
    function test_second_wifi_is_selected_and_route_transfer_rejects_old_result() {
        const h = make();
        h.network.snapshot = dual("wlan1");
        h.settings.snapshot = {network: {captivePortalCheck: true}};
        compare(h.helper.starts, 1);
        compare(h.helper.command[4], "wlan1");
        compare(h.probe.networkInterface, "wlan1");
        compare(h.probe.association, 2);
        h.network.snapshot = dual("wlan0");
        compare(h.helper.signals, [15]);
        compare(h.helper.starts, 1);
        compare(h.probe.networkInterface, "wlan0");
        h.helper.finish("portal", "body-portal");
        tryCompare(h.helper, "starts", 2);
        compare(h.helper.command[4], "wlan0");
        compare(h.probe.state, "probing");
        h.helper.finish("online", "ok");
        compare(h.probe.state, "online");
        compare(h.probe.association, 2);
    }
    function test_route_transfer_retains_each_associations_unknown_retry_allowance() {
        const h = make();
        h.network.snapshot = dual("wlan0");
        h.settings.snapshot = {network: {captivePortalCheck: true}};
        h.helper.finish("unknown", "connect-failed");
        const retryAt = h.probe.retryAt;
        h.network.snapshot = dual("wlan1");
        compare(h.probe.associations.wlan0.retryAt, retryAt);
        compare(h.helper.starts, 2);
        h.helper.finish("online", "ok");
        h.network.snapshot = dual("wlan0");
        compare(h.probe.state, "unknown");
        tryCompare(h.helper, "starts", 3);
        h.helper.finish("unknown", "connect-failed");
        h.network.snapshot = dual("wlan1");
        compare(h.probe.state, "online");
        compare(h.helper.starts, 3);
        h.network.snapshot = dual("wlan0");
        compare(h.probe.state, "unknown");
        wait(100);
        compare(h.helper.starts, 3);
        compare(h.probe.association, 2);
    }
    function test_one_probe_per_association() {
        const h = make();
        enable(h);
        compare(h.helper.starts, 1);
        compare(h.probe.association, 1);
        compare(h.probe.networkInterface, "wlan0");
        compare(h.helper.command, ["python3", "-B", "/never-executed/captive_probe.py", "--interface", "wlan0"]);
        h.helper.finish("online", "ok");
        h.network.snapshot = snapshot();
        compare(h.helper.starts, 1);
        h.network.snapshot = snapshot("new-ssid");
        compare(h.helper.starts, 2);
        compare(h.probe.association, 2);
        h.helper.finish("online", "ok");
        h.network.snapshot = {available: true, interfaces: []};
        h.network.snapshot = snapshot("new-ssid");
        compare(h.probe.association, 3);
        compare(h.helper.starts, 3);
        h.helper.finish("online", "ok");
    }
    function test_no_probe_with_key_off_or_empty_primary_families_or_no_addresses() {
        const h = make();
        h.network.snapshot = snapshot();
        compare(h.helper.starts, 0);
        h.network.snapshot = snapshot("secret-ssid", []);
        h.settings.snapshot = {network: {captivePortalCheck: true}};
        compare(h.helper.starts, 0);
        h.network.snapshot = snapshot("secret-ssid", [4], []);
        compare(h.helper.starts, 0);
        h.network.snapshot = snapshot();
        compare(h.helper.starts, 1);
        h.helper.finish("online", "ok");
    }
    function test_retry_after_unknown_once() {
        const h = make();
        enable(h);
        h.helper.finish("unknown", "connect-failed");
        tryCompare(h.helper, "starts", 2);
        h.helper.finish("unknown", "read-timeout");
        wait(100);
        compare(h.helper.starts, 2);
    }
    function test_reopen_while_portal_probes_at_most_once_per_10s() {
        const h = make();
        enable(h);
        h.helper.finish("portal", "body-portal");
        h.probe.opened();
        compare(h.helper.starts, 1);
        h.probe.lastMs = Date.now() - h.probe.reopenMs;
        h.probe.opened();
        compare(h.helper.starts, 2);
        compare(h.probe.state, "portal");
        h.helper.finish("portal", "status-portal");
        h.probe.opened();
        compare(h.helper.starts, 2);
    }
    function test_helper_gets_sigterm_at_7s_then_sigkill_and_logs_killed() {
        const h = make();
        enable(h);
        ignoreWarning("harmony-panel portal: probe 1 wlan0 unknown killed 250ms");
        tryCompare(h.helper, "signals", [15, 9]);
        h.helper.running = false;
        h.helper.exited(9, 1);
        compare(h.probe.state, "unknown");
        h.settings.snapshot = {network: {captivePortalCheck: false}};
    }
    function test_key_off_kills_and_drops_the_result() {
        const h = make();
        enable(h);
        h.settings.snapshot = {network: {captivePortalCheck: false}};
        compare(h.helper.signals, [15]);
        compare(h.probe.state, "off");
        tryCompare(h.helper, "signals", [15, 9]);
        h.helper.finish("portal", "body-portal");
        compare(h.probe.state, "off");
        h.settings.snapshot = {network: {captivePortalCheck: true}};
        tryCompare(h.helper, "starts", 2);
        h.helper.finish("online", "ok");
        compare(h.probe.state, "online");
    }
    function test_at_most_one_in_flight() {
        const h = make();
        enable(h);
        h.network.snapshot = snapshot("second");
        h.network.snapshot = snapshot("third");
        h.probe.opened();
        compare(h.helper.starts, 1);
        h.helper.finish("portal", "body-portal");
        tryCompare(h.helper, "starts", 2);
        compare(h.probe.state, "probing");
        compare(h.probe.association, 3);
        h.helper.finish("online", "ok");
    }
    function test_monitor_loss_and_default_route_loss_cancel_and_reject_late_result() {
        const h = make();
        enable(h);
        h.network.snapshot = {available: false};
        compare(h.helper.signals, [15]);
        h.helper.finish("portal", "body-portal");
        compare(h.probe.association, 1);
        compare(h.probe.state, "idle");
        h.network.snapshot = snapshot();
        tryCompare(h.helper, "starts", 2);
        h.network.snapshot = snapshot("secret-ssid", []);
        h.helper.finish("online", "ok");
        compare(h.probe.state, "idle");
        h.network.snapshot = snapshot();
        tryCompare(h.helper, "starts", 3);
        h.helper.finish("portal", "body-portal");
        h.network.snapshot = {available: false};
        compare(h.probe.state, "portal");
    }
    function test_missing_and_malformed_helpers_are_unknown_and_retry_is_bounded() {
        const h = make();
        enable(h);
        h.helper.running = false;
        h.helper.exited(2, 0);
        compare(h.probe.state, "unknown");
        tryCompare(h.helper, "starts", 2);
        h.probe.receive("not-json");
        h.helper.running = false;
        h.helper.exited(0, 0);
        compare(h.probe.state, "unknown");
        wait(100);
        compare(h.helper.starts, 2);
    }
    function test_missing_file_logs_error_without_starting_default_process() {
        const h = make();
        const missing = createTemporaryObject(missingFixture, suite);
        compare(missing.followUpMs, [20000, 60000, 180000]);
        compare(missing.postedMs, 5000);
        compare(missing.killMs, 1000);
        compare(missing.retryMs, 15000);
        compare(missing.reopenMs, 10000);
        compare(missing.termMs, 7000);
        compare(missing.killMs, 1000);
        missing.network = h.network;
        missing.settings = h.settings;
        enable(h);
        compare(missing.state, "unknown");
        compare(missing.helper.running, false);
        h.helper.finish("online", "ok");
        h.settings.snapshot = {network: {captivePortalCheck: false}};
    }
    function test_unknown_retry_waits_for_eligibility_without_resetting_its_allowance() {
        const h = make();
        enable(h);
        h.helper.finish("unknown", "connect-failed");
        h.network.snapshot = snapshot("secret-ssid", []);
        wait(100);
        compare(h.helper.starts, 1);
        h.network.snapshot = snapshot();
        tryCompare(h.helper, "starts", 2);
        h.helper.finish("unknown", "connect-failed");
        wait(100);
        compare(h.helper.starts, 2);
    }
    function test_disconnect_rejects_late_result_and_stale_success_does_not_reprobe() {
        const h = make();
        enable(h);
        h.network.snapshot = {available: true, interfaces: []};
        compare(h.probe.networkInterface, "");
        h.helper.finish("portal", "body-portal");
        compare(h.probe.state, "idle");
        h.network.snapshot = snapshot();
        tryCompare(h.helper, "starts", 2);
        h.helper.finish("online", "ok");
        h.network.snapshot = {available: false};
        h.network.snapshot = snapshot();
        compare(h.helper.starts, 2);
    }
}

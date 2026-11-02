import QtQuick
import QtTest
import "../PortalProbe.js" as Probe

TestCase {
    name: "PortalProbePure"
    function record() {
        return {available: true, kind: "wifi", connected: true, name: "secret-ssid", interface: "wlan0", addresses: [{}], primaryFamilies: [4]};
    }
    function test_candidate_requires_current_connected_wifi_with_default_and_address() {
        const wifi = record();
        const snapshot = {available: true, interfaces: [wifi]};
        compare(Probe.candidate(snapshot, true), wifi);
        compare(Probe.candidate(snapshot, false), null);
        for (const key of ["available", "connected", "name", "interface", "addresses", "primaryFamilies", "kind"]) {
            const broken = record();
            delete broken[key];
            compare(Probe.candidate({available: true, interfaces: [broken]}, true), null, key);
        }
        for (const patch of [{addresses: []}, {primaryFamilies: []}, {primaryFamilies: [5]}, {interface: "wlan0;id"}, {interface: "wlan0\n"}, {kind: "ethernet"}]) {
            compare(Probe.candidate({available: true, interfaces: [Object.assign(record(), patch)]}, true), null);
        }
        compare(Probe.candidate({available: false, interfaces: [wifi]}, true), null);
        compare(Probe.candidate(null, true), null);
    }
    function test_closed_codes_and_bad_protocol() {
        const codes = {online: ["ok"], portal: ["status-portal", "body-portal"], unknown: ["status-other", "resolve-failed", "resolve-timeout", "resolver-absent", "bind-refused", "connect-failed", "connect-timeout", "read-timeout", "reset", "malformed", "deadline", "interface-missing", "bad-input", "killed", "helper-missing"]};
        for (const result of Object.keys(codes)) {
            for (const code of codes[result]) {
                const value = {result: result, code: code, elapsedMs: 123};
                compare(Probe.classify(JSON.stringify(value)), value);
            }
        }
        for (const line of ["garbage", "null", "[]", "{}", '{"result":"online","code":"not-listed","elapsedMs":0}', '{"result":"online","code":"ok"}', '{"result":"online","code":"ok","elapsedMs":-1}', '{"result":"portal","code":"ok","elapsedMs":0}'])
            compare(Probe.classify(line), {result: "unknown", code: "malformed", elapsedMs: 0});
    }
    function test_reopen_boundary() {
        compare(Probe.reopenDue(500, 10499, 10000), false);
        compare(Probe.reopenDue(500, 10500, 10000), true);
    }
    function test_candidate_searches_all_connected_wifi_for_default_route_eligibility() {
        const first = Object.assign(record(), {interface: "wlan0", primaryFamilies: []});
        const second = Object.assign(record(), {interface: "wlan1"});
        const snapshot = {available: true, interfaces: [first, second]};
        compare(Probe.candidate(snapshot, true), second);
        first.primaryFamilies = [4];
        first.addresses = [];
        compare(Probe.candidate(snapshot, true), second);
        second.primaryFamilies = [];
        compare(Probe.candidate(snapshot, true), null);
    }
}

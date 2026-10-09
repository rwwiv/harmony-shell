import QtQuick
import QtTest
import "../Network.js" as Network

TestCase {
    name: "NetworkData"
    property var snapshot: null
    readonly property var networkView: Network.view(snapshot)

    function test_concurrent_physical_connections_and_authoritative_header() {
        const ethernet = {
            available: true,
            connected: true,
            kind: "ethernet",
            interface: "eth0",
            addresses: [
                {
                    family: "inet",
                    address: "192.0.2.1",
                    prefixlen: 24
                }
            ],
            primaryFamilies: [4],
            linkSpeedMbps: 2500
        };
        const wifi = {
            available: true,
            connected: true,
            kind: "wifi",
            interface: "wlan0",
            name: "  exact  SSID ",
            signal: 0,
            frequencyMHz: 5180,
            txBitrateMbps: 866.7,
            rxBitrateMbps: null,
            primaryFamilies: [6]
        };
        const data = {
            available: true,
            connected: true,
            kind: "wifi",
            primaryInterface: "eth0",
            interfaces: [ethernet, wifi]
        };
        const view = Network.view(data);
        compare(view.kind, "ethernet");
        compare(view.primaryInterface, "eth0");
        compare(view.connections, [
            {
                interface: "eth0",
                kind: "ethernet",
                ssid: "",
                ipv4: ["192.0.2.1/24"],
                linkSpeedMbps: 2500,
                txBitrateMbps: null,
                rxBitrateMbps: null,
                signal: null,
                frequencyMHz: null,
                primaryFamilies: [4],
                primary: true
            },
            {
                interface: "wlan0",
                kind: "wifi",
                ssid: "  exact  SSID ",
                ipv4: [],
                linkSpeedMbps: null,
                txBitrateMbps: 866.7,
                rxBitrateMbps: null,
                signal: 0,
                frequencyMHz: 5180,
                primaryFamilies: [6],
                primary: false
            }
        ]);
        ethernet.connected = false;
        compare(Network.view(data).connections.length, 1);
        compare(Network.view(data).primaryInterface, "");
        compare(Network.view(data).connections[0].primary, false);
        data.available = false;
        compare(Network.view(data).connections, []);
    }

    function test_no_route_no_primary_and_optional_rates_never_use_throughput() {
        const record = {
            available: true,
            connected: true,
            kind: "wifi",
            interface: "wlan0",
            downBytesPerSecond: 100000,
            upBytesPerSecond: 200000,
            rxBitrateMbps: -1,
            txBitrateMbps: "54",
            primaryFamilies: []
        };
        const view = Network.view({
            available: true,
            connected: true,
            kind: "wifi",
            primaryInterface: "wlan0",
            interfaces: [null,
                {},
                record]
        });
        compare(view.primaryInterface, "");
        compare(view.connections.length, 1);
        compare(view.connections[0].primary, false);
        compare(view.connections[0].rxBitrateMbps, null);
        compare(view.connections[0].txBitrateMbps, null);
        compare(view.connections[0].ipv4, []);
        compare(Network.view(null).connections, []);
    }

    function test_primary_inventory_preserves_only_its_own_summary_samples() {
        const ethernet = {
            available: true,
            connected: true,
            kind: "ethernet",
            interface: "eth0",
            primaryFamilies: [4],
            downBytesPerSecond: null,
            upBytesPerSecond: null,
            message: "Connected locally"
        };
        const data = {
            available: true,
            connected: true,
            kind: "ethernet",
            interface: "eth0",
            primaryInterface: "eth0",
            interfaces: [ethernet],
            downBytesPerSecond: 1024,
            upBytesPerSecond: 512,
            message: "Connected locally; some details unavailable"
        };
        const view = Network.view(data);
        compare(view.lines, ["Interface: eth0", "Down: 1.0 KiB/s · Up: 512 B/s", "Connected locally; some details unavailable"]);
        compare(view.detailWarning, "Connected locally; some details unavailable");
        compare(view.details.find(row => row.label === "Download").value, "1.0 KiB/s");
        compare(view.connections[0].linkSpeedMbps, null);

        // A summary from another interface must not contaminate the primary.
        data.interface = "wlan0";
        data.warning = "Old interface details unavailable";
        const changed = Network.view(data);
        compare(changed.lines, ["Interface: eth0"]);
        compare(changed.detailWarning, "");
        compare(changed.details.find(row => row.label === "Download").value, "—");
    }

    function test_malformed_message_updates_view_and_disconnect_clears_details() {
        snapshot = {
            available: true,
            connected: true,
            kind: "ethernet",
            address: "192.0.2.1",
            addresses: [
                {
                    address: "192.0.2.1",
                    family: "inet",
                    prefixlen: 24
                }
            ],
            message: "Connected locally;\nsome details unavailable"
        };
        compare(networkView.detailWarning, "Connected locally; some details unavailable");
        compare(networkView.lines, ["Connected locally; some details unavailable"]);
        for (const message of [42, true,
            {},
            [], null]) {
            snapshot = Object.assign({}, snapshot, {
                message: message,
                address: "192.0.2.2"
            });
            compare(networkView.name, "192.0.2.2");
            compare(networkView.detailWarning, "");
            compare(networkView.lines, []);
            verify(networkView.details.length > 1);
        }
        snapshot = Object.assign({}, snapshot, {
            connected: false,
            message: 42
        });
        compare(networkView.status, "Disconnected");
        compare(networkView.name, "");
        compare(networkView.detailWarning, "");
        compare(networkView.lines, []);
        compare(networkView.details, [
            {
                label: "Type",
                value: "Ethernet"
            }
        ]);
        snapshot = null;
    }

    function test_multiple_addresses_and_link_details() {
        const view = Network.view({
            available: true,
            connected: true,
            kind: "ethernet",
            interface: "eth0",
            address: "2001:db8::1",
            addresses: [
                {
                    address: "2001:db8::1",
                    family: "inet6",
                    prefixlen: 64
                },
                {
                    address: "192.0.2.1",
                    family: "inet",
                    prefixlen: 24
                },
                {
                    address: "192.0.2.2",
                    family: "inet",
                    prefixlen: null
                }
            ],
            mtu: 1500,
            mac: "02:AB:CD:00:00:01",
            upBytesPerSecond: 0
        });
        compare(view.details, [
            {
                label: "Type",
                value: "Ethernet"
            },
            {
                label: "Interface",
                value: "eth0",
                monospace: true
            },
            {
                label: "IPv6",
                value: "2001:db8::1/64",
                monospace: true
            },
            {
                label: "IPv4",
                value: "192.0.2.1/24",
                monospace: true
            },
            {
                label: "IPv4",
                value: "192.0.2.2",
                monospace: true
            },
            {
                label: "Download",
                value: "—"
            },
            {
                label: "Upload",
                value: "0 B/s"
            },
            {
                label: "MTU",
                value: "1500"
            },
            {
                label: "MAC",
                value: "02:ab:cd:00:00:01",
                monospace: true
            }
        ]);
        compare(view.name, "2001:db8::1");
        compare(view.status, "Connected locally");
        compare(view.detailWarning, "");
    }

    function test_wifi_formatting_preserves_header_and_legacy_lines() {
        const view = Network.view({
            available: true,
            connected: true,
            kind: "wifi",
            interface: "wlan0",
            name: "Test\nnetwork",
            address: "192.0.2.1",
            signal: 76.4,
            frequencyMHz: 5180,
            downBytesPerSecond: 1024,
            upBytesPerSecond: null,
            message: "Connected locally; some details unavailable"
        });
        compare(view.details, [
            {
                label: "Type",
                value: "Wi-Fi"
            },
            {
                label: "Interface",
                value: "wlan0",
                monospace: true
            },
            {
                label: "SSID",
                value: "Test network",
                rawValue: "Test\nnetwork"
            },
            {
                label: "Signal",
                value: "76%"
            },
            {
                label: "Frequency",
                value: "5.18 GHz"
            },
            {
                label: "Download",
                value: "1.0 KiB/s"
            },
            {
                label: "Upload",
                value: "—"
            }
        ]);
        compare(view.name, "192.0.2.1");
        compare(view.status, "Test network");
        compare(view.summary, "192.0.2.1 · Test network");
        compare(view.lines, ["Interface: wlan0", "Frequency: 5.18 GHz", "Down: 1.0 KiB/s · Up: —", "Connected locally; some details unavailable"]);
        compare(view.detailWarning, "Connected locally; some details unavailable");
    }

    function test_unknown_values_and_invalid_link_metadata() {
        const view = Network.view({
            available: true,
            connected: true,
            kind: "wifi",
            signal: null,
            frequencyMHz: -1,
            downBytesPerSecond: -1,
            mtu: true,
            mac: "ff:ff:ff:ff:ff:ff",
            addresses: [null,
                {},
                {
                    family: "inet",
                    address: "192.0.2.1",
                    prefixlen: 33
                }
            ],
            warning: "Partial\nread",
            message: "Connected locally"
        });
        compare(view.details, [
            {
                label: "Type",
                value: "Wi-Fi"
            },
            {
                label: "IPv4",
                value: "192.0.2.1",
                monospace: true
            },
            {
                label: "SSID",
                value: "—",
                rawValue: ""
            },
            {
                label: "Signal",
                value: "—"
            },
            {
                label: "Frequency",
                value: "—"
            },
            {
                label: "Download",
                value: "—"
            },
            {
                label: "Upload",
                value: "—"
            }
        ]);
        compare(view.detailWarning, "Partial read");
    }

    function test_disconnected_and_unavailable_clear_stale_details() {
        const data = {
            available: true,
            connected: true,
            kind: "wifi",
            interface: "wlan0",
            name: "Old SSID",
            signal: 80,
            frequencyMHz: 5200,
            addresses: [
                {
                    family: "inet",
                    address: "192.0.2.1",
                    prefixlen: 24
                }
            ],
            mtu: 1500,
            mac: "02:00:00:00:00:01",
            downBytesPerSecond: 2048
        };
        verify(Network.view(data).details.length > 2);
        data.connected = false;
        compare(Network.view(data).details, [
            {
                label: "Type",
                value: "Wi-Fi"
            },
            {
                label: "Interface",
                value: "wlan0",
                monospace: true
            }
        ]);
        data.available = false;
        compare(Network.view(data).details, []);
        compare(Network.view(null).details, []);
        compare(Network.view(null).detailWarning, "");
    }
}

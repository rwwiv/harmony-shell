"""Offline fixtures only: never invoke ip, sysfs collection or the system bus."""

import importlib.util
import io
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import Mock, patch


SCRIPT = Path(__file__).resolve().parents[1] / "network_monitor.py"
spec = importlib.util.spec_from_file_location("network_monitor", SCRIPT)
assert spec is not None and spec.loader is not None
loader = spec.loader
monitor = importlib.util.module_from_spec(spec)
loader.exec_module(monitor)


def link(name="eth0", connected=True, index=1):
    return {"ifname": name, "ifindex": index, "link_type": "ether",
            "flags": ["UP", "LOWER_UP"] if connected else ["UP"]}


def objects(state="connected", ssid="fixture-ssid"):
    return {"/device": {monitor.DEVICE: {"Name": "wlan0"},
                        monitor.STATION: {"State": state, "ConnectedNetwork": "/network"},
                        monitor.DIAGNOSTIC: {}},
            "/network": {monitor.NETWORK: {"Name": ssid}}}


def fake_glib():
    glib = Mock()
    glib.IO_IN, glib.IO_ERR, glib.IO_HUP = 1, 8, 16
    glib.PRIORITY_DEFAULT = 0
    glib.timeout_add.return_value = 20
    glib.timeout_add_seconds.return_value = 21
    glib.io_add_watch.return_value = 22
    return glib


class SnapshotTests(unittest.TestCase):
    def test_station_phase_and_network_are_readings_not_connected_claims(self):
        for state in ("disconnected", "connecting", "connected", "disconnecting", "roaming", None, "private"):
            with self.subTest(state=state):
                station = monitor.stations(objects(state))["wlan0"]
                self.assertEqual(station["state"], None if state == "private" else state)
                self.assertEqual(station["connected"], state in ("connected", "roaming"))
                self.assertEqual(station["network"], "/network" if state in ("connecting", "connected", "roaming") else None)

    def test_import_has_no_collection_side_effects(self):
        assert spec is not None
        with patch("subprocess.run") as run, patch("socket.socket") as socket, \
                patch("pathlib.Path.read_text") as read:
            loader.exec_module(importlib.util.module_from_spec(spec))
        run.assert_not_called()
        socket.assert_not_called()
        read.assert_not_called()

    def test_disconnected_is_available_but_no_devices_is_unavailable(self):
        status = monitor.choose_status([link(connected=False)], {}, [],
                                       {"eth0": {"physical": True}}, {})
        self.assertTrue(status["available"])
        self.assertFalse(status["connected"])
        self.assertEqual(status["message"], "Disconnected")
        self.assertFalse(monitor.choose_status([], {}, [], {}, {})["available"])

    def test_virtual_default_route_does_not_hide_physical_link(self):
        status = monitor.choose_status(
            [link("tun0"), link()], {}, [{"dst": "default", "dev": "tun0"}],
            {"tun0": {}, "eth0": {"physical": True}}, {})
        self.assertEqual(status["interface"], "eth0")
        self.assertTrue(status["connected"])
        self.assertEqual(status["address"], "")  # No Internet/address requirement.
        self.assertEqual(status["primaryInterface"], "")
        self.assertEqual(status["interfaces"][0]["primaryFamilies"], [])

    def test_all_physical_connections_have_addresses_without_default_routes(self):
        links = [link(), link("wlan0"), link("tun0"), link("eth1", False)]
        facts = {"eth0": {"physical": True}, "wlan0": {"wireless": True},
                 "eth1": {"physical": True}}
        addresses = {name: [{"local": address, "prefixlen": 24}]
                     for name, address in (("eth0", "192.0.2.1"), ("wlan0", "192.0.2.2"),
                                           ("eth1", "192.0.2.3"))}
        status = monitor.choose_status(links, addresses, [], facts, monitor.stations(objects(ssid="  raw  SSID ")))
        records = {item["interface"]: item for item in status["interfaces"]}
        self.assertEqual(set(records), {"eth0", "eth1", "wlan0"})
        self.assertEqual(records["eth0"]["addresses"][0]["address"], "192.0.2.1")
        self.assertEqual(records["wlan0"]["addresses"][0]["address"], "192.0.2.2")
        self.assertEqual(records["wlan0"]["name"], "  raw  SSID ")
        self.assertEqual(records["eth1"]["addresses"], [])
        self.assertEqual(records["eth1"]["address"], "")
        self.assertEqual(status["primaryInterface"], "")

    def test_split_family_defaults_prefer_ipv4_header_regardless_of_ipv6_metric(self):
        status = monitor.choose_status(
            [link(), link("wlan0")], {}, [
                {"dst": "default", "dev": "wlan0", "family": 4, "metric": 600},
                {"dst": "default", "dev": "eth0", "family": 6, "metric": 1}],
            {"eth0": {"physical": True}, "wlan0": {"wireless": True}}, monitor.stations(objects()))
        self.assertEqual(status["primaryInterface"], "wlan0")
        self.assertEqual(status["kind"], "wifi")
        self.assertEqual({item["interface"]: item["primaryFamilies"] for item in status["interfaces"]},
                         {"eth0": [6], "wlan0": [4]})

    def test_equal_cost_defaults_mark_each_physical_next_hop_deterministically(self):
        links = [link("eth2"), link("eth1"), link(), link("tun0")]
        facts = {name: {"physical": True} for name in ("eth0", "eth1", "eth2")}
        routes = [{"dst": "default", "metric": 50, "nexthops": [
            {"dev": "eth1"}, {"dev": "eth0"}, {"dev": "eth2", "flags": ["dead"]}]},
            {"dst": "default", "metric": 60, "dev": "eth2"},
            {"dst": "default", "metric": 0, "dev": "tun0"}]
        status = monitor.choose_status(links, {}, routes, facts, {})
        self.assertEqual(status["primaryInterface"], "eth0")
        self.assertEqual([item["primaryFamilies"] for item in status["interfaces"]], [[4], [4], []])

    def test_kernel_link_loss_clears_stale_iwd_and_addresses(self):
        status = monitor.choose_status([link("wlan0", False)],
                                       {"wlan0": [{"local": "192.0.2.1"}]},
                                       [{"dst": "default", "dev": "wlan0"}],
                                       {"wlan0": {"wireless": True}}, monitor.stations(objects()))
        self.assertFalse(status["connected"])
        self.assertEqual(status["name"], "")
        self.assertEqual(status["addresses"], [])
        self.assertEqual(status["primaryInterface"], "")

    def test_route_metric_then_name_and_connected_priority(self):
        links = [link("eth0"), link("eth1"), link("eth2", False)]
        facts = {row["ifname"]: {"physical": True} for row in links}
        routes = [{"dst": "default", "dev": "eth1", "metric": 20},
                  {"dst": "default", "dev": "eth2", "metric": 0}]
        self.assertEqual(monitor.choose_status(links, {}, routes, facts, {})["interface"], "eth1")
        self.assertEqual(monitor.choose_status(links, {}, [], facts, {})["interface"], "eth0")

    def test_multipath_and_dead_route(self):
        routes = [{"dst": "default", "dev": "eth0", "flags": ["linkdown"]},
                  {"dst": "default", "nexthops": [{"dev": "eth1"}]}]
        status = monitor.choose_status([link(), link("eth1")], {}, routes,
                                       {"eth0": {"physical": True},
                                        "eth1": {"physical": True}}, {})
        self.assertEqual(status["interface"], "eth1")

    def test_connected_network_during_association_is_not_connected(self):
        wifi = monitor.stations(objects("connecting"))
        status = monitor.choose_status([link("wlan0")], {}, [],
                                       {"wlan0": {"wireless": True}}, wifi)
        self.assertFalse(status["connected"])
        self.assertEqual(status["name"], "")

    def test_roaming_retains_active_ssid_and_contract(self):
        status = monitor.choose_status([link("wlan0")], {}, [],
                                       {"wlan0": {"wireless": True}},
                                       monitor.stations(objects("roaming")))
        self.assertTrue(status["connected"])
        self.assertEqual(status["name"], "fixture-ssid")
        self.assertEqual(status["kind"], "wifi")
        self.assertEqual(set(status), set(monitor.empty_status()))
        self.assertIsNone(status["signal"])

    def test_missing_iwd_preserves_kernel_link_with_partial_message(self):
        status = monitor.choose_status([link("wlan0")], {}, [],
                                       {"wlan0": {"wireless": True}}, {})
        self.assertTrue(status["connected"])
        self.assertEqual(status["name"], "")
        self.assertIn("details unavailable", status["message"])

    def test_first_non_link_local_address_skips_unusable(self):
        values = [{"local": "fe80::1"}, {"local": "169.254.1.2"},
                  {"local": "not-an-ip"}, {"local": "192.0.2.1", "tentative": True},
                  {"local": "2001:db8::1"}, {"local": "192.0.2.2"}]
        self.assertEqual(monitor.first_address(values), "2001:db8::1")

    def test_strength_is_clamped_and_invalid_is_unknown(self):
        for dbm, expected in [(-120, 0), (-75, 50), (-40, 100),
                              (None, None), (float("nan"), None), (True, None)]:
            self.assertEqual(monitor.strength(dbm), expected)

    def test_sysfs_speed_is_mbps_and_unknown_sentinels_are_not_rates(self):
        for text, expected in (("2500\n", 2500), ("-1", None), ("0", None), ("4294967295", None)):
            with patch.object(monitor.Path, "read_text", return_value=text):
                self.assertEqual(monitor.link_speed_for("eth0"), expected)
        with patch.object(monitor.Path, "read_text", side_effect=OSError()):
            with self.assertRaises(OSError):
                monitor.link_speed_for("eth0")

    def test_details_include_multiple_addresses_and_preserve_primary_order(self):
        values = [{"local": "2001:db8::1", "family": "inet6", "prefixlen": 64,
                   "preferred_life_time": 600, "valid_life_time": 1200},
                  {"local": "192.0.2.2", "family": "inet", "prefixlen": 24},
                  {"local": "192.0.2.3", "prefixlen": 32},
                  {"local": "2001:db8::2", "prefixlen": 128, "flags": ["temporary"]}]
        status = monitor.choose_status(
            [dict(link(), mtu=1500, address="02:AB:CD:00:00:01")],
            {"eth0": values}, [], {"eth0": {"physical": True}}, {})
        self.assertEqual(status["address"], "2001:db8::1")
        self.assertEqual(status["addresses"], [
            {"address": "2001:db8::1", "family": "inet6", "prefixlen": 64},
            {"address": "192.0.2.2", "family": "inet", "prefixlen": 24},
            {"address": "192.0.2.3", "family": "inet", "prefixlen": 32},
            {"address": "2001:db8::2", "family": "inet6", "prefixlen": 128}])
        self.assertEqual(status["mtu"], 1500)
        self.assertEqual(status["mac"], "02:ab:cd:00:00:01")

    def test_address_details_exclude_unusable_and_nonpreferred_addresses(self):
        invalid = [{"local": value} for value in
                   ("fe80::1", "169.254.1.2", "127.0.0.1", "::1", "0.0.0.0",
                    "::", "224.0.0.1", "ff02::1", "invalid", None, 123)]
        invalid += [dict(local="192.0.2.1", **extra) for extra in (
            {"tentative": True}, {"dadfailed": True}, {"flags": ["tentative"]},
            {"flags": ["dadfailed"]}, {"deprecated": True}, {"flags": ["deprecated"]},
            {"valid_life_time": 0}, {"preferred_life_time": 0},
            {"preferred_life_time": -1}, {"valid_life_time": None},
            {"preferred_life_time": True}, {"valid_life_time": "invalid"},
            {"valid_life_time": float("nan")}, {"family": "inet6"})]
        for value in invalid:
            with self.subTest(value=value):
                self.assertEqual(monitor.address_details([value]), [])
        # New details filter expired/deprecated entries without changing legacy primary.
        values = [{"local": "192.0.2.1", "preferred_life_time": 0},
                  {"local": "192.0.2.2", "valid_life_time": "forever"}]
        self.assertEqual(monitor.first_address(values), "192.0.2.1")
        self.assertEqual(monitor.address_details(values), [
            {"address": "192.0.2.2", "family": "inet", "prefixlen": None}])

    def test_unknown_prefix_is_not_invented_and_duplicates_are_removed(self):
        for prefix in (None, -1, 33, True, "24", 24.5):
            value = {"local": "192.0.2.1", "prefixlen": prefix}
            with self.subTest(prefix=prefix):
                self.assertEqual(monitor.address_details([value, value]), [
                    {"address": "192.0.2.1", "family": "inet", "prefixlen": None}])
        self.assertEqual(monitor.address_details([
            {"local": "2001:db8::1", "prefixlen": 129}])[0]["prefixlen"], None)
        self.assertEqual(monitor.address_details([
            {"local": "192.0.2.1", "prefixlen": 0}])[0]["prefixlen"], 0)

    def test_choose_status_skips_malformed_address_containers(self):
        for values in (None, {}, "invalid", 42):
            with self.subTest(values=values):
                status = monitor.choose_status([link()], {"eth0": values}, [],
                                               {"eth0": {"physical": True}}, {})
                self.assertTrue(status["available"])
                self.assertTrue(status["connected"])
                self.assertEqual(status["address"], "")
                self.assertEqual(status["addresses"], [])

    def test_missing_invalid_and_disconnected_link_details_are_empty(self):
        for mtu, mac in ((None, None), (True, True), (-1, "invalid"),
                         (0, "00:00:00:00:00:00"), (1.5, "ff:ff:ff:ff:ff:ff"),
                         ("1500", "01:00:5e:00:00:01")):
            with self.subTest(mtu=mtu, mac=mac):
                status = monitor.choose_status(
                    [dict(link(), mtu=mtu, address=mac)], {}, [],
                    {"eth0": {"physical": True}}, {})
                self.assertIsNone(status["mtu"])
                self.assertEqual(status["mac"], "")
        disconnected = monitor.choose_status(
            [dict(link(connected=False), mtu=1500, address="02:00:00:00:00:01")],
            {"eth0": [{"local": "192.0.2.1"}]}, [], {"eth0": {"physical": True}}, {})
        for status in (disconnected, monitor.empty_status()):
            self.assertEqual(status["addresses"], [])
            self.assertIsNone(status["mtu"])
            self.assertEqual(status["mac"], "")

    def test_rates_initial_reset_identity_and_missing_samples(self):
        rates = monitor.Rates()
        self.assertEqual(rates.sample("a", (100, 200), 1), (None, None))
        self.assertEqual(rates.sample("a", (200, 400), 11), (10, 20))
        self.assertEqual(rates.sample("a", (1, 2), 21), (None, None))
        self.assertEqual(rates.sample("b", (200, 400), 31), (None, None))
        self.assertEqual(rates.sample("b", None, 41), (None, None))
        self.assertEqual(rates.sample("b", (400, 600), 51), (None, None))


class BusTests(unittest.TestCase):
    def setUp(self):
        self.gio, self.glib = Mock(), fake_glib()
        self.iwd = monitor.Iwd(self.gio, self.glib, Mock())
        self.iwd.bus = Mock()
        self.iwd.owner = ":1.42"

    def test_all_calls_are_pinned_no_auto_start_and_bounded(self):
        self.iwd.bus.call_sync.return_value.unpack.return_value = (objects(),)
        self.assertIn("wlan0", self.iwd.snapshot())
        args = self.iwd.bus.call_sync.call_args.args
        self.assertEqual(args[:4], (":1.42", "/", monitor.OBJECT_MANAGER, "GetManagedObjects"))
        self.assertIs(args[6], self.gio.DBusCallFlags.NO_AUTO_START)
        self.assertEqual(args[7], 1500)
        self.iwd.snapshot()
        self.assertEqual(self.iwd.bus.call_sync.call_count, 1)

    def test_owner_lookup_targets_bus_not_service(self):
        self.iwd.bus.call_sync.return_value.unpack.return_value = (":1.99",)
        self.iwd.resolve_owner()
        args = self.iwd.bus.call_sync.call_args.args
        self.assertEqual(args[:4], (monitor.DBUS, "/org/freedesktop/DBus",
                                    monitor.DBUS, "GetNameOwner"))
        self.assertEqual(self.iwd.owner, ":1.99")
        self.assertEqual(self.iwd.bus.signal_subscribe.call_count, 3)
        for call in self.iwd.bus.signal_subscribe.call_args_list:
            self.assertEqual(call.args[0], ":1.99")

    def test_owner_loss_clears_objects_and_does_not_call_iwd(self):
        self.iwd.objects = objects()
        self.iwd.set_owner("")
        self.assertEqual(self.iwd.snapshot(), {})
        self.iwd.bus.call_sync.assert_not_called()

    def test_stale_owner_signal_is_ignored(self):
        self.iwd.dirty = False
        self.iwd.object_changed(None, ":1.0", "/", "", "", None, None)
        self.assertFalse(self.iwd.dirty)
        self.iwd.object_changed(None, ":1.42", "/", "", "", None, None)
        self.assertTrue(self.iwd.dirty)
        self.iwd.changed.assert_called_once()

    def test_failed_refresh_discards_stale_ssid(self):
        self.iwd.objects = objects()
        self.iwd.bus.call_sync.side_effect = RuntimeError("private-data")
        with patch("sys.stderr", new_callable=io.StringIO) as stderr:
            self.assertEqual(self.iwd.snapshot(), {})
        self.assertNotIn("private-data", stderr.getvalue())
        self.assertNotIn("fixture-ssid", stderr.getvalue())
        self.assertTrue(self.iwd.dirty)

    def test_diagnostics_units_and_cached_strength_fallback(self):
        station = monitor.stations(objects())["wlan0"]
        self.iwd.call = Mock(return_value={"RSSI": -62, "Frequency": 5180, "TxRate": 8667, "RxRate": 1444})
        self.assertEqual(self.iwd.radio(station), (76, 5180, 866.7, 144.4))
        self.iwd.call.assert_called_once_with(":1.42", "/device", monitor.DIAGNOSTIC,
                                              "GetDiagnostics")
        self.iwd.call = Mock(side_effect=[RuntimeError(), [("/other", -1000),
                                                          ("/network", -7500)]])
        with patch("sys.stderr", new_callable=io.StringIO):
            self.assertEqual(self.iwd.radio(station), (50, None, None, None))
        self.assertEqual(self.iwd.call.call_args.args[-1], "GetOrderedNetworks")

    def test_disconnected_station_never_queries_radio(self):
        self.iwd.call = Mock()
        self.assertEqual(self.iwd.radio(monitor.stations(objects("disconnected"))["wlan0"]),
                         (None, None, None, None))
        self.iwd.call.assert_not_called()

    def test_optional_rx_rate_is_unknown_and_actual_bitrate_fields_take_precedence(self):
        station = monitor.stations(objects())["wlan0"]
        for value in (None, 0, -1, True, "8667", float("nan")):
            self.iwd.call = Mock(return_value={"RSSI": -50, "TxBitrate": 1000, "RxRate": 999999,
                                               "RxBitrate": value})
            self.assertEqual(self.iwd.radio(station), (100, None, 100, None))
        self.iwd.call = Mock(return_value={"RSSI": -50, "TxBitrate": 8667, "RxBitrate": 1444})
        self.assertEqual(self.iwd.radio(station), (100, None, 866.7, 144.4))
        self.iwd.call = Mock(return_value={"RSSI": -50, "TxBitrate": 1000})
        self.assertEqual(self.iwd.radio(station), (100, None, 100, None))

    def test_private_async_bus_connect_has_deadline(self):
        self.iwd.bus = None
        self.gio.DBusConnectionFlags.AUTHENTICATION_CLIENT = 1
        self.gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION = 2
        self.iwd.connect()
        self.glib.timeout_add.assert_called_with(3000, self.iwd.cancel_connect)
        self.gio.DBusConnection.new_for_address.assert_called_once()
        self.iwd.cancel_connect()
        self.gio.Cancellable.return_value.cancel.assert_called_once()

    def test_bus_loss_clears_state_and_allows_reconnect(self):
        self.iwd.objects = objects()
        with patch("sys.stderr", new_callable=io.StringIO):
            self.iwd.bus_closed(self.iwd.bus, True, RuntimeError())
        self.assertIsNone(self.iwd.bus)
        self.assertEqual(self.iwd.owner, "")
        self.assertEqual(self.iwd.snapshot(), {})
        self.iwd.changed.assert_called_once()

    def test_late_successful_connection_is_closed_during_shutdown(self):
        self.iwd.closed = True
        self.iwd.close_bus = Mock()
        bus = self.gio.DBusConnection.new_for_address_finish.return_value
        self.iwd.connected(None, Mock(), None)
        self.iwd.close_bus.assert_called_once_with(bus)
        bus.signal_subscribe.assert_not_called()

    def test_close_unsubscribes_and_closes_owned_connection(self):
        bus = self.iwd.bus
        self.iwd.subscriptions = [1, 2, 3]
        self.iwd.owner_subscription = 4
        self.iwd.close()
        self.assertEqual([c.args[0] for c in bus.signal_unsubscribe.call_args_list], [1, 2, 3, 4])
        bus.close_sync.assert_called_once()
        self.assertIsNone(self.iwd.bus)


class RuntimeTests(unittest.TestCase):
    def setUp(self):
        self.glib = fake_glib()
        self.speed = patch.object(monitor, "link_speed_for", return_value=1000)
        self.speed.start()
        self.addCleanup(self.speed.stop)
        self.rfkill = patch.object(monitor, "rfkill_for", return_value=None)
        self.rfkill.start()
        self.addCleanup(self.rfkill.stop)
        self.glib_unix = Mock()
        self.glib_unix.signal_add.side_effect = [23, 24]
        self.output = io.StringIO()
        self.instance = monitor.Monitor(Mock(), self.glib, self.glib_unix, self.output)

    def test_rfkill_failure_is_null_and_logged_once_until_recovery(self):
        self.instance.iwd.snapshot = Mock(return_value=monitor.stations(objects("disconnected")))
        with patch.object(monitor, "device_facts", return_value={"wireless": True}), \
                patch.object(monitor, "rfkill_for", side_effect=[PermissionError("private"), PermissionError("private"), "soft", PermissionError("private")]), \
                patch("sys.stderr", new_callable=io.StringIO) as stderr:
            results = []
            for _ in range(4):
                with patch.object(monitor, "ip_json", side_effect=[[link("wlan0", False)], [], [], []]):
                    results.append(self.instance.collect())
        self.assertEqual([value["interfaces"][0]["blocked"] for value in results], [None, None, "soft", None])
        self.assertEqual([value["blocked"] for value in results], [None, None, "soft", None])
        records = [json.loads(line) for line in stderr.getvalue().splitlines()]
        self.assertEqual(records, [dict(level="warning", operation="rfkill_read", error="PermissionError")] * 2)


    def test_per_interface_diagnostic_failure_does_not_hide_wired_details(self):
        self.instance.iwd.snapshot = Mock(return_value=monitor.stations(objects()))
        self.instance.iwd.radio = Mock(side_effect=RuntimeError("private SSID"))
        replies = [[link(), link("wlan0")], [],
                   [{"dst": "default", "dev": "eth0"}], []]
        with patch.object(monitor, "ip_json", side_effect=replies), \
                patch.object(monitor, "device_facts", side_effect=[{"physical": True}, {"wireless": True}]), \
                patch.object(monitor, "counters_for", return_value=(0, 0)), \
                patch("sys.stderr", new_callable=io.StringIO) as stderr:
            status = self.instance.collect()
        self.assertEqual(status["primaryInterface"], "eth0")
        self.assertEqual(status["linkSpeedMbps"], 1000)
        self.assertEqual(len(status["interfaces"]), 2)
        self.assertIsNone(status["interfaces"][1]["rxBitrateMbps"])
        self.assertNotIn("private SSID", stderr.getvalue())

    def test_route_failure_clears_all_primary_designations_but_retains_connections(self):
        for failed_family in (4, 6):
            routes = [[{"dst": "default", "dev": "eth0"}], [{"dst": "default", "dev": "eth0"}]]
            routes[0 if failed_family == 4 else 1] = TimeoutError()
            self.instance.iwd.snapshot = Mock(return_value={})
            with patch.object(monitor, "ip_json", side_effect=[[link()], [], *routes]), \
                    patch.object(monitor, "device_facts", return_value={"physical": True}), \
                    patch.object(monitor, "counters_for", return_value=(0, 0)), \
                    patch("sys.stderr", new_callable=io.StringIO):
                status = self.instance.collect()
            self.assertTrue(status["connected"])
            self.assertEqual(status["primaryInterface"], "")
            self.assertEqual(status["interfaces"][0]["primaryFamilies"], [])

    def test_concurrent_rates_are_per_link_and_disconnection_discards_radio_details(self):
        self.instance.iwd.snapshot = Mock(return_value=monitor.stations(objects()))
        self.instance.iwd.radio = Mock(return_value=(72, 5180, 866.7, 433.3))
        for connected in (True, False):
            replies = [[link(), link("wlan0", connected)],
                       [{"ifname": "wlan0", "addr_info": [{"local": "192.0.2.2", "prefixlen": 24}]}],
                       [{"dst": "default", "dev": "eth0"}], []]
            with patch.object(monitor, "ip_json", side_effect=replies), \
                    patch.object(monitor, "device_facts", side_effect=[{"physical": True}, {"wireless": True}]), \
                    patch.object(monitor, "counters_for", return_value=(99999, 88888)):
                status = self.instance.collect()
            wired, wifi = status["interfaces"]
            self.assertEqual(wired["linkSpeedMbps"], 1000)
            self.assertEqual(status["primaryInterface"], "eth0")
            self.assertEqual(wifi["connected"], connected)
            self.assertEqual(wifi["txBitrateMbps"], 866.7 if connected else None)
            self.assertEqual(wifi["rxBitrateMbps"], 433.3 if connected else None)
            if not connected:
                self.assertEqual(wifi["addresses"], [])
                self.assertEqual(wifi["name"], "")
                self.assertIsNone(wifi["signal"])
                self.assertIsNone(wifi["frequencyMHz"])
        self.instance.iwd.radio.assert_called_once()

    def test_iwd_inventory_failure_does_not_make_wired_unavailable(self):
        self.instance.iwd.snapshot = Mock(side_effect=RuntimeError())
        with patch.object(monitor, "ip_json", side_effect=[[link()], [], [], []]), \
                patch.object(monitor, "device_facts", return_value={"physical": True}), \
                patch.object(monitor, "counters_for", return_value=(0, 0)), \
                patch("sys.stderr", new_callable=io.StringIO):
            status = self.instance.collect()
        self.assertTrue(status["connected"])
        self.assertEqual(status["linkSpeedMbps"], 1000)

    def test_ip_command_is_read_only_bounded_and_failure_propagates(self):
        with patch.object(monitor.subprocess, "run", return_value=Mock(stdout="[]")) as run:
            self.assertEqual(monitor.ip_json("link", "show"), [])
        self.assertEqual(run.call_args.args[0], ["ip", "-j", "link", "show"])
        self.assertEqual(run.call_args.kwargs["timeout"], 2)
        self.assertTrue(run.call_args.kwargs["check"])
        with patch.object(monitor.subprocess, "run", side_effect=subprocess.TimeoutExpired("ip", 2)):
            with self.assertRaises(subprocess.TimeoutExpired):
                monitor.ip_json("link", "show")

    def test_link_failure_is_unavailable_not_disconnected(self):
        with patch.object(monitor, "ip_json", side_effect=FileNotFoundError()), \
                patch("sys.stderr", new_callable=io.StringIO):
            status = self.instance.collect()
        self.assertFalse(status["available"])
        self.assertEqual(status["message"], "Network status unavailable")

    def test_partial_address_failure_preserves_link_and_rates(self):
        self.instance.netlink = Mock()
        self.instance.iwd.snapshot = Mock(return_value={})
        replies = [[link()], RuntimeError(), [], []]
        with patch.object(monitor, "ip_json", side_effect=replies), \
                patch.object(monitor, "device_facts", return_value={"physical": True}), \
                patch.object(monitor, "counters_for", return_value=(100, 200)), \
                patch("sys.stderr", new_callable=io.StringIO):
            status = self.instance.collect()
        self.assertTrue(status["connected"])
        self.assertIn("details unavailable", status["message"])
        self.assertIsNone(status["downBytesPerSecond"])
        self.assertEqual(status["addresses"], [])

    def test_rich_collection_reuses_inventory_and_does_not_log_identifiers(self):
        self.instance.netlink = Mock()
        self.instance.iwd.snapshot = Mock(return_value={})
        self.instance.iwd.radio = Mock()
        values = [{"local": "192.0.2.1", "prefixlen": 24, "family": "inet"}]
        replies = [[dict(link(), mtu=1500, address="02:00:00:00:00:01")],
                   [{"ifname": "eth0", "addr_info": values}], [], []]
        with patch.object(monitor, "ip_json", side_effect=replies) as inventory, \
                patch.object(monitor, "device_facts", return_value={"physical": True}), \
                patch.object(monitor, "counters_for", side_effect=OSError("02:00:00:00:00:01 192.0.2.1")), \
                patch("sys.stderr", new_callable=io.StringIO) as stderr:
            status = self.instance.collect()
        self.assertEqual([call.args for call in inventory.call_args_list], [
            ("-d", "link", "show"), ("address", "show"),
            ("-4", "route", "show", "table", "main"),
            ("-6", "route", "show", "table", "main")])
        self.assertEqual(status["addresses"][0]["address"], "192.0.2.1")
        self.assertEqual(status["mtu"], 1500)
        self.assertEqual(status["mac"], "02:00:00:00:00:01")
        self.assertEqual(json.loads(stderr.getvalue()), {
            "level": "warning", "operation": "interface_counters", "error": "OSError"})
        self.instance.iwd.radio.assert_not_called()

    def test_collect_skips_malformed_addresses_and_preserves_valid_siblings(self):
        self.instance.netlink = Mock()
        self.instance.iwd.snapshot = Mock(return_value={})
        malformed = [None, [], "invalid", 42, {}, {"local": 123},
                     {"local": "192.0.2.99", "flags": None},
                     {"local": "192.0.2.99", "flags": [{}]},
                     {"local": "192.0.2.99", "flags": "tentative"}]
        for entry in malformed:
            with self.subTest(entry=entry):
                values = [entry, {"local": "192.0.2.1", "prefixlen": 24}, entry,
                          {"local": "2001:db8::1", "prefixlen": 64}]
                replies = [[link()], [{"ifname": "eth0", "addr_info": values}], [], []]
                with patch.object(monitor, "ip_json", side_effect=replies), \
                        patch.object(monitor, "device_facts", return_value={"physical": True}), \
                        patch.object(monitor, "counters_for", return_value=(100, 200)):
                    status = self.instance.collect()
                self.assertTrue(status["available"])
                self.assertTrue(status["connected"])
                self.assertEqual(status["address"], "192.0.2.1")
                self.assertEqual(status["addresses"], [
                    {"address": "192.0.2.1", "family": "inet", "prefixlen": 24},
                    {"address": "2001:db8::1", "family": "inet6", "prefixlen": 64}])

    def test_counter_failure_is_null_and_not_zero_success(self):
        self.instance.netlink = Mock()
        self.instance.iwd.snapshot = Mock(return_value={})
        with patch.object(monitor, "ip_json", side_effect=[[link()], [], [], []]), \
                patch.object(monitor, "device_facts", return_value={"physical": True}), \
                patch.object(monitor, "counters_for", side_effect=OSError()), \
                patch("sys.stderr", new_callable=io.StringIO) as stderr:
            status = self.instance.collect()
        self.assertTrue(status["available"])
        self.assertIsNone(status["downBytesPerSecond"])
        self.assertIsNone(status["upBytesPerSecond"])
        self.assertIn("details unavailable", status["message"])
        self.assertEqual(json.loads(stderr.getvalue())["operation"], "interface_counters")

    def test_netlink_open_failure_closes_socket(self):
        sock = Mock()
        sock.bind.side_effect = PermissionError()
        with patch.object(monitor.socket, "socket", return_value=sock), \
                patch("sys.stderr", new_callable=io.StringIO):
            self.instance.open_netlink()
        sock.close.assert_called_once()
        self.assertIsNone(self.instance.netlink)

    def test_json_lines_initial_and_changes_only(self):
        self.instance.emit(monitor.empty_status())
        self.instance.emit(monitor.empty_status())
        self.instance.emit(monitor.empty_status("changed"))
        rows = [json.loads(line) for line in self.output.getvalue().splitlines()]
        self.assertEqual(len(rows), 2)
        self.assertEqual(rows[1]["message"], "changed")

    def test_broken_stdout_stops_loop(self):
        self.instance.output = Mock()
        self.instance.output.write.side_effect = BrokenPipeError()
        with patch("sys.stderr", new_callable=io.StringIO):
            self.instance.emit(monitor.empty_status())
        self.assertTrue(self.instance.stopped)
        self.instance.loop.quit.assert_called_once()

    def test_netlink_subscribes_link_address_route_and_coalesces_events(self):
        sock = Mock()
        sock.recv.side_effect = [b"event", BlockingIOError()]
        with patch.object(monitor.socket, "socket", return_value=sock):
            self.instance.open_netlink()
        sock.bind.assert_called_once_with((0, 0x551))
        sock.send.assert_not_called()
        self.assertTrue(self.instance.netlink_ready(3, 1))
        self.instance.schedule()
        self.glib.timeout_add.assert_called_once_with(150, self.instance.refresh)

    def test_netlink_error_closes_fd_and_enables_retry(self):
        sock = Mock()
        sock.recv.side_effect = OSError()
        self.instance.netlink = sock
        with patch("sys.stderr", new_callable=io.StringIO):
            self.assertFalse(self.instance.netlink_ready(3, 8))
        sock.close.assert_called_once()
        self.assertIsNone(self.instance.netlink)

    def test_sigterm_path_cleans_sources_socket_bus_and_sampling_timer(self):
        sock = Mock()
        self.instance.netlink = sock
        self.instance.netlink_watch = 22
        self.instance.iwd = Mock()
        self.instance.refresh = Mock()
        self.instance.loop.run.side_effect = self.instance.stop
        self.instance.run()
        self.assertEqual(
            [call.args for call in self.glib_unix.signal_add.call_args_list],
            [(self.glib.PRIORITY_DEFAULT, sig, self.instance.stop)
             for sig in (monitor.signal.SIGTERM, monitor.signal.SIGINT)])
        self.glib.unix_signal_add.assert_not_called()
        self.glib.timeout_add_seconds.assert_called_once_with(10, self.instance.tick)
        sock.close.assert_called_once()
        self.instance.iwd.close.assert_called_once()
        removed = {call.args[0] for call in self.glib.source_remove.call_args_list}
        self.assertEqual(removed, {21, 22, 23, 24})


class RfkillTests(unittest.TestCase):
    def test_network_state_forwards_blocked_interface_without_a_new_property(self):
        with tempfile.TemporaryDirectory(dir="/tmp/opencode") as directory:
            root = Path(directory)
            (root / "runtime").mkdir(mode=0o700)
            (root / "NetworkState.qml").symlink_to(SCRIPT.parent / "NetworkState.qml")
            (root / "network_monitor.py").write_text(
                "import json,time\nprint(json.dumps(dict(available=True,connected=False,kind='wifi',blocked='hard',interfaces=[dict(interface='wlan0',blocked='hard')])),flush=True)\ntime.sleep(2)\n")
            (root / "shell.qml").write_text('''import QtQuick
import Quickshell
import "." as Panel
Scope {
    Panel.NetworkState { id: state }
    Timer { interval: 10; running: true; repeat: true; onTriggered: {
        if (!state.snapshot.available) return;
        if (state.snapshot.blocked !== "hard" || state.snapshot.interfaces[0].blocked !== "hard")
            throw new Error("rfkill reading lost");
        console.log("RFKILL_OK"); Qt.quit();
    } }
}
''')
            env = os.environ | dict(QT_QPA_PLATFORM="offscreen", XDG_RUNTIME_DIR=str(root / "runtime"),
                                    XDG_CACHE_HOME=str(root / "cache"), XDG_STATE_HOME=str(root / "state"))
            env.pop("WAYLAND_DISPLAY", None)
            result = subprocess.run(["quickshell", "--path", str(root)], env=env,
                                    capture_output=True, text=True, timeout=5, check=False)
            output = result.stdout + result.stderr
            self.assertEqual(result.returncode, 0, output)
            self.assertIn("RFKILL_OK", output)
            self.assertNotIn("Error:", output)

    def test_matching_phy_block_states_are_read_only(self):
        for soft, hard, expected in ((0, 0, None), (1, 0, "soft"), (0, 1, "hard"), (1, 1, "hard")):
            with self.subTest(soft=soft, hard=hard), tempfile.TemporaryDirectory(dir="/tmp/opencode") as directory:
                root = Path(directory)
                phy = root / "devices/phy0"
                phy.mkdir(parents=True)
                device = root / "class/net/wlan0"
                device.mkdir(parents=True)
                (device / "phy80211").symlink_to(phy)
                entry = root / "class/rfkill/rfkill0"
                entry.mkdir(parents=True)
                (entry / "device").symlink_to(phy)
                for field, value in (("type", "wlan"), ("soft", str(soft)), ("hard", str(hard))):
                    (entry / field).write_text(value)
                original_open = Path.open
                def read_only(path, mode="r", *args, **kwargs):
                    self.assertEqual(mode, "r")
                    return original_open(path, mode, *args, **kwargs)
                with patch.object(Path, "open", read_only):
                    self.assertEqual(monitor.rfkill_for("wlan0", root), expected)

    def test_foreign_phy_and_non_wlan_records_never_block_interface(self):
        with tempfile.TemporaryDirectory(dir="/tmp/opencode") as directory:
            root = Path(directory)
            phy = root / "devices/phy0"
            phy.mkdir(parents=True)
            device = root / "class/net/wlan0"
            device.mkdir(parents=True)
            (device / "phy80211").symlink_to(phy)
            foreign = root / "devices/phy1"
            foreign.mkdir()
            for name, kind in (("rfkill0", "wlan"), ("rfkill1", "bluetooth")):
                entry = root / "class/rfkill" / name
                entry.mkdir(parents=True)
                (entry / "device").symlink_to(foreign)
                for field, value in (("type", kind), ("soft", "1"), ("hard", "1")):
                    (entry / field).write_text(value)
            self.assertIsNone(monitor.rfkill_for("wlan0", root))

    def test_unreadable_rfkill_tree_propagates_without_claiming_unblocked(self):
        with tempfile.TemporaryDirectory(dir="/tmp/opencode") as directory:
            root = Path(directory)
            phy = root / "class/net/wlan0/phy80211"
            phy.mkdir(parents=True)
            with patch.object(Path, "iterdir", side_effect=PermissionError("private")):
                with self.assertRaises(PermissionError):
                    monitor.rfkill_for("wlan0", root)


if __name__ == "__main__":
    unittest.main()

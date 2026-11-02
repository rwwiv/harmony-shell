"""Fake D-Bus only: no system bus connection or wireless actions."""

import contextlib
import copy
import importlib.util
import io
import json
import tempfile
import threading
import time
import unittest
from pathlib import Path
from unittest.mock import patch

from gi.repository import GLib

SPEC = importlib.util.spec_from_file_location(
    "wireless", Path(__file__).resolve().parents[1] / "wireless_control.py"
)
wireless = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(wireless)


class Result:
    def __init__(self, value):
        self.value = value

    def unpack(self):
        return copy.deepcopy(self.value)


class Invocation:
    def __init__(self):
        self.value = None
        self.error = None
        self.done = threading.Event()

    def return_value(self, value):
        self.value = value.unpack()
        self.done.set()

    def return_dbus_error(self, name, message):
        self.error = name
        self.done.set()


def work_until_settled(controller):
    emit = controller.emit

    def finish(value):
        emit(value)
        if not value["busy"]:
            controller.stop.set()

    controller.emit = finish
    with contextlib.redirect_stderr(io.StringIO()) as output:
        controller.work()
    return output.getvalue()


class FakeBus:
    def call(self, *args):
        *parameters, callback, user_data = args
        def run():
            try:
                result = (self.call_sync(*parameters), None)
            except Exception as error:
                result = (None, error)
            callback(self, result, user_data)
        threading.Thread(target=run).start()

    def call_finish(self, result):
        value, error = result
        if error:
            raise error
        return value

    def close_sync(self, cancellable):
        self.closed = True

    def register_object(self, *args):
        return 1

    def unregister_object(self, registration):
        return True

    def __init__(self, objects, parent=None):
        self.parent = parent
        self.owner = ":1.8"
        self.uid = 0
        self.objects = objects
        self.calls = parent.calls if parent else []
        self.own_calls = []
        self.fail_read = False
        self.hook = None
        self.closed = False

    def call_sync(
        self,
        destination,
        path,
        interface,
        method,
        parameters,
        reply_type,
        flags,
        timeout,
        cancellable,
    ):
        args = parameters.unpack()
        self.calls.append((destination, path, interface, method, args, timeout))
        self.own_calls.append(self.calls[-1])
        if timeout <= 0:
            raise AssertionError("Unbounded call")
        if method == "GetNameOwner":
            return Result((self.owner,))
        if method == "GetConnectionUnixUser":
            return Result((self.uid,))
        if method == "GetManagedObjects":
            if self.fail_read:
                raise TimeoutError("private daemon payload must not escape")
            return Result((self.objects,))
        if method == "GetOrderedNetworks":
            return Result(
                (
                    [
                        (p, -4500)
                        for p, v in self.objects.items()
                        if v.get(wireless.NETWORK, {}).get("Device") == path
                    ],
                )
            )
        if method == "GetAll":
            return Result((self.objects[path][args[0]],))
        hook = self.parent.hook if self.parent else self.hook
        if hook:
            hook(path, interface, method, args)
        if method == "Set":
            self.objects[path][args[0]][args[1]] = args[2]
        if method == "Pair":
            self.objects[path][wireless.DEVICE]["Paired"] = True
        if method == "Connect":
            self.objects[path][interface]["Connected"] = True
        if method == "Disconnect" and interface == wireless.DEVICE:
            self.objects[path][interface]["Connected"] = False
        return Result(())


class BluetoothRfkillTests(unittest.TestCase):
    def test_adapter_and_platform_blocks_are_read_only_and_hard_wins(self):
        for name in ("hci0", "tpacpi_bluetooth_sw"):
            for soft, hard, expected in ((0, 0, None), (1, 0, "soft"), (0, 1, "hard"), (1, 1, "hard")):
                with self.subTest(name=name, soft=soft, hard=hard), tempfile.TemporaryDirectory(dir="/tmp/opencode") as directory:
                    root = Path(directory)
                    entry = root / "class/rfkill/rfkill0"
                    entry.mkdir(parents=True)
                    device = root / "devices/platform/switch"
                    device.mkdir(parents=True)
                    (entry / "device").symlink_to(device)
                    for field, value in (("type", "bluetooth"), ("name", name), ("soft", str(soft)), ("hard", str(hard))):
                        (entry / field).write_text(value)
                    original = Path.open
                    def read_only(path, mode="r", *args, **kwargs):
                        self.assertEqual(mode, "r")
                        return original(path, mode, *args, **kwargs)
                    with patch.object(Path, "open", read_only):
                        self.assertEqual(wireless.bluetooth_rfkill("/org/bluez/hci0", root), expected)

    def test_foreign_radios_are_ignored_and_platform_hard_overrides_adapter_soft(self):
        with tempfile.TemporaryDirectory(dir="/tmp/opencode") as directory:
            root = Path(directory)
            device = root / "devices/platform/switch"
            device.mkdir(parents=True)
            for number, name, kind, soft, hard in (
                (0, "hci1", "bluetooth", 1, 1), (1, "wlan0", "wlan", 1, 1),
                (2, "hci0", "bluetooth", 0, 0), (3, "switch", "bluetooth", 0, 0),
            ):
                entry = root / "class/rfkill" / ("rfkill" + str(number))
                entry.mkdir(parents=True)
                (entry / "device").symlink_to(device)
                for field, value in (("name", name), ("type", kind), ("soft", str(soft)), ("hard", str(hard))):
                    (entry / field).write_text(value)
            self.assertIsNone(wireless.bluetooth_rfkill("/org/bluez/hci0", root))
            (root / "class/rfkill/rfkill2/soft").write_text("1")
            (root / "class/rfkill/rfkill3/hard").write_text("1")
            self.assertEqual(wireless.bluetooth_rfkill("/org/bluez/hci0", root), "hard")

    def test_unreadable_or_invalid_tree_does_not_claim_unblocked(self):
        with tempfile.TemporaryDirectory(dir="/tmp/opencode") as directory:
            with self.assertRaises(OSError):
                wireless.bluetooth_rfkill("/org/bluez/hci0", Path(directory))
            with patch.object(Path, "iterdir", side_effect=PermissionError("private")):
                with self.assertRaises(PermissionError):
                    wireless.bluetooth_rfkill("/org/bluez/hci0", Path(directory))


class WirelessTests(unittest.TestCase):
    def test_display_passkey_updates_entered_without_changing_identity_and_cancel_withdraws(self):
        self.operation()["dispatched"] = True
        self.controller.registered = True
        ids = []
        for entered in (0, 2, 6):
            invocation = Invocation()
            self.controller.agent_call(None, self.bus.owner, self.controller.agent_path, "",
                                       "DisplayPasskey", GLib.Variant("(ouq)", (self.device, 123456, entered)), invocation)
            self.assertEqual(invocation.value, ())
            prompt = self.events[-1]["prompt"]
            ids.append(prompt["id"])
            self.assertEqual(prompt["entered"], entered)
            self.assertEqual(prompt["code"], "123456")
            self.assertTrue(prompt["display"])
            self.assertEqual(self.events[-1]["promptWithdrawal"], 0)
        self.assertEqual(len(set(ids)), 1)
        cancelled = Invocation()
        self.controller.agent_call(None, self.bus.owner, self.controller.agent_path, "",
                                   "Cancel", GLib.Variant("()", ()), cancelled)
        self.assertEqual(cancelled.value, ())
        self.assertIsNone(self.events[-1]["prompt"])
        self.assertIsNone(self.controller.prompt)
        self.assertEqual(self.events[-1]["code"], "")
        self.assertTrue(self.events[-1]["ready"])
        self.assertEqual(self.events[-1]["promptWithdrawal"], 1)
        # A later display after withdrawal is a new prompt, not a revived one.
        self.controller.agent_call(None, self.bus.owner, self.controller.agent_path, "",
                                   "DisplayPasskey", GLib.Variant("(ouq)", (self.device, 123456, 0)), Invocation())
        self.assertNotEqual(self.events[-1]["prompt"]["id"], ids[0])
        self.assertEqual(self.events[-1]["promptWithdrawal"], 1)

    def test_pin_response_null_is_not_a_withdrawal_but_later_agent_cancel_is(self):
        self.operation()
        self.controller.registered = True
        invocation = self.agent("RequestPinCode")
        prompt = self.controller.prompt
        self.controller.response(dict(lease="screen:1", requestId=1,
                                      promptId=prompt["id"], value="fixture-pin"))
        self.assertTrue(invocation.done.is_set())
        self.assertIsNone(self.events[-1]["prompt"])
        self.assertTrue(self.events[-1]["codeSent"])
        self.assertEqual(self.events[-1]["promptWithdrawal"], 0)
        cancelled = Invocation()
        self.controller.agent_call(self.controller.pairing_bus, self.bus.owner,
                                   self.controller.agent_path, "", "Cancel",
                                   GLib.Variant("()", ()), cancelled)
        self.assertEqual(cancelled.value, ())
        self.assertIsNone(self.events[-1]["prompt"])
        self.assertEqual(self.events[-1]["promptWithdrawal"], 1)
        self.assertTrue(self.events[-1]["busy"])
        self.assertTrue(self.events[-1]["ready"])
        self.assertFalse(self.controller.active.get("cancelled"))

    def test_cancel_during_post_pair_connect_readback_uses_live_request(self):
        def incomplete(path, interface, method, args):
            if method == "Connect":
                self.bus.objects[self.device][wireless.DEVICE]["Connected"] = False
        self.bus.hook = incomplete
        op = self.operation()
        original_refresh = self.controller.refresh
        def refresh():
            original_refresh()
            if self.controller.phase == "connecting" and any(call[3] == "Connect" for call in self.bus.calls):
                self.controller.cancel("screen:1")
                self.controller.snapshot["entries"][0]["connected"] = False
        with patch.object(self.controller, "refresh", side_effect=refresh):
            self.controller.run_action(op)
        self.controller.unregister_agent()
        self.assertTrue(op["cancelled"])
        self.assertEqual(self.controller.code, "Cancelled")
        self.assertTrue(self.controller.ready)

    def test_pair_then_connect_publishes_phases_and_idempotent_success(self):
        for pair_exists, connected in ((False, False), (True, False), (False, True)):
            with self.subTest(pair_exists=pair_exists, connected=connected):
                self.setUp()
                def complete(path, interface, method, args):
                    if method == "Pair" and pair_exists:
                        self.bus.objects[self.device][wireless.DEVICE]["Paired"] = True
                        raise wireless.Gio.DBusError.new_for_dbus_error(
                            wireless.BLUEZ + ".Error.AlreadyExists", "private")
                    if method == "Connect" and connected:
                        self.bus.objects[self.device][wireless.DEVICE]["Connected"] = True
                        raise wireless.Gio.DBusError.new_for_dbus_error(
                            wireless.BLUEZ + ".Error.AlreadyConnected", "private")
                self.bus.hook = complete
                self.operation()
                self.assertEqual(work_until_settled(self.controller), "")
                self.assertEqual([call[3] for call in self.bus.calls if call[3] in ("Pair", "Connect")],
                                 ["Pair", "Connect"])
                phases = [event["phase"] for event in self.events]
                self.assertLess(phases.index("pairing"), phases.index("connecting"))
                self.assertEqual(self.events[-1]["phase"], "connecting")
                self.assertEqual(self.events[-1]["code"], "")
                self.assertTrue(self.events[-1]["snapshot"]["entries"][0]["connected"])
                self.assertFalse(any(call[3] == "Set" for call in self.bus.calls))

    def test_pair_partial_connect_failure_keeps_connecting_phase_and_rejects_prompts(self):
        rejected = []
        def fail(path, interface, method, args):
            if method == "Connect":
                rejected.append(self.agent("RequestPinCode").error)
                raise wireless.Gio.DBusError.new_for_dbus_error(
                    wireless.BLUEZ + ".Error.NotReady", "private")
        self.bus.hook = fail
        self.operation()
        diagnostics = work_until_settled(self.controller)
        self.assertEqual(len(rejected), 1)
        self.assertTrue(rejected[0])
        self.assertEqual(self.events[-1]["phase"], "connecting")
        self.assertEqual(self.events[-1]["code"], "NotReady")
        self.assertTrue(self.events[-1]["snapshot"]["entries"][0]["saved"])
        self.assertFalse(self.events[-1]["snapshot"]["entries"][0]["connected"])
        self.assertNotIn("private", diagnostics)

    def test_pair_code_sent_tracks_only_accepted_pin_or_passkey_in_this_attempt(self):
        for method, value, expected in (("RequestPinCode", "fixture-pin", True),
                                         ("RequestPasskey", "123456", True),
                                         ("RequestConfirmation", True, False)):
            with self.subTest(method=method):
                self.setUp()
                self.operation()
                self.controller.registered = True
                invocation = self.agent(method)
                prompt = self.controller.prompt
                self.assertFalse(self.events[-1]["codeSent"])
                self.controller.response(dict(lease="wrong", requestId=1, promptId=prompt["id"], value=value))
                self.assertFalse(self.controller.code_sent)
                self.controller.response(dict(lease="screen:1", requestId=1, promptId=prompt["id"], value=value))
                self.assertTrue(invocation.done.is_set())
                self.assertEqual(self.events[-1]["codeSent"], expected)
                self.controller.active = None
                self.controller.tasks.get_nowait()
                self.controller.submit(dict(action="pair", target=self.device, value=None,
                                            requestId=2, lease="screen:1"))
                self.assertFalse(self.events[-1]["codeSent"])
                self.assertEqual(self.events[-1]["phase"], "pairing")

    def test_bluetooth_discovery_in_progress_observes_running_search_as_success(self):
        def discovery(path, interface, method, args):
            if method == "StartDiscovery":
                self.bus.objects[self.adapter][wireless.ADAPTER]["Discovering"] = True
                raise wireless.Gio.DBusError.new_for_dbus_error(
                    wireless.BLUEZ + ".Error.InProgress", "private")
        self.bus.hook = discovery
        self.operation("scan", self.adapter)
        self.assertEqual(work_until_settled(self.controller), "")
        self.assertEqual(self.events[-1]["code"], "")
        self.assertEqual(self.events[-1]["error"], "")
        self.assertTrue(self.events[-1]["snapshot"]["adapters"][0]["scanning"])
        self.assertTrue(self.events[-1]["discovering"])

    def test_bluetooth_busy_and_not_ready_legacy_copy_is_kind_specific(self):
        for code, expected in (("InProgress", "Bluetooth is busy. Try again."),
                               ("NotReady", "Bluetooth isn't ready. Try again.")):
            with self.subTest(code=code):
                self.operation()
                error = wireless.Gio.DBusError.new_for_dbus_error(
                    wireless.BLUEZ + ".Error." + code, "private")
                with patch.object(self.controller, "run_action", side_effect=error):
                    work_until_settled(self.controller)
                self.assertEqual(self.events[-1]["code"], code)
                self.assertEqual(self.events[-1]["error"], expected)
                self.controller.stop.clear()
                self.controller.last_accepted_id = 0

    def test_bluetooth_rfkill_failure_is_null_and_logged_once_until_recovery(self):
        with patch.object(wireless, "bluetooth_rfkill", side_effect=[
            PermissionError("private"), PermissionError("private"), "soft", PermissionError("private"),
        ]), contextlib.redirect_stderr(io.StringIO()) as output:
            for expected in (None, None, "soft", None):
                self.controller.refresh()
                self.controller.publish()
                self.assertTrue(self.events[-1]["ready"])
                self.assertEqual(self.events[-1]["snapshot"]["adapters"][0]["blocked"], expected)
        records = [json.loads(line) for line in output.getvalue().splitlines()]
        self.assertEqual(len(records), 2)
        for record in records:
            self.assertEqual(record["operation"], "rfkill_read")
            self.assertEqual(record["error"], "PermissionError")
        self.assertNotIn("private", output.getvalue())

    def test_bluetooth_absent_service_keeps_polling_and_recovers(self):
        error = wireless.Gio.DBusError.new_for_dbus_error(
            wireless.DBUS + ".Error.NameHasNoOwner", "private")
        original = self.bus.call_sync
        def absent(*args):
            if args[3] == "GetNameOwner":
                raise error
            return original(*args)
        with patch.object(self.bus, "call_sync", side_effect=absent):
            for _ in range(3):
                self.controller.refresh()
                self.controller.publish()
                self.assertEqual(self.events[-1]["service"], "absent")
                self.assertFalse(self.events[-1]["ready"])
                self.assertEqual(self.events[-1]["error"], "")
                self.assertFalse(self.controller.stop.is_set())
                self.assertFalse(self.bus.closed)
        self.controller.refresh()
        self.controller.publish()
        self.assertIsNone(self.events[-1]["service"])
        self.assertTrue(self.events[-1]["ready"])

    def test_bluetooth_owner_lookup_failure_is_not_absence(self):
        self.controller.service_state = "absent"
        error = wireless.Gio.DBusError.new_for_dbus_error(
            wireless.DBUS + ".Error.AccessDenied", "private")
        with patch.object(self.bus, "call_sync", side_effect=error):
            diagnostics = work_until_settled(self.controller)
        self.assertIsNone(self.events[-1]["service"])
        self.assertFalse(self.events[-1]["ready"])
        self.assertEqual(self.events[-1]["error"], "Wireless service unavailable.")
        self.assertEqual(json.loads(diagnostics)["operation"], "read")
        self.assertNotIn("private", diagnostics)

    def test_bluetooth_inventory_publishes_allowlisted_icons_only(self):
        icons = {
            "audio-headset", "audio-headphones", "audio-card", "input-keyboard",
            "input-mouse", "input-gaming", "input-tablet", "phone", "computer",
            "video-display", "camera-photo", "camera-video", "printer", "multimedia-player",
        }
        for icon in (*sorted(icons), "unlisted", None):
            with self.subTest(icon=icon):
                result = wireless.inventory("bluetooth", {
                    "/device": {wireless.DEVICE: {"Icon": icon}},
                }, {})
                self.assertEqual(result["entries"][0]["icon"], icon if icon in icons else None)

    def test_bluetooth_inventory_distinguishes_names_from_address_alias(self):
        for fields, named in (
            ({"Alias": "AA-BB-CC-DD-EE-FF"}, False),
            ({"Alias": "aa-bb-cc-dd-ee-ff"}, False),
            ({"Name": "Headphones", "Alias": "AA-BB-CC-DD-EE-FF"}, True),
            ({"Alias": "Headphones"}, True),
            ({}, False),
        ):
            with self.subTest(fields=fields):
                result = wireless.inventory("bluetooth", {
                    "/device": {wireless.DEVICE: dict(fields, Address="AA:BB:CC:DD:EE:FF")},
                }, {})
                self.assertEqual(result["entries"][0]["named"], named)
                self.assertEqual(result["entries"][0]["address"], "AA:BB:CC:DD:EE:FF")

    def test_bluetooth_inventory_preserves_power_state_or_unknown(self):
        for state in ("on", "off", "off-blocked", "off-enabling", "on-disabling", None):
            with self.subTest(state=state):
                fields = {"Powered": True}
                if state is not None:
                    fields["PowerState"] = state
                result = wireless.inventory("bluetooth", {"/adapter": {wireless.ADAPTER: fields}}, {})
                self.assertEqual(result["adapters"][0]["powerState"], state)
                self.assertTrue(result["adapters"][0]["powered"])

    def test_wifi_disconnect_guards_station_and_confirms_already_left_network(self):
        for state, network in (("disconnected", "/old"), ("connecting", "/other"),
                               ("connected", "/other"), ("roaming", "/other")):
            with self.subTest(state=state, network=network):
                bus = FakeBus({"/station": {
                    wireless.IWD + ".Device": {"Powered": True},
                    wireless.STATION: {"State": state, "ConnectedNetwork": network},
                }})
                events = []
                controller = wireless.Controller("wifi", bus, events.append)
                controller.refresh()
                controller.submit(dict(action="disconnect", target="/station", value="/old",
                                       requestId=1, lease="screen:1"))
                self.assertEqual(work_until_settled(controller), "")
                self.assertFalse(events[-1]["busy"])
                self.assertEqual(events[-1]["code"], "")
                self.assertEqual(events[-1]["snapshot"]["adapters"][0]["state"], state)
                self.assertFalse(any(call[3] == "Disconnect" for call in bus.calls))

    def test_wifi_disconnect_dispatches_only_matching_connected_station(self):
        for state in ("connected", "roaming"):
            with self.subTest(state=state):
                objects = {"/station": {
                    wireless.IWD + ".Device": {"Powered": True},
                    wireless.STATION: {"State": state, "ConnectedNetwork": "/old"},
                }}
                bus = FakeBus(objects)
                controller = wireless.Controller("wifi", bus, lambda value: None)
                def disconnect(path, interface, method, args):
                    if method == "Disconnect":
                        objects[path][interface]["State"] = "disconnected"
                bus.hook = disconnect
                controller.run_action(dict(action="disconnect", target="/station", value="/old"))
                writes = [call for call in bus.calls if call[3] == "Disconnect"]
                self.assertEqual(writes, [(bus.owner, "/station", wireless.STATION,
                                           "Disconnect", (), 15000)])
                self.assertTrue(controller.confirmed(dict(action="disconnect", target="/station", value="/old")))

    def test_wifi_disconnect_not_connected_reply_is_success(self):
        objects = {"/station": {
            wireless.IWD + ".Device": {"Powered": True},
            wireless.STATION: {"State": "connected", "ConnectedNetwork": "/old"},
        }}
        bus = FakeBus(objects)
        events = []
        controller = wireless.Controller("wifi", bus, events.append)
        controller.refresh()
        def disconnect(path, interface, method, args):
            if method == "Disconnect":
                objects[path][interface]["State"] = "disconnected"
                raise wireless.Gio.DBusError.new_for_dbus_error(wireless.IWD + ".NotConnected", "private")
        bus.hook = disconnect
        controller.submit(dict(action="disconnect", target="/station", value="/old",
                               requestId=1, lease="screen:1"))
        self.assertEqual(work_until_settled(controller), "")
        self.assertEqual(events[-1]["error"], "")
        self.assertEqual(events[-1]["code"], "")
        self.assertEqual(events[-1]["snapshot"]["adapters"][0]["state"], "disconnected")

    def test_wifi_forget_known_path_survives_range_loss_and_confirms_absence(self):
        for in_range in (False, True):
            for vanished in (False, True):
                with self.subTest(in_range=in_range, vanished=vanished):
                    objects = {"/station": {wireless.IWD + ".Device": {"Powered": True}}}
                    if not vanished:
                        objects["/known"] = {wireless.KNOWN: {"Name": "Private", "Type": "psk"}}
                        if in_range:
                            objects["/network"] = {wireless.NETWORK: {
                                "Device": "/station", "Name": "Private", "Type": "psk", "KnownNetwork": "/known",
                            }}
                    bus = FakeBus(objects)
                    controller = wireless.Controller("wifi", bus, lambda value: None)
                    def forget(path, interface, method, args):
                        if method == "Forget":
                            del objects[path]
                            if "/network" in objects:
                                del objects["/network"][wireless.NETWORK]["KnownNetwork"]
                    bus.hook = forget
                    controller.run_action(dict(action="forget", target="/known", value=None))
                    writes = [call[1:4] for call in bus.calls if call[3] == "Forget"]
                    self.assertEqual(writes, [] if vanished else [("/known", wireless.KNOWN, "Forget")])
                    self.assertTrue(controller.confirmed(dict(action="forget", target="/known")))

    def test_wifi_forget_does_not_require_a_powered_or_present_adapter(self):
        for adapter_present in (False, True):
            with self.subTest(adapter_present=adapter_present):
                objects = {"/known": {wireless.KNOWN: {"Name": "Private", "Type": "psk"}}}
                if adapter_present:
                    objects["/station"] = {wireless.IWD + ".Device": {"Powered": False}}
                bus = FakeBus(objects)
                controller = wireless.Controller("wifi", bus, lambda value: None)
                def forget(path, interface, method, args):
                    if method == "Forget":
                        del objects[path]
                bus.hook = forget
                controller.run_action(dict(action="forget", target="/known", value=None))
                self.assertEqual([call[1:4] for call in bus.calls if call[3] == "Forget"],
                                 [("/known", wireless.KNOWN, "Forget")])

    def test_wifi_disconnect_readback_waits_through_disconnecting_same_network(self):
        objects = {"/station": {
            wireless.IWD + ".Device": {"Powered": True},
            wireless.STATION: {"State": "connected", "ConnectedNetwork": "/old"},
        }}
        bus = FakeBus(objects)
        controller = wireless.Controller("wifi", bus, lambda value: None)
        op = dict(action="disconnect", target="/station", value="/old")
        def disconnect(path, interface, method, args):
            if method == "Disconnect":
                objects[path][interface]["State"] = "disconnecting"
        bus.hook = disconnect
        def complete(delay):
            self.assertEqual(delay, .25)
            self.assertFalse(controller.confirmed(op))
            objects["/station"][wireless.STATION]["ConnectedNetwork"] = "/other"
        with patch.object(controller.stop, "wait", side_effect=complete) as waiting:
            controller.run_action(op)
        waiting.assert_called_once()
        self.assertTrue(controller.confirmed(op))

    def test_wifi_disconnect_and_forget_publish_sanitized_remote_failure_codes(self):
        for action in ("disconnect", "forget"):
            for code in ("PermissionDenied", "Failed", "NotConnected", "NotFound"):
                if action == "disconnect" and code == "NotConnected":
                    continue  # The success case is covered separately.
                with self.subTest(action=action, code=code):
                    objects = {
                        "/station": {wireless.IWD + ".Device": {"Powered": True},
                                     wireless.STATION: {"State": "connected", "ConnectedNetwork": "/private"}},
                        "/known": {wireless.KNOWN: {"Name": "private", "Type": "psk"}},
                    }
                    bus = FakeBus(objects)
                    events = []
                    controller = wireless.Controller("wifi", bus, events.append)
                    controller.refresh()
                    def fail(path, interface, method, args):
                        raise wireless.Gio.DBusError.new_for_dbus_error(wireless.IWD + "." + code, "private-payload")
                    bus.hook = fail
                    controller.submit(dict(action=action, target="/station" if action == "disconnect" else "/known",
                                           value="/private", requestId=1, lease="screen:1"))
                    diagnostics = work_until_settled(controller)
                    self.assertEqual(events[-1]["code"], code)
                    self.assertEqual(json.loads(diagnostics)["code"], code)
                    self.assertNotIn("private", diagnostics)

    def test_bluetooth_disconnect_remains_device_targeted(self):
        self.bus.objects[self.device][wireless.DEVICE]["Connected"] = True
        self.operation("disconnect")
        self.assertEqual(work_until_settled(self.controller), "")
        writes = [call[1:4] for call in self.bus.calls if call[3] == "Disconnect"]
        self.assertEqual(writes, [(self.device, wireless.DEVICE, "Disconnect")])

    def test_per_kind_remote_errors_publish_allowlisted_codes_without_payloads(self):
        expected = {
            "wifi": {
                "Failed", "Aborted", "NotAvailable", "InProgress", "PermissionDenied",
                "InvalidFormat", "InvalidArguments", "AlreadyExists", "NotConnected",
                "NoAgent", "NotConfigured", "NotSupported", "NotFound", "NotHidden",
                "AlreadyProvisioned", "ServiceSetOverlap", "Timeout", "NoReply",
            },
            "bluetooth": {
                "AccessDenied", "NotAuthorized", "NotReady", "NoAgent", "Busy", "InProgress",
                "AuthenticationFailed", "AuthenticationRejected", "AuthenticationCanceled",
                "NotSupported", "Timeout", "NoReply",
                "InvalidArguments", "Failed", "AlreadyExists", "AuthenticationTimeout",
                "ConnectionAttemptFailed", "UnknownObject", "AlreadyConnected",
            },
        }
        for kind, names in expected.items():
            for name in expected["wifi"] | expected["bluetooth"] | {"synthetic-password"}:
                with self.subTest(kind=kind, name=name):
                    events = []
                    controller = wireless.Controller(kind, FakeBus({}), events.append)
                    controller.ready = True
                    controller.submit(dict(action="power", target="/private", value=True,
                                           requestId=1, lease="screen:1"))
                    error = wireless.Gio.DBusError.new_for_dbus_error(
                        "example.Error." + name, "synthetic-password")
                    with patch.object(controller, "run_action", side_effect=error):
                        diagnostics = work_until_settled(controller)
                    code = name if name in names else "Unknown"
                    self.assertEqual(events[-1]["code"], code)
                    self.assertEqual(json.loads(diagnostics)["code"], code)
                    self.assertTrue(events[-1]["error"])
                    self.assertNotIn("synthetic-password", diagnostics)
                    self.assertNotIn("/private", diagnostics)

    def test_local_error_codes_publish_legacy_text_and_sanitized_diagnostics(self):
        for error, code in (
            (wireless.Deadline(), "Deadline"),
            (wireless.Unconfirmed(), "Unconfirmed"),
            (wireless.ControllerError("AgentUnavailable"), "AgentUnavailable"),
            (wireless.ControllerError("Gone"), "Gone"),
            (wireless.ControllerError("ServiceRestarted"), "ServiceRestarted"),
        ):
            with self.subTest(code=code):
                self.setUp()
                self.operation()
                with patch.object(self.controller, "run_action", side_effect=error):
                    diagnostics = work_until_settled(self.controller)
                self.assertEqual(self.events[-1]["code"], code)
                self.assertEqual(self.events[-1]["error"], wireless.LOCAL_ERRORS[code])
                self.assertEqual(json.loads(diagnostics)["code"], code)

    def test_missing_dispatch_target_publishes_gone(self):
        self.operation(target="/missing")
        work_until_settled(self.controller)
        self.assertEqual(self.events[-1]["code"], "Gone")
        self.assertFalse(any(call[3] == "Pair" for call in self.bus.calls))

    def test_failed_background_read_does_not_replace_action_outcome(self):
        self.controller.code = "AuthenticationFailed"
        self.controller.error = wireless.ERROR_MESSAGES["AuthenticationFailed"]
        self.bus.fail_read = True
        work_until_settled(self.controller)
        self.assertEqual(self.events[-1]["code"], "AuthenticationFailed")
        self.assertEqual(self.events[-1]["error"], wireless.ERROR_MESSAGES["AuthenticationFailed"])

    def test_rejected_attempt_resets_passphrase_delivery(self):
        self.controller.kind = "wifi"
        self.controller.code = "Unconfirmed"
        self.controller.passphrase_sent = True
        self.controller.ready = False
        self.operation("connect")
        self.assertEqual(self.events[-1]["code"], "Unknown")
        self.assertFalse(self.events[-1]["passphraseSent"])

    def test_operation_call_timeout_is_deadline_but_bus_timeout_stays_timeout(self):
        for remote in (False, True):
            with self.subTest(remote=remote):
                self.setUp()
                self.operation()
                def fail(path, interface, method, args):
                    if method == "Pair":
                        if remote:
                            raise wireless.Gio.DBusError.new_for_dbus_error(
                                "org.bluez.Error.Timeout", "private")
                        raise TimeoutError("private")
                self.bus.hook = fail
                work_until_settled(self.controller)
                self.assertEqual(self.events[-1]["code"], "Timeout" if remote else "Deadline")

    def test_saved_wifi_without_scan_result_is_visible_but_not_connectable(self):
        objects = {
            "/station": {wireless.IWD + ".Device": {"Name": "wlan0", "Powered": True}},
            "/known": {wireless.KNOWN: {"Name": "Remembered", "Type": "psk"}},
        }
        snapshot = wireless.inventory("wifi", objects, {})
        self.assertEqual(len(snapshot["entries"]), 1)
        entry = snapshot["entries"][0]
        self.assertEqual(entry["name"], "Remembered")
        self.assertTrue(entry["saved"])
        self.assertFalse(entry["available"])
        self.assertEqual(entry["known"], "/known")
        bus = FakeBus(objects)
        controller = wireless.Controller("wifi", bus, lambda value: None)
        controller.refresh()
        operation = {
            "action": "connect",
            "target": "/known",
            "value": None,
            "lease": "screen:1",
            "cancelled": False,
        }
        with self.assertRaisesRegex(ValueError, "out of range"):
            controller.run_action(operation)
        self.assertFalse(any(call[3] == "Connect" for call in bus.calls))
        operation["action"] = "forget"

        def forget(path, interface, method, args):
            if method == "Forget":
                del objects[path]

        bus.hook = forget
        controller.run_action(operation)
        self.assertTrue(
            any(call[1:4] == ("/known", wireless.KNOWN, "Forget") for call in bus.calls)
        )

    def setUp(self):
        rfkill = patch.object(wireless, "bluetooth_rfkill", return_value=None)
        rfkill.start()
        self.addCleanup(rfkill.stop)
        self.pairing_buses = []
        def connect():
            bus = FakeBus(self.bus.objects, self.bus)
            self.pairing_buses.append(bus)
            return bus
        pairing = patch.object(wireless, "pairing_connection", side_effect=connect)
        pairing.start()
        self.addCleanup(pairing.stop)
        self.adapter = "/org/bluez/hci0"
        self.device = self.adapter + "/dev_fake"
        self.bus = FakeBus(
            {
                self.adapter: {wireless.ADAPTER: {"Powered": True, "Alias": "Adapter"}},
                self.device: {
                    wireless.DEVICE: {
                        "Adapter": self.adapter,
                        "Alias": "Keyboard",
                        "Paired": False,
                        "Connected": False,
                    }
                },
            }
        )
        self.events = []
        self.controller = wireless.Controller(
            "bluetooth",
            self.bus,
            lambda value: self.events.append(copy.deepcopy(value)),
        )
        self.controller.refresh()
        self.controller.phase = "pairing"
        self.controller.agent_path = wireless.AGENT_PATH

    def operation(self, action="pair", target=None):
        self.controller.submit(
            {
                "action": action,
                "target": target or self.device,
                "requestId": 1,
                "lease": "screen:1",
                "value": True,
            }
        )
        return self.controller.active

    def agent(self, method="RequestConfirmation", sender=":1.8", target=None):
        if self.controller.active:
            self.controller.active["dispatched"] = True
        args = (
            (target or self.device, 123456)
            if method == "RequestConfirmation"
            else (target or self.device,)
        )
        invocation = Invocation()
        with contextlib.redirect_stderr(io.StringIO()):
            self.controller.agent_call(
                self.controller.pairing_bus,
                sender,
                self.controller.agent_path,
                "",
                method,
                GLib.Variant("(ou)" if len(args) == 2 else "(o)", args),
                invocation,
            )
        return invocation

    def test_agent_rejects_wrong_sender_uid_target_and_idle(self):
        self.controller.registered = True
        self.assertIsNotNone(self.agent().error)
        self.operation()
        self.assertIsNotNone(self.agent(sender=":1.99").error)
        self.assertIsNotNone(self.agent(target="/other").error)
        self.bus.uid = 1000
        self.assertIsNotNone(self.agent().error)
        self.assertIsNone(self.controller.prompt)

    def test_response_requires_current_lease_operation_and_prompt_id(self):
        self.operation()
        self.controller.registered = True
        invocation = self.agent()
        prompt = self.controller.prompt
        response = {
            "action": "respond",
            "lease": "screen:1",
            "requestId": 1,
            "promptId": prompt["id"],
            "value": True,
        }
        for field, value in (
            ("lease", "screen:2"),
            ("requestId", 0),
            ("promptId", "stale"),
        ):
            self.controller.response(response | {field: value})
            self.assertFalse(invocation.done.is_set())
        self.controller.response(response)
        self.assertEqual(invocation.value, ())
        self.assertIsNone(self.controller.prompt)
        self.controller.response(response)

    def test_daemon_owner_change_rejects_pending_reply(self):
        self.operation()
        self.controller.registered = True
        invocation = self.agent()
        prompt = self.controller.prompt
        self.bus.owner = ":1.9"
        with contextlib.redirect_stderr(io.StringIO()):
            self.controller.response(
                {
                    "lease": "screen:1",
                    "requestId": 1,
                    "promptId": prompt["id"],
                    "value": True,
                }
            )
        self.assertIsNotNone(invocation.error)
        self.assertIsNone(self.controller.prompt)

    def test_cancel_wrong_lease_does_nothing_owner_cancel_rejects_prompt(self):
        self.operation()
        self.controller.registered = True
        invocation = self.agent()
        self.controller.cancel("screen:2")
        self.assertFalse(invocation.done.is_set())
        self.controller.cancel("screen:1")
        self.assertIsNotNone(invocation.error)
        self.assertTrue(self.controller.cancellable.is_cancelled())

    def test_owner_signal_invalidates_pending_agent_immediately(self):
        self.operation()
        self.controller.registered = True
        invocation = self.agent()
        self.controller.owner_changed(
            None,
            wireless.DBUS,
            "",
            "",
            "",
            GLib.Variant("(sss)", (wireless.BLUEZ, ":1.8", "")),
        )
        self.assertFalse(self.controller.ready)
        self.assertIsNotNone(invocation.error)
        self.assertTrue(self.controller.active["ownerLost"])

    def test_read_failure_retains_confirmed_snapshot(self):
        previous = copy.deepcopy(self.controller.snapshot)
        self.bus.fail_read = True
        with self.assertRaises(TimeoutError):
            self.controller.refresh()
        self.assertEqual(previous, self.controller.snapshot)
        work_until_settled(self.controller)
        self.assertFalse(self.controller.ready)
        self.assertEqual(self.controller.read_error, "Wireless service unavailable.")
        self.assertEqual(previous, self.controller.snapshot)
        self.assertFalse(self.events[-1]["ready"])

    def test_write_success_readback_failure_does_not_claim_connected(self):
        self.bus.objects[self.device][wireless.DEVICE]["Paired"] = True
        self.controller.refresh()

        def lose_readback(path, interface, method, args):
            if method == "Connect":
                self.bus.fail_read = True

        self.bus.hook = lose_readback
        self.operation("connect")
        work_until_settled(self.controller)
        self.assertFalse(self.controller.snapshot["entries"][0]["connected"])
        self.assertTrue(self.bus.objects[self.device][wireless.DEVICE]["Connected"])
        self.assertTrue(self.controller.ready)
        self.assertTrue(self.events[-1]["ready"])
        self.assertTrue(self.events[-1]["error"])

    def test_failed_pair_before_dispatch_keeps_readiness(self):
        self.operation("pair", target="/missing")
        work_until_settled(self.controller)
        self.assertTrue(self.controller.ready)
        self.assertTrue(self.events[-1]["ready"])
        self.assertTrue(self.events[-1]["error"])
        self.assertFalse(self.controller.retired)
        self.assertFalse(any(call[3] == "Pair" for call in self.bus.calls))

    def test_error_logs_exclude_arbitrary_exception_text(self):
        output = io.StringIO()
        with contextlib.redirect_stderr(output):
            self.controller.failure("action", RuntimeError("synthetic-password"))
        self.assertNotIn("synthetic-password", output.getvalue())
        self.assertEqual("RuntimeError", json.loads(output.getvalue())["error"])

    def test_normal_reads_do_not_register_agent_or_scan(self):
        self.controller.refresh()
        self.assertFalse(
            any(
                call[3] in {"RegisterAgent", "StartDiscovery", "Scan"}
                for call in self.bus.calls
            )
        )

    def test_serial_writes_and_stale_request_rejection(self):
        first = self.operation("connect")
        self.controller.submit(
            {
                "action": "power",
                "target": self.adapter,
                "value": False,
                "requestId": 2,
                "lease": "screen:1",
            }
        )
        self.assertIs(first, self.controller.active)
        self.assertEqual(1, self.controller.tasks.qsize())

    def test_readiness_race_acknowledges_without_dispatch_or_stuck_busy(self):
        self.controller.ready = False
        self.operation("connect")
        self.assertIsNone(self.controller.active)
        self.assertEqual(1, self.events[-1]["requestId"])
        self.assertFalse(self.events[-1]["busy"])
        self.assertFalse(self.controller.tasks.qsize())

    def test_pair_uses_same_connection_agent_and_confirms_readback(self):
        op = self.operation()
        self.controller.run_action(op)
        connection = self.controller.pairing_bus
        self.controller.unregister_agent()
        methods = [call[3] for call in self.bus.calls]
        self.assertLess(methods.index("RegisterAgent"), methods.index("Pair"))
        self.assertIn("UnregisterAgent", methods)
        self.assertNotIn("RequestDefaultAgent", methods)
        self.assertTrue(self.controller.snapshot["entries"][0]["saved"])
        self.assertIsNot(connection, self.bus)
        self.assertTrue(connection.closed)
        self.assertFalse(self.bus.closed)
        self.assertEqual([call[3] for call in connection.own_calls],
                         ["RegisterAgent", "Pair", "UnregisterAgent"])
        self.assertFalse(any(call[3] in ("RegisterAgent", "Pair", "UnregisterAgent")
                             for call in self.bus.own_calls))
        self.assertTrue(
            all(
                call[0] == ":1.8"
                for call in self.bus.calls
                if call[3] in ("Pair", "RegisterAgent")
            )
        )

    def test_pairing_rejects_read_connection_callbacks_and_next_attempt_is_fresh(self):
        self.operation()["dispatched"] = True
        self.controller.register_agent()
        first = self.controller.pairing_bus
        with contextlib.redirect_stderr(io.StringIO()):
            invocation = Invocation()
            self.controller.agent_call(self.bus, self.bus.owner, self.controller.agent_path,
                                       "", "RequestPinCode", GLib.Variant("(o)", (self.device,)), invocation)
        self.assertIsNotNone(invocation.error)
        self.assertIsNone(self.controller.prompt)
        self.controller.unregister_agent()
        self.controller.register_agent()
        self.assertIsNot(self.controller.pairing_bus, first)
        self.assertTrue(first.closed)
        self.controller.unregister_agent()

    def test_cancel_after_pin_response_preserves_readiness_and_read_connection(self):
        op = self.operation()
        self.controller.register_agent()
        invocation = self.agent("RequestPinCode")
        prompt = self.controller.prompt
        self.controller.response(dict(lease="screen:1", requestId=1,
                                      promptId=prompt["id"], value="fixture-pin"))
        self.assertEqual(invocation.value, ("fixture-pin",))
        connection = self.controller.pairing_bus
        self.controller.cancel("screen:1")
        self.controller.cancel_remote(op)
        self.controller.unregister_agent()
        self.assertTrue(connection.closed)
        self.assertFalse(self.bus.closed)
        self.assertTrue(self.controller.ready)
        self.assertFalse(self.controller.stop.is_set())
        self.assertEqual(self.controller.code, "Cancelled")
        self.assertIsNone(self.controller.prompt)
        self.controller.refresh()
        self.assertTrue(self.controller.ready)

    def test_discovery_stop_only_owned_reference(self):
        self.operation("scan", self.adapter)
        self.assertIsNone(self.controller.active)
        self.controller.cancel("other")
        self.assertGreater(self.controller.discovery_until, time.monotonic())
        self.controller.cancel("screen:1")
        self.assertEqual(0, self.controller.discovery_until)
        self.controller.stop_discovery()
        self.controller.stop_discovery()
        self.assertEqual(1, sum(call[3] == "StopDiscovery" for call in self.bus.calls))
        self.assertFalse(any(call[3] == "Set" for call in self.bus.calls))

    def test_discovery_reentry_renews_owned_reference_without_stop_or_duplicate_start(self):
        started = threading.Event()
        self.bus.hook = lambda path, interface, method, args: started.set() if method == "StartDiscovery" else None
        self.operation("scan", self.adapter)
        self.assertTrue(started.wait(1))
        self.controller.cancel("screen:1")
        self.assertEqual(self.controller.discovery_until, 0)
        self.controller.submit(dict(action="scan", target=self.adapter, value=None,
                                    lease="screen:1", requestId=2))
        self.assertGreater(self.controller.discovery_until, time.monotonic() + 44)
        self.controller.stop_discovery(expired_only=True)
        self.assertEqual(sum(call[3] == "StartDiscovery" for call in self.bus.calls), 1)
        self.assertFalse(any(call[3] == "StopDiscovery" for call in self.bus.calls))

    def test_navigation_discovery_waits_for_write_or_readiness_once_and_cancel_drops_it(self):
        for unavailable, cancel in ((False, False), (True, False), (False, True), (True, True)):
            with self.subTest(unavailable=unavailable, cancel=cancel):
                self.setUp()
                started = threading.Event()
                self.bus.hook = lambda path, interface, method, args: started.set() if method == "StartDiscovery" else None
                if unavailable:
                    self.controller.ready = False
                else:
                    self.operation("trust")
                self.controller.submit(dict(action="scan", target=self.adapter, value=None,
                                            lease="screen:1", requestId=2))
                self.assertIsNotNone(self.controller.pending_discovery)
                self.assertFalse(any(call[3] == "StartDiscovery" for call in self.bus.calls))
                if cancel:
                    self.controller.cancel("screen:1")
                self.controller.active = None
                self.controller.refresh()
                self.controller.pump_discovery()
                if not cancel:
                    self.assertTrue(started.wait(1))
                self.assertEqual(sum(call[3] == "StartDiscovery" for call in self.bus.calls), 0 if cancel else 1)

    def test_pair_dispatches_while_discovery_start_reply_is_pending_and_late_reply_stays_moot(self):
        callbacks = []
        original = self.bus.call
        def start(*args):
            if args[3] == "StartDiscovery":
                callbacks.append(args[-2])
            else:
                original(*args)
        with patch.object(self.bus, "call", side_effect=start):
            self.operation("scan", self.adapter)
            self.assertFalse(self.events[-1]["busy"])
            self.controller.submit(dict(action="pair", target=self.device, value=None,
                                        lease="screen:1", requestId=2))
            self.assertEqual(work_until_settled(self.controller), "")
            self.assertTrue(any(call[3] == "Pair" for call in self.bus.calls))
            callbacks[0](self.bus, (Result(()), None), None)
        self.assertEqual(self.events[-1]["requestId"], 2)
        self.assertEqual(self.events[-1]["code"], "")
        self.assertFalse(self.events[-1]["discovering"])

    def test_discovery_failure_keeps_its_code_but_never_relabels_a_newer_write(self):
        for newer in (False, True):
            with self.subTest(newer=newer):
                self.setUp()
                callbacks = []
                with patch.object(self.bus, "call", side_effect=lambda *args: callbacks.append(args[-2])):
                    self.operation("scan", self.adapter)
                if newer:
                    self.controller.submit(dict(action="trust", target=self.device, value=True,
                                                lease="screen:1", requestId=2))
                error = wireless.Gio.DBusError.new_for_dbus_error(wireless.BLUEZ + ".Error.NotReady", "private")
                with contextlib.redirect_stderr(io.StringIO()) as output:
                    callbacks[0](self.bus, (None, error), None)
                self.assertEqual(self.events[-1]["code"], "" if newer else "NotReady")
                self.assertEqual(self.events[-1]["busy"], newer)
                self.assertNotIn("private", output.getvalue())
                self.assertEqual(self.controller.discovery, "")
                self.controller.stop_discovery()
                self.assertFalse(any(call[3] == "StopDiscovery" for call in self.bus.calls))

    def test_failed_discovery_completion_after_reentry_belongs_to_renewed_request(self):
        callbacks = []
        with patch.object(self.bus, "call", side_effect=lambda *args: callbacks.append(args[-2])):
            self.operation("scan", self.adapter)
            self.controller.cancel("screen:1")
            self.controller.submit(dict(action="scan", target=self.adapter, value=None,
                                        lease="screen:1", requestId=2))
        self.assertEqual(len(callbacks), 1)
        error = wireless.Gio.DBusError.new_for_dbus_error(wireless.BLUEZ + ".Error.NotReady", "private")
        with contextlib.redirect_stderr(io.StringIO()):
            callbacks[0](self.bus, (None, error), None)
        self.assertEqual(self.events[-1]["requestId"], 2)
        self.assertEqual(self.events[-1]["code"], "NotReady")
        self.assertFalse(self.events[-1]["discovering"])
        self.assertTrue(self.events[-1]["ready"])

    def test_ambiguous_discovery_start_keeps_cleanup_reference_without_invalidating_reader(self):
        callbacks = []
        with patch.object(self.bus, "call", side_effect=lambda *args: callbacks.append(args[-2])):
            self.operation("scan", self.adapter)
        with contextlib.redirect_stderr(io.StringIO()):
            callbacks[0](self.bus, (None, TimeoutError("private")), None)
        self.assertTrue(self.controller.discovery)
        def failed_stop(path, interface, method, args):
            if method == "StopDiscovery":
                raise wireless.Gio.DBusError.new_for_dbus_error(wireless.BLUEZ + ".Error.Failed", "private")
        self.bus.hook = failed_stop
        work_until_settled(self.controller)
        self.assertTrue(self.events[-1]["ready"])

    def test_foreign_discovery_reads_running_without_owning_its_reference(self):
        self.bus.objects[self.adapter][wireless.ADAPTER]["Discovering"] = True
        self.controller.refresh()
        self.controller.publish()
        self.assertTrue(self.events[-1]["snapshot"]["adapters"][0]["scanning"])
        self.assertFalse(self.events[-1]["discovering"])
        self.controller.cancel("screen:1")
        self.controller.stop_discovery()
        self.assertFalse(any(call[3] == "StopDiscovery" for call in self.bus.calls))

    def test_unsolicited_authorization_rejected(self):
        self.operation()
        self.controller.registered = True
        self.assertIsNotNone(self.agent("RequestAuthorization").error)

    def test_expected_agent_release_during_cleanup_is_not_warning(self):
        self.controller.unregistering = True
        invocation, output = Invocation(), io.StringIO()
        with contextlib.redirect_stderr(output):
            self.controller.agent_call(
                None,
                self.bus.owner,
                self.controller.agent_path,
                "",
                "Release",
                GLib.Variant("()", ()),
                invocation,
            )
        self.assertEqual((), invocation.value)
        self.assertEqual("", self.controller.error)
        self.assertEqual("", output.getvalue())

    def test_unexpected_agent_release_publishes_agent_unavailable(self):
        self.controller.unregistering = False
        self.controller.agent_call(None, self.bus.owner, self.controller.agent_path,
                                   "", "Release", GLib.Variant("()", ()), Invocation())
        self.assertEqual(self.events[-1]["code"], "AgentUnavailable")
        self.assertEqual(self.events[-1]["error"], wireless.ERROR_MESSAGES["NoAgent"])

    def test_cancel_completed_pair_never_disconnects(self):
        op = self.operation()
        self.bus.objects[self.device][wireless.DEVICE]["Paired"] = True
        self.controller.cancel_remote(op)
        self.assertFalse(
            any(call[3] in ("Disconnect", "CancelPairing") for call in self.bus.calls)
        )

    def test_cancel_before_dispatch_does_not_cancel_another_clients_pair(self):
        op = self.operation()
        self.controller.cancel("screen:1")
        self.controller.run_action(op)
        self.controller.cancel_remote(op)
        self.assertFalse(self.bus.closed)
        self.assertFalse(
            any(
                call[3] in ("Pair", "CancelPairing", "Disconnect")
                for call in self.bus.calls
            )
        )

    def test_cancel_dispatched_pair_closes_only_pairing_connection(self):
        op = self.operation()
        self.controller.register_agent()
        op["dispatched"] = True
        connection = self.controller.pairing_bus
        self.controller.cancel_remote(op)
        self.assertTrue(connection.closed)
        self.assertFalse(self.bus.closed)
        self.assertFalse(self.controller.retired)
        self.assertTrue(self.controller.ready)
        self.assertFalse(
            any(call[3] in ("CancelPairing", "Disconnect") for call in self.bus.calls)
        )

    def test_ambiguous_registration_is_unregistered_before_next_operation(self):
        def fail_registration(path, interface, method, args):
            if method == "RegisterAgent":
                raise TimeoutError("Registration reply lost")

        self.bus.hook = fail_registration
        with self.assertRaises(wireless.ControllerError) as raised:
            self.controller.run_action(self.operation())
        self.assertEqual(raised.exception.code, "AgentUnavailable")
        self.assertTrue(self.controller.registered)
        self.controller.unregister_agent()
        self.assertIn("UnregisterAgent", [call[3] for call in self.bus.calls])
        self.assertFalse(self.controller.registered)
        self.assertEqual("", self.controller.agent_path)

    def test_failed_bluetooth_unregister_closes_pairing_connection_only(self):
        self.controller.register_agent()
        connection = self.controller.pairing_bus

        def fail_unregister(path, interface, method, args):
            if method == "UnregisterAgent":
                raise TimeoutError("Unregister reply lost")

        self.bus.hook = fail_unregister
        with self.assertRaises(TimeoutError):
            self.controller.unregister_agent()
        self.assertTrue(connection.closed)
        self.assertFalse(self.bus.closed)
        self.assertFalse(self.controller.stop.is_set())
        self.assertTrue(self.controller.ready)

    def test_old_agent_registration_path_is_rejected(self):
        self.operation()["dispatched"] = True
        self.controller.register_agent()
        invocation = Invocation()
        with contextlib.redirect_stderr(io.StringIO()):
            self.controller.agent_call(
                None,
                self.bus.owner,
                wireless.AGENT_PATH + "/old",
                "",
                "RequestConfirmation",
                GLib.Variant("(ou)", (self.device, 123456)),
                invocation,
            )
        self.assertIsNotNone(invocation.error)
        self.assertIsNone(self.controller.prompt)

    def test_agent_prompt_completes_while_pair_worker_waits(self):
        op = self.operation()
        prompt_ready = threading.Event()
        failures = []

        def pair_prompt(path, interface, method, args):
            if method != "Pair":
                return
            invocation = self.agent()
            prompt_ready.set()
            if not invocation.done.wait(2):
                raise TimeoutError("Agent response")
            if invocation.error:
                raise RuntimeError("Pair rejected")

        self.bus.hook = pair_prompt

        def run():
            try:
                self.controller.run_action(op)
            except Exception as error:  # noqa: BLE001 - assert worker failures on the test thread
                failures.append(error)
            finally:
                self.controller.unregister_agent()

        worker = threading.Thread(target=run)
        worker.start()
        try:
            self.assertTrue(prompt_ready.wait(2))
            prompt = self.controller.prompt
            self.controller.response(
                {
                    "lease": "screen:1",
                    "requestId": 1,
                    "promptId": prompt["id"],
                    "value": True,
                }
            )
        finally:
            worker.join(3)
        self.assertFalse(worker.is_alive())
        self.assertEqual([], failures)
        self.assertTrue(self.controller.snapshot["entries"][0]["saved"])
        self.assertIsNone(self.controller.prompt)

    def test_passkey_validation_and_no_credentials_in_emitted_events(self):
        self.operation()
        self.controller.registered = True
        invocation = self.agent("RequestPinCode")
        prompt = self.controller.prompt
        credential = "synthetic-pin"
        self.controller.response(
            {
                "lease": "screen:1",
                "requestId": 1,
                "promptId": prompt["id"],
                "value": credential,
            }
        )
        self.assertEqual((credential,), invocation.value)
        self.assertNotIn(credential, json.dumps(self.events))


class WifiTests(unittest.TestCase):
    def test_station_phase_and_network_are_readings_not_connected_claims(self):
        for state in ("disconnected", "connecting", "connected", "disconnecting", "roaming", None, "private"):
            with self.subTest(state=state):
                self.bus.objects[self.station][wireless.STATION].update(
                    State=state, ConnectedNetwork=self.network)
                self.controller.refresh()
                adapter = self.controller.snapshot["adapters"][0]
                self.assertEqual(adapter["state"], None if state == "private" else state)
                self.assertEqual(adapter["connected"], state in ("connected", "roaming"))
                self.assertEqual(adapter["network"], self.network if state in ("connecting", "connected", "roaming") else None)
                self.assertEqual(self.controller.snapshot["entries"][0]["connected"], adapter["connected"])

    def test_new_choice_rejects_prompt_and_dispatches_without_station_disconnect(self):
        other = self.station + "/other"
        self.bus.objects[other] = {wireless.NETWORK: dict(
            Device=self.station, Name="Other", Type="open")}
        first_prompt, finished = threading.Event(), threading.Event()
        competitor_done = threading.Event()
        competitors = []
        invocations = []
        emit = self.controller.emit
        def record(value):
            emit(value)
            if value["requestId"] == 1 and not value["busy"]:
                def compete():
                    self.controller.submit(dict(action="power", target=self.station,
                                                requestId=3, lease="other", value=False))
                    competitor_done.set()
                competitor = threading.Thread(target=compete)
                competitors.append(competitor)
                competitor.start()
            if value["requestId"] == 2 and not value["busy"]:
                finished.set()
                self.controller.stop.set()
        self.controller.emit = record
        def join(path, interface, method, args):
            if method != "Connect":
                return
            if path == self.network:
                invocations.append(self.manual_prompt())
                first_prompt.set()
                deadline = time.monotonic() + 3
                while not self.controller.cancellable.is_cancelled() and time.monotonic() < deadline:
                    time.sleep(.005)
                raise RuntimeError("cancelled private call")
            self.bus.objects[self.station][wireless.STATION].update(
                State="connected", ConnectedNetwork=other)
            competitor_done.wait(1)
        self.bus.hook = join
        self.controller.submit(dict(action="connect", target=self.network, requestId=1, lease="screen:manual"))
        worker = threading.Thread(target=self.controller.work)
        worker.start()
        try:
            self.assertTrue(first_prompt.wait(1))
            self.controller.submit(dict(action="connect", target=other, requestId=2, lease="screen:manual"))
            self.assertIsNotNone(invocations[0].error)
            self.assertTrue(finished.wait(2))
            worker.join(2)
            moot = [value for value in self.events if value["requestId"] == 1 and not value["busy"]]
            self.assertEqual(moot[-1]["code"], "Superseded")
            self.assertEqual(moot[-1]["error"], "")
            self.assertEqual([call[1] for call in self.bus.calls if call[3] == "Connect"], [self.network, other])
            self.assertFalse(any(call[3] == "Disconnect" for call in self.bus.calls))
            self.assertEqual(self.events[-1]["code"], "")
            self.assertEqual(self.controller.request_id, 2)
            self.assertFalse(any(call[3] == "Set" for call in self.bus.calls))
        finally:
            self.controller.shutdown()
            worker.join(4)
            for competitor in competitors:
                competitor.join(2)
            self.assertFalse(worker.is_alive())

    def test_new_choice_requires_same_lease_and_scan_never_preempts(self):
        self.controller.submit(dict(action="connect", target=self.network, requestId=1, lease="screen:1"))
        first = self.controller.active
        for action, lease in (("connect", "other"), ("scan", "screen:1"), ("power", "screen:1")):
            self.controller.submit(dict(action=action, target=self.station, requestId=2, lease=lease))
            self.assertIs(self.controller.active, first)
            self.assertIsNone(self.controller.successor)
            self.assertFalse(first.get("cancelled"))

    def test_close_drops_successor_and_cancelled_join_allows_ordinary_power_off(self):
        self.controller.submit(dict(action="connect", target=self.network, requestId=1, lease="screen:1"))
        self.controller.submit(dict(action="connect", target=self.network, requestId=2, lease="screen:1"))
        self.assertIsNotNone(self.controller.successor)
        self.controller.cancel("screen:1")
        self.assertTrue(self.controller.successor["cancelled"])
        work_until_settled(self.controller)
        self.assertIsNone(self.controller.successor)
        self.assertEqual(self.events[-1]["requestId"], 2)
        self.assertEqual(self.events[-1]["code"], "Cancelled")
        self.assertFalse(self.events[-1]["busy"])
        self.controller.stop.clear()
        self.controller.submit(dict(action="connect", target=self.network, requestId=2, lease="screen:1"))
        self.assertIsNone(self.controller.active)
        self.controller.submit(dict(action="power", target=self.station, value=False, requestId=3, lease="screen:1"))
        work_until_settled(self.controller)
        self.assertFalse(self.controller.snapshot["adapters"][0]["powered"])
        self.assertEqual(sum(call[3] == "Set" for call in self.bus.calls), 1)
        self.assertFalse(any(call[3] == "Disconnect" for call in self.bus.calls))

    def test_scan_holds_no_write_slot_and_connect_dispatches_during_it(self):
        scan_started, release_scan, connect_started = (threading.Event() for _ in range(3))
        def hold(path, interface, method, args):
            if method == "Scan":
                scan_started.set()
                release_scan.wait(3)
            elif method == "Connect":
                connect_started.set()
                self.bus.objects[self.station][wireless.STATION].update(
                    State="connected", ConnectedNetwork=self.network)
        self.bus.hook = hold
        try:
            self.controller.submit(dict(action="scan", target=self.station, requestId=1, lease="screen:1"))
            self.assertTrue(scan_started.wait(1))
            self.assertIsNone(self.controller.active)
            self.assertEqual(self.controller.tasks.qsize(), 0)
            self.assertFalse(self.events[-1]["busy"])
            self.controller.submit(dict(action="connect", target=self.network, requestId=2, lease="screen:1"))
            work_until_settled(self.controller)
            self.assertTrue(connect_started.is_set())
            self.assertFalse(release_scan.is_set())
        finally:
            release_scan.set()

    def test_scan_already_running_succeeds_without_dispatch(self):
        self.bus.objects[self.station][wireless.STATION]["Scanning"] = True
        self.controller.refresh()
        self.controller.submit(dict(action="scan", target=self.station, requestId=1, lease="screen:1"))
        self.assertFalse(any(call[3] == "Scan" for call in self.bus.calls))
        self.assertFalse(self.events[-1]["busy"])
        self.assertEqual(self.events[-1]["code"], "")
        self.assertTrue(self.events[-1]["snapshot"]["adapters"][0]["scanning"])

    def test_scan_reply_reports_only_correlated_failure_code(self):
        completed = threading.Event()
        def failed_scan(path, interface, method, args):
            if method == "Scan":
                raise wireless.Gio.DBusError.new_for_dbus_error("net.connman.iwd.PermissionDenied", "private")
        self.bus.hook = failed_scan
        emit = self.controller.emit
        def record(value):
            emit(value)
            if value["code"] == "PermissionDenied":
                completed.set()
        self.controller.emit = record
        with contextlib.redirect_stderr(io.StringIO()) as diagnostics:
            self.controller.submit(dict(action="scan", target=self.station, requestId=1, lease="screen:1"))
            self.assertTrue(completed.wait(1))
        event = next(item for item in self.events if item["code"] == "PermissionDenied")
        self.assertEqual(event["requestId"], 1)
        self.assertEqual(event["error"], "")
        self.assertFalse(event["busy"])
        self.assertEqual(json.loads(diagnostics.getvalue())["code"], "PermissionDenied")

    def test_fast_scan_completion_requires_method_success_and_subsequent_fresh_inventory(self):
        with patch.object(self.bus, "call") as call:
            self.controller.submit(dict(action="scan", target=self.station, requestId=1, lease="screen:1"))
            callback = call.call_args.args[-2]
        self.assertFalse(self.events[-1]["busy"])
        self.assertEqual(self.events[-1]["requestId"], 1)
        self.assertNotIn("scanCompleted", self.events[-1]["snapshot"])
        self.controller.refresh()
        self.assertNotIn("scanCompleted", self.controller.snapshot)
        callback(self.bus, (Result(()), None), None)
        self.assertNotIn("scanCompleted", self.controller.snapshot)
        self.controller.refresh()
        expected = dict(lease="screen:1", requestId=1, target=self.station)
        self.assertEqual(self.controller.snapshot["scanCompleted"], expected)
        self.assertFalse(self.controller.snapshot["adapters"][0]["scanning"])
        self.controller.publish()
        self.assertEqual(self.events[-1]["snapshot"]["scanCompleted"], expected)
        self.controller.refresh()
        self.assertEqual(self.controller.snapshot["scanCompleted"], expected)
        self.assertIsNone(self.controller.active)
        self.assertEqual(self.controller.tasks.qsize(), 0)

    def test_scan_completion_during_inventory_read_waits_for_the_next_refresh(self):
        del self.bus.objects[self.network]
        self.controller.refresh()
        with patch.object(self.bus, "call") as call:
            self.controller.submit(dict(action="scan", target=self.station, requestId=1, lease="screen:1"))
            callback = call.call_args.args[-2]
        pending = self.controller.scan_result
        original = self.bus.call_sync

        def complete_during_read(*args):
            result = original(*args)
            if args[3] == "GetManagedObjects":
                result = Result(copy.deepcopy(result.value))
                callback(self.bus, (Result(()), None), None)
                self.bus.objects[self.network] = {wireless.NETWORK: dict(
                    Name="After completion", Type="open", Device=self.station)}
            return result

        with patch.object(self.bus, "call_sync", side_effect=complete_during_read):
            self.controller.refresh()
        self.assertFalse(pending["complete"], "The captured record must remain immutable")
        self.assertIsNot(self.controller.scan_result, pending)
        self.assertTrue(self.controller.scan_result["complete"])
        self.assertEqual(self.controller.snapshot["entries"], [])
        self.assertNotIn("scanCompleted", self.controller.snapshot)
        self.controller.refresh()
        self.assertEqual(self.controller.snapshot["scanCompleted"],
                         dict(lease="screen:1", requestId=1, target=self.station))
        self.assertEqual([entry["name"] for entry in self.controller.snapshot["entries"]],
                         ["After completion"])

    def test_scan_completion_waits_for_scanning_to_end_after_method_reply(self):
        with patch.object(self.bus, "call") as call:
            self.controller.submit(dict(action="scan", target=self.station, requestId=1, lease="screen:1"))
            callback = call.call_args.args[-2]
        self.bus.objects[self.station][wireless.STATION]["Scanning"] = True
        callback(self.bus, (Result(()), None), None)
        self.controller.refresh()
        self.assertNotIn("scanCompleted", self.controller.snapshot)
        self.bus.objects[self.station][wireless.STATION]["Scanning"] = False
        self.controller.refresh()
        self.assertEqual(self.controller.snapshot["scanCompleted"],
                         dict(lease="screen:1", requestId=1, target=self.station))

    def test_obsolete_scan_callback_cannot_complete_new_lease_target_or_request(self):
        other = "/other-station"
        self.bus.objects[other] = {
            wireless.IWD + ".Device": {"Name": "wlan1", "Powered": True},
            wireless.STATION: {"State": "disconnected"},
        }
        self.controller.refresh()
        with patch.object(self.bus, "call") as call:
            self.controller.submit(dict(action="scan", target=self.station, requestId=1, lease="screen:1"))
            old_callback = call.call_args.args[-2]
            self.controller.submit(dict(action="scan", target=other, requestId=2, lease="screen:2"))
            new_callback = call.call_args.args[-2]
        old_callback(self.bus, (Result(()), None), None)
        self.controller.refresh()
        self.assertNotIn("scanCompleted", self.controller.snapshot)
        new_callback(self.bus, (Result(()), None), None)
        self.controller.refresh()
        expected = dict(lease="screen:2", requestId=2, target=other)
        self.assertEqual(self.controller.snapshot["scanCompleted"], expected)
        old_callback(self.bus, (Result(()), None), None)
        self.controller.refresh()
        self.assertEqual(self.controller.snapshot["scanCompleted"], expected)

    def test_new_daemon_rejects_old_scan_callback(self):
        with patch.object(self.bus, "call") as call:
            self.controller.submit(dict(action="scan", target=self.station, requestId=1, lease="screen:1"))
            callback = call.call_args.args[-2]
        self.bus.owner = ":1.9"
        self.controller.refresh()
        callback(self.bus, (Result(()), None), None)
        self.controller.refresh()
        self.assertNotIn("scanCompleted", self.controller.snapshot)
        self.assertTrue(self.controller.ready)

    def test_new_daemon_drops_previously_completed_scan_marker(self):
        with patch.object(self.bus, "call") as call:
            self.controller.submit(dict(action="scan", target=self.station, requestId=1, lease="screen:1"))
            callback = call.call_args.args[-2]
        callback(self.bus, (Result(()), None), None)
        self.controller.refresh()
        self.assertIn("scanCompleted", self.controller.snapshot)
        self.bus.owner = ":1.9"
        self.controller.refresh()
        self.assertNotIn("scanCompleted", self.controller.snapshot)

    def test_inprogress_scan_reply_can_complete_without_observed_true_phase(self):
        with patch.object(self.bus, "call") as call:
            self.controller.submit(dict(action="scan", target=self.station, requestId=1, lease="screen:1"))
            callback = call.call_args.args[-2]
        error = wireless.Gio.DBusError.new_for_dbus_error("net.connman.iwd.InProgress", "private")
        callback(self.bus, (None, error), None)
        self.controller.refresh()
        self.assertEqual(self.controller.snapshot["scanCompleted"],
                         dict(lease="screen:1", requestId=1, target=self.station))
        self.assertEqual(self.controller.code, "")

    def test_failed_scan_never_publishes_successful_empty_completion(self):
        with patch.object(self.bus, "call") as call:
            self.controller.submit(dict(action="scan", target=self.station, requestId=1, lease="screen:1"))
            callback = call.call_args.args[-2]
        error = wireless.Gio.DBusError.new_for_dbus_error("net.connman.iwd.PermissionDenied", "private")
        with contextlib.redirect_stderr(io.StringIO()):
            callback(self.bus, (None, error), None)
        self.controller.refresh()
        self.assertNotIn("scanCompleted", self.controller.snapshot)
        self.assertEqual(self.controller.code, "PermissionDenied")

    def test_scan_completion_does_not_overwrite_a_concurrent_write_outcome(self):
        with patch.object(self.bus, "call") as call:
            self.controller.submit(dict(action="scan", target=self.station, requestId=1, lease="screen:1"))
            callback = call.call_args.args[-2]
        self.controller.submit(dict(action="connect", target=self.network, requestId=2, lease="screen:1"))
        active = self.controller.active
        self.controller.code = "NotFound"
        callback(self.bus, (Result(()), None), None)
        self.controller.refresh()
        self.assertIs(self.controller.active, active)
        self.assertEqual(self.controller.request_id, 2)
        self.assertEqual(self.controller.code, "NotFound")
        self.assertEqual(self.controller.snapshot["scanCompleted"],
                         dict(lease="screen:1", requestId=1, target=self.station))

    def test_long_connect_publishes_readings_each_second_and_after_every_refresh(self):
        release, started = threading.Event(), threading.Event()
        def connect(path, interface, method, args):
            if method == "Connect":
                started.set()
                release.wait(5)
                self.bus.objects[self.station][wireless.STATION].update(
                    State="connected", ConnectedNetwork=self.network)
        self.bus.hook = connect
        self.controller.submit(dict(action="connect", target=self.network, requestId=1, lease="screen:1"))
        publications = []
        emit = self.controller.emit
        self.controller.emit = lambda value: (publications.append(time.monotonic()), emit(value))
        worker = threading.Thread(target=lambda: work_until_settled(self.controller))
        worker.start()
        try:
            self.assertTrue(started.wait(1))
            for tick in range(3):
                self.bus.objects[self.station][wireless.IWD + ".Device"]["Name"] = str(tick)
                time.sleep(1)
                self.assertEqual(self.events[-1]["snapshot"]["adapters"][0]["name"], str(tick))
                self.assertLess(time.monotonic() - publications[-1], 1)
            release.set()
            worker.join(2)
            self.assertFalse(worker.is_alive())
            self.assertTrue(self.events[-1]["snapshot"]["entries"][0]["connected"])
            self.assertGreaterEqual(len(publications), 10)
        finally:
            release.set()
            self.controller.stop.set()
            worker.join(3)

    def test_manual_authentication_expiry_publishes_deadline_and_keeps_terminal_cause(self):
        op = self.manual_operation()
        self.controller.resolve_manual_target(op)
        self.controller.register_agent()
        op["dispatched"] = True
        invocation = self.manual_prompt()
        response = self.manual_response(self.controller.prompt)
        op["authDeadline"] = 0
        with contextlib.redirect_stderr(io.StringIO()):
            self.controller.response(response)
        self.assertIsNotNone(invocation.error)
        self.assertEqual(self.events[-1]["code"], "Deadline")
        with patch.object(self.controller, "run_action", side_effect=RuntimeError("private")):
            work_until_settled(self.controller)
        self.assertEqual(self.events[-1]["code"], "Deadline")
        self.assertFalse(self.events[-1]["passphraseSent"])

    def setUp(self):
        self.station, self.network = "/station", "/station/network"
        self.bus = FakeBus(
            {
                self.station: {
                    wireless.IWD + ".Device": {"Name": "wlan0", "Powered": True},
                    wireless.STATION: {"State": "disconnected"},
                },
                self.network: {
                    wireless.NETWORK: {
                        "Name": "Test network",
                        "Type": "psk",
                        "Device": self.station,
                    }
                },
            }
        )
        self.events = []
        self.controller = wireless.Controller(
            "wifi", self.bus, lambda value: self.events.append(copy.deepcopy(value))
        )
        self.controller.refresh()

    def test_failed_wifi_connect_keeps_readiness(self):
        def fail_connect(path, interface, method, args):
            if method == "Connect":
                raise RuntimeError("private connection failure")

        self.bus.hook = fail_connect
        self.controller.submit(
            {
                "action": "connect",
                "target": self.network,
                "requestId": 1,
                "lease": "screen:1",
            }
        )
        work_until_settled(self.controller)
        self.assertTrue(self.controller.ready)
        self.assertTrue(self.events[-1]["ready"])
        self.assertTrue(self.events[-1]["error"])
        self.assertFalse(self.events[-1]["busy"])
        self.assertFalse(self.controller.retired)
        self.assertFalse(any(call[3] == "Disconnect" for call in self.bus.calls))

    def test_cancelled_wifi_connect_keeps_readiness(self):
        def cancel_connect(path, interface, method, args):
            if method == "Connect":
                self.controller.cancel("screen:1")
                raise RuntimeError("cancelled call")

        self.bus.hook = cancel_connect
        self.controller.submit(
            {
                "action": "connect",
                "target": self.network,
                "requestId": 1,
                "lease": "screen:1",
            }
        )
        diagnostics = work_until_settled(self.controller)
        self.assertTrue(self.controller.ready)
        self.assertTrue(self.events[-1]["ready"])
        self.assertEqual("", self.events[-1]["error"])
        self.assertEqual("Cancelled", self.events[-1]["code"])
        self.assertFalse(self.events[-1]["busy"])
        self.assertEqual(diagnostics, "")
        self.assertFalse(any(call[3] == "Disconnect" for call in self.bus.calls))

    def manual_operation(self, ssid="Test network", security="psk"):
        self.controller.submit(
            {
                "action": "connect-hidden",
                "target": self.station,
                "value": {"ssid": ssid, "security": security},
                "lease": "screen:manual",
                "requestId": 1,
            }
        )
        return self.controller.active

    def manual_prompt(self, target=None, path=None):
        invocation = Invocation()
        with contextlib.redirect_stderr(io.StringIO()):
            self.controller.agent_call(
                None,
                self.bus.owner,
                self.controller.agent_path if path is None else path,
                "",
                "RequestPassphrase",
                GLib.Variant("(o)", (target or self.network,)),
                invocation,
            )
        return invocation

    def manual_response(self, prompt, **changes):
        return {
            "lease": "screen:manual",
            "requestId": 1,
            "promptId": prompt["id"],
            "value": "synthetic-password",
            **changes,
        }

    def auto_operation(self):
        op = self.manual_operation(security="auto")
        op["value"]["allowUnsecured"] = True
        return op

    def hide_fixture_network(self):
        self.bus.objects.pop(self.network)
        self.controller.refresh()

    def reveal_fixture_network(self, security="psk", device=None, name="Test network"):
        self.bus.objects[self.network] = {
            wireless.NETWORK: {
                "Name": name,
                "Type": security,
                "Device": device or self.station,
            }
        }

    def test_auto_requires_literal_consent_and_rejects_extra_fields_before_writes(self):
        for consent in (None, False, 1, "true", [], {}):
            value = {
                "ssid": "Test network",
                "security": "auto",
                "allowUnsecured": consent,
            }
            with self.subTest(consent=consent), self.assertRaises(ValueError):
                self.controller.run_action(
                    {
                        "action": "connect-hidden",
                        "target": self.station,
                        "value": value,
                        "lease": "screen",
                    }
                )
        for value in (
            {"ssid": "Test network", "security": "auto"},
            {
                "ssid": "Test network",
                "security": "auto",
                "allowUnsecured": True,
                "password": "synthetic",
            },
            {"ssid": "Test network", "security": "psk", "allowUnsecured": True},
        ):
            with self.assertRaises(ValueError):
                wireless.manual_network(value)
        self.assertFalse(
            any(
                call[3] in ("RegisterAgent", "Connect", "ConnectHiddenNetwork")
                for call in self.bus.calls
            )
        )

    def test_auto_unseen_personal_uses_station_api_and_fresh_pinned_agent_identity(
        self,
    ):
        self.hide_fixture_network()
        op = self.auto_operation()

        def hidden(path, interface, method, args):
            if method != "ConnectHiddenNetwork":
                return
            self.assertEqual(
                (path, interface, args),
                (self.station, wireless.STATION, ("Test network",)),
            )
            self.assertNotIn(self.network, self.controller.objects)
            self.reveal_fixture_network()
            invocation = self.manual_prompt()
            self.assertIsNone(invocation.error)
            self.assertEqual(op["networkTarget"], self.network)
            self.controller.response(self.manual_response(self.controller.prompt))
            self.assertEqual(invocation.value, ("synthetic-password",))
            self.bus.objects[self.station][wireless.STATION].update(
                State="connected", ConnectedNetwork=self.network
            )

        self.bus.hook = hidden
        self.controller.run_action(op)
        self.controller.unregister_agent()
        self.assertTrue(self.controller.confirmed(op))
        writes = [
            call
            for call in self.bus.calls
            if call[3] in ("Connect", "ConnectHiddenNetwork", "Scan")
        ]
        self.assertEqual(len(writes), 1)
        self.assertEqual(writes[0][0], ":1.8")
        self.assertEqual(writes[0][5], wireless.OP_MS)
        self.assertTrue(
            all(call[0] == ":1.8" for call in self.bus.calls if call[3] == "GetAll")
        )
        self.assertNotIn("synthetic-password", json.dumps(self.events))
        self.assertIsNone(self.controller.prompt)

    def test_auto_open_connects_without_prompt_but_only_completed_station_confirms(
        self,
    ):
        self.hide_fixture_network()
        op = self.auto_operation()

        def hidden(path, interface, method, args):
            if method == "ConnectHiddenNetwork":
                self.reveal_fixture_network("open")
                station = self.bus.objects[self.station][wireless.STATION]
                station.update(State="connecting", ConnectedNetwork=self.network)
                self.controller.refresh()
                self.assertFalse(self.controller.confirmed(op))
                station["State"] = "connected"

        self.bus.hook = hidden
        self.controller.run_action(op)
        self.controller.unregister_agent()
        self.assertTrue(self.controller.confirmed(op))
        self.assertFalse(any(event["prompt"] for event in self.events))
        self.assertEqual(
            sum(call[3] == "ConnectHiddenNetwork" for call in self.bus.calls), 1
        )

    def test_auto_agent_rejects_wrong_ssid_adapter_security_and_enterprise_method(self):
        self.hide_fixture_network()
        op = self.auto_operation()
        self.controller.resolve_manual_target(op)
        self.controller.register_agent()
        op["dispatched"] = True
        for changes in (
            {"name": "other"},
            {"device": "/peer"},
            {"security": "open"},
            {"security": "8021x"},
        ):
            self.reveal_fixture_network(**changes)
            self.assertIsNotNone(self.manual_prompt().error)
            self.assertNotIn("networkTarget", op)
        self.reveal_fixture_network()
        invocation = Invocation()
        with contextlib.redirect_stderr(io.StringIO()):
            self.controller.agent_call(
                None,
                self.bus.owner,
                self.controller.agent_path,
                "",
                "RequestPrivateKeyPassphrase",
                GLib.Variant("(o)", (self.network,)),
                invocation,
            )
        self.assertIsNotNone(invocation.error)
        self.assertNotIn("networkTarget", op)
        self.controller.unregister_agent()

    def test_auto_bound_prompt_rejects_owner_change_and_radio_off_before_response(self):
        self.hide_fixture_network()
        op = self.auto_operation()
        self.controller.resolve_manual_target(op)
        self.controller.register_agent()
        op["dispatched"] = True
        self.reveal_fixture_network()
        for change in ("owner", "power", "deadline"):
            invocation = self.manual_prompt()
            prompt = self.controller.prompt
            if change == "owner":
                self.bus.owner = ":1.99"
            elif change == "power":
                self.bus.objects[self.station][wireless.IWD + ".Device"]["Powered"] = (
                    False
                )
            else:
                op["authDeadline"] = 0
            with contextlib.redirect_stderr(io.StringIO()):
                self.controller.response(self.manual_response(prompt))
            self.assertIsNotNone(invocation.error)
            self.assertIsNone(invocation.value)
            self.bus.owner = ":1.8"
            self.bus.objects[self.station][wireless.IWD + ".Device"]["Powered"] = True
        self.controller.unregister_agent()

    def test_auto_late_prompt_after_lease_cancel_is_rejected(self):
        self.hide_fixture_network()
        op = self.auto_operation()
        self.controller.resolve_manual_target(op)
        self.controller.register_agent()
        op["dispatched"] = True
        self.reveal_fixture_network()
        self.controller.cancel("screen:manual")
        self.assertIsNotNone(self.manual_prompt().error)
        self.assertIsNone(self.controller.prompt)
        self.assertNotIn("networkTarget", op)
        self.controller.unregister_agent()

    def test_auto_known_undiscovered_and_ambiguous_observed_fail_before_dispatch(self):
        self.hide_fixture_network()
        self.bus.objects["/known"] = {
            wireless.KNOWN: {"Name": "Test network", "Type": "psk", "Hidden": True}
        }
        op = self.auto_operation()
        with self.assertRaisesRegex(ValueError, "Known hidden network undiscovered"):
            self.controller.run_action(op)
        self.assertEqual(
            self.controller.error, wireless.ERROR_MESSAGES["AlreadyProvisioned"]
        )
        self.bus.objects.pop("/known")
        self.reveal_fixture_network()
        self.bus.objects["/open"] = {
            wireless.NETWORK: {
                "Name": "Test network",
                "Type": "open",
                "Device": self.station,
            }
        }
        with self.assertRaises(ValueError):
            self.controller.run_action(op)
        self.assertEqual(
            self.controller.error, wireless.ERROR_MESSAGES["ServiceSetOverlap"]
        )
        self.assertFalse(
            any(
                call[3] in ("Connect", "ConnectHiddenNetwork", "RegisterAgent")
                for call in self.bus.calls
            )
        )

    def test_auto_discovered_saved_personal_connects_exact_network_without_enrollment(
        self,
    ):
        self.bus.objects[self.network][wireless.NETWORK]["KnownNetwork"] = "/known"
        op = self.auto_operation()

        def connect(path, interface, method, args):
            if method == "Connect":
                self.bus.objects[self.station][wireless.STATION].update(
                    State="connected", ConnectedNetwork=path
                )

        self.bus.hook = connect
        self.controller.run_action(op)
        self.controller.unregister_agent()
        self.assertTrue(self.controller.confirmed(op))
        self.assertEqual(sum(call[3] == "Connect" for call in self.bus.calls), 1)
        self.assertFalse(
            any(call[3] == "ConnectHiddenNetwork" for call in self.bus.calls)
        )

    def test_auto_method_error_has_actionable_message_without_fallback_or_duplicate_write(
        self,
    ):
        self.hide_fixture_network()
        op = self.auto_operation()

        def fail(path, interface, method, args):
            if method == "ConnectHiddenNetwork":
                raise RuntimeError("private daemon payload")

        self.bus.hook = fail
        with patch.object(wireless, "error_code", return_value="AlreadyProvisioned"):
            with self.assertRaises(RuntimeError):
                self.controller.run_action(op)
        self.controller.cancel_remote(op)
        self.controller.unregister_agent()
        self.assertEqual(
            self.controller.error, wireless.ERROR_MESSAGES["AlreadyProvisioned"]
        )
        self.assertEqual(
            sum(call[3] == "ConnectHiddenNetwork" for call in self.bus.calls), 1
        )
        self.assertFalse(
            any(call[3] in ("Connect", "Scan", "Disconnect") for call in self.bus.calls)
        )

    def test_auto_method_admission_without_completed_station_times_out(self):
        self.hide_fixture_network()
        op = self.auto_operation()

        def admitted(path, interface, method, args):
            if method == "ConnectHiddenNetwork":
                self.reveal_fixture_network("open")
                self.bus.objects[self.station][wireless.STATION].update(
                    State="connecting", ConnectedNetwork=self.network
                )

        self.bus.hook = admitted
        clock = [100]

        def advance(seconds):
            clock[0] += 9

        with (
            patch.object(wireless.time, "monotonic", side_effect=lambda: clock[0]),
            patch.object(self.controller.stop, "wait", side_effect=advance),
        ):
            with self.assertRaisesRegex(TimeoutError, "Readback not confirmed"):
                self.controller.run_action(op)
        self.controller.unregister_agent()
        self.assertFalse(self.controller.confirmed(op))
        self.assertEqual(
            sum(call[3] == "ConnectHiddenNetwork" for call in self.bus.calls), 1
        )

    def test_auto_adapter_replacement_during_registration_prevents_dispatch(self):
        self.hide_fixture_network()
        op = self.auto_operation()

        def replace(path, interface, method, args):
            if method == "RegisterAgent":
                self.bus.objects[self.station][wireless.IWD + ".Device"]["Name"] = (
                    "wlan1"
                )

        self.bus.hook = replace
        with self.assertRaises(PermissionError):
            self.controller.run_action(op)
        self.controller.unregister_agent()
        self.assertFalse(
            any(call[3] == "ConnectHiddenNetwork" for call in self.bus.calls)
        )

    def test_auto_timeout_worker_disposes_pending_prompt_and_rejects_late_reply(self):
        self.hide_fixture_network()
        self.auto_operation()
        invocations, prompts = [], []

        def timeout(path, interface, method, args):
            if method == "ConnectHiddenNetwork":
                self.reveal_fixture_network()
                invocations.append(self.manual_prompt())
                prompts.append(dict(self.controller.prompt))
                self.controller.stop.set()
                raise TimeoutError("private SSID synthetic-password")

        self.bus.hook = timeout
        with contextlib.redirect_stderr(io.StringIO()) as stderr:
            self.controller.work()
        self.controller.response(self.manual_response(prompts[0]))
        self.assertIsNotNone(invocations[0].error)
        self.assertIsNone(invocations[0].value)
        self.assertIsNone(self.controller.prompt)
        self.assertIsNone(self.controller.invocation)
        self.assertIsNone(self.controller.active)
        self.assertFalse(self.controller.registered)
        self.assertNotIn("private SSID", stderr.getvalue())
        self.assertNotIn("synthetic-password", stderr.getvalue())

    def test_auto_agent_response_completes_while_hidden_worker_waits(self):
        self.hide_fixture_network()
        op = self.auto_operation()
        prompt_ready = threading.Event()
        failures = []

        def hidden(path, interface, method, args):
            if method != "ConnectHiddenNetwork":
                return
            self.reveal_fixture_network()
            invocation = self.manual_prompt()
            prompt_ready.set()
            if not invocation.done.wait(2) or invocation.error:
                raise TimeoutError("Agent response failed")
            self.bus.objects[self.station][wireless.STATION].update(
                State="connected", ConnectedNetwork=self.network
            )

        def run():
            try:
                self.controller.run_action(op)
            except Exception as error:
                failures.append(error)
            finally:
                self.controller.unregister_agent()

        self.bus.hook = hidden
        worker = threading.Thread(target=run)
        worker.start()
        try:
            self.assertTrue(prompt_ready.wait(2))
            self.controller.response(self.manual_response(self.controller.prompt))
        finally:
            worker.join(3)
        self.assertFalse(worker.is_alive())
        self.assertEqual(failures, [])
        self.assertTrue(self.controller.confirmed(op))

    def test_manual_ssid_validation_preserves_spaces_and_uses_utf8_bytes(self):
        for value in ("", "a" * 33, "é" * 17, "a\x00b", "a\nb", "\ud800", None):
            with (
                self.subTest(value=repr(value)),
                self.assertRaises((ValueError, UnicodeError)),
            ):
                wireless.manual_network({"ssid": value, "security": "psk"})
        for security in (None, "8021x", "wpa3", {}, True):
            with self.subTest(security=security), self.assertRaises(ValueError):
                wireless.manual_network({"ssid": "SSID", "security": security})
        for value in ("  spaced  SSID ", "é" * 16, " "):
            self.assertEqual(
                wireless.manual_network({"ssid": value, "security": "open"}),
                (value, "open"),
            )
        with self.assertRaises(ValueError):
            wireless.manual_network(
                {"ssid": "SSID", "security": "psk", "password": "not accepted"}
            )

    def test_manual_personal_connect_authenticates_exact_target_once_without_credential_storage(
        self,
    ):
        name = "  spaced  SSID "
        self.bus.objects[self.network][wireless.NETWORK]["Name"] = name
        op = self.manual_operation(name)

        def authenticate(path, interface, method, args):
            if method != "Connect":
                return
            self.assertEqual(path, self.network)
            invocation = self.manual_prompt()
            prompt = self.controller.prompt
            self.assertEqual(prompt["name"], name)
            for stale in ({"lease": "old"}, {"requestId": 0}, {"promptId": "old"}):
                self.controller.response(self.manual_response(prompt, **stale))
                self.assertFalse(invocation.done.is_set())
            self.controller.response(self.manual_response(prompt))
            self.assertEqual(invocation.value, ("synthetic-password",))
            self.bus.objects[self.station][wireless.STATION].update(
                State="connected", ConnectedNetwork=self.network
            )

        self.bus.hook = authenticate
        self.controller.run_action(op)
        self.controller.unregister_agent()
        self.assertTrue(self.controller.confirmed(op))
        self.assertEqual(sum(call[3] == "Connect" for call in self.bus.calls), 1)
        self.assertFalse(
            any(call[3] in ("ConnectHiddenNetwork", "Scan") for call in self.bus.calls)
        )
        self.assertTrue(
            all(call[0] == ":1.8" for call in self.bus.calls if call[3] == "Connect")
        )
        self.assertIsNone(self.controller.prompt)
        self.assertIsNone(self.controller.invocation)
        self.assertNotIn("synthetic-password", json.dumps(self.events))
        self.assertNotIn("synthetic-password", json.dumps(op))

    def test_manual_open_connects_without_prompt(self):
        self.bus.objects[self.network][wireless.NETWORK]["Type"] = "open"
        op = self.manual_operation(security="open")

        def connect(path, interface, method, args):
            if method == "Connect":
                self.assertIsNotNone(self.manual_prompt().error)
                self.bus.objects[self.station][wireless.STATION].update(
                    State="connected", ConnectedNetwork=path
                )

        self.bus.hook = connect
        self.controller.run_action(op)
        self.controller.unregister_agent()
        self.assertTrue(self.controller.confirmed(op))

    def test_manual_unseen_hidden_security_mismatch_and_other_adapter_never_dispatch(
        self,
    ):
        for change in ({"Name": "other"}, {"Type": "open"}, {"Device": "/other"}):
            with self.subTest(change=change):
                original = dict(self.bus.objects[self.network][wireless.NETWORK])
                self.bus.objects[self.network][wireless.NETWORK].update(change)
                op = {
                    "action": "connect-hidden",
                    "target": self.station,
                    "value": {"ssid": "Test network", "security": "psk"},
                    "lease": "screen",
                }
                with self.assertRaisesRegex(ValueError, "Manual network unavailable"):
                    self.controller.run_action(op)
                self.bus.objects[self.network][wireless.NETWORK] = original
        self.assertFalse(
            any(
                call[3] in ("Connect", "ConnectHiddenNetwork", "RegisterAgent")
                for call in self.bus.calls
            )
        )

    def test_manual_cancel_during_registration_never_dispatches(self):
        op = self.manual_operation()
        self.bus.hook = lambda path, interface, method, args: (
            self.controller.cancel("screen:manual")
            if method == "RegisterAgent"
            else None
        )
        self.controller.run_action(op)
        self.controller.unregister_agent()
        self.assertFalse(any(call[3] == "Connect" for call in self.bus.calls))

    def test_manual_target_change_before_credential_response_is_rejected(self):
        op = self.manual_operation()
        self.controller.resolve_manual_target(op)
        self.controller.register_agent()
        op["dispatched"] = True
        invocation = self.manual_prompt()
        prompt = self.controller.prompt
        self.bus.objects[self.network][wireless.NETWORK]["Device"] = "/peer"
        with contextlib.redirect_stderr(io.StringIO()):
            self.controller.response(self.manual_response(prompt))
        self.assertIsNotNone(invocation.error)
        self.assertIsNone(invocation.value)
        self.assertIsNone(self.controller.prompt)
        self.controller.unregister_agent()

    def test_manual_peer_stale_registration_and_cancel_reject_prompts(self):
        op = self.manual_operation()
        self.controller.resolve_manual_target(op)
        self.controller.register_agent()
        op["dispatched"] = True
        self.assertIsNotNone(self.manual_prompt(target="/peer").error)
        self.assertIsNotNone(
            self.manual_prompt(path=wireless.AGENT_PATH + "/old").error
        )
        invocation = self.manual_prompt()
        self.controller.cancel("other")
        self.assertFalse(invocation.done.is_set())
        self.controller.cancel("screen:manual")
        self.assertIsNotNone(invocation.error)
        self.assertIsNone(self.controller.prompt)
        self.assertIsNotNone(self.manual_prompt().error)
        self.controller.cancel_remote(op)
        self.assertFalse(any(call[3] == "Disconnect" for call in self.bus.calls))
        self.controller.unregister_agent()

    def test_manual_pending_prompt_owner_change_and_disposal_reject_credentials(self):
        op = self.manual_operation()
        self.controller.resolve_manual_target(op)
        self.controller.register_agent()
        op["dispatched"] = True
        invocation = self.manual_prompt()
        prompt = self.controller.prompt
        self.bus.owner = ":1.99"
        with contextlib.redirect_stderr(io.StringIO()):
            self.controller.response(self.manual_response(prompt))
        self.assertIsNotNone(invocation.error)
        self.assertIsNone(invocation.value)
        self.assertIsNone(self.controller.prompt)
        self.bus.owner = ":1.8"
        self.controller.retired = True
        self.assertIsNotNone(self.manual_prompt().error)
        self.controller.unregister_agent()

    def test_manual_timeout_worker_clears_prompt_and_logs_no_identifiers(self):
        self.manual_operation()
        invocations = []

        def timeout(path, interface, method, args):
            if method == "Connect":
                invocations.append(self.manual_prompt())
                self.controller.stop.set()
                raise TimeoutError("Test network synthetic-password")

        self.bus.hook = timeout
        with contextlib.redirect_stderr(io.StringIO()) as stderr:
            self.controller.work()
        self.assertIsNotNone(invocations[0].error)
        self.assertIsNone(self.controller.prompt)
        self.assertIsNone(self.controller.invocation)
        self.assertIsNone(self.controller.active)
        self.assertFalse(self.controller.registered)
        self.assertTrue(self.controller.ready)
        self.assertNotIn("Test network", stderr.getvalue())
        self.assertNotIn("synthetic-password", stderr.getvalue())
        self.assertEqual(sum(call[3] == "Connect" for call in self.bus.calls), 1)
        self.assertFalse(any(call[3] == "Disconnect" for call in self.bus.calls))

    def test_manual_owner_swap_during_registration_never_dispatches(self):
        op = self.manual_operation()

        def swap(path, interface, method, args):
            if method == "RegisterAgent":
                self.bus.owner = ":1.99"

        self.bus.hook = swap
        with self.assertRaises(wireless.ControllerError) as raised:
            self.controller.run_action(op)
        self.assertEqual(raised.exception.code, "ServiceRestarted")
        self.controller.unregister_agent()
        self.assertFalse(any(call[3] == "Connect" for call in self.bus.calls))

    def test_network_connected_property_does_not_claim_completed_connection(self):
        self.bus.objects[self.network][wireless.NETWORK]["Connected"] = True
        self.bus.objects[self.station][wireless.STATION].update(
            State="connecting", ConnectedNetwork=self.network
        )
        self.controller.refresh()
        self.assertFalse(self.controller.snapshot["entries"][0]["connected"])

    def test_powered_off_interface_remains_actionable_without_ordered_networks(self):
        self.bus.objects[self.station][wireless.IWD + ".Device"]["Powered"] = False
        self.bus.objects[self.station].pop(wireless.STATION)
        self.bus.calls.clear()
        self.controller.refresh()
        self.assertTrue(self.controller.ready)
        self.assertFalse(self.controller.snapshot["adapters"][0]["powered"])
        self.assertFalse(
            any(call[3] == "GetOrderedNetworks" for call in self.bus.calls)
        )

    def test_cancel_never_disconnects_shared_station_even_while_connecting(self):
        op = {"action": "connect", "target": self.network, "dispatched": True}
        station = self.bus.objects[self.station][wireless.STATION]
        for state, network in (("connected", self.network), ("connecting", "/other")):
            station.update(State=state, ConnectedNetwork=network)
            self.controller.cancel_remote(op)
        self.assertFalse(any(call[3] == "Disconnect" for call in self.bus.calls))
        station.update(State="connecting", ConnectedNetwork=self.network)
        self.controller.cancel_remote(op)
        self.assertFalse(any(call[3] == "Disconnect" for call in self.bus.calls))

    def test_personal_agent_rejects_enterprise_requests(self):
        self.controller.active = {
            "action": "connect",
            "target": self.network,
            "security": "8021x",
            "lease": "screen",
            "requestId": 1,
            "dispatched": True,
        }
        self.controller.registered = True
        invocation = Invocation()
        with contextlib.redirect_stderr(io.StringIO()):
            self.controller.agent_call(
                None,
                ":1.8",
                "",
                "",
                "RequestUserNameAndPassword",
                GLib.Variant("(o)", (self.network,)),
                invocation,
            )
        self.assertIsNotNone(invocation.error)
        self.assertIsNone(self.controller.prompt)

    def test_password_reply_is_private_and_ephemeral(self):
        self.controller.active = {
            "action": "connect",
            "target": self.network,
            "security": "psk",
            "lease": "screen",
            "requestId": 1,
            "dispatched": True,
        }
        self.controller.registered = True
        invocation = Invocation()
        self.controller.agent_call(
            None,
            ":1.8",
            "",
            "",
            "RequestPassphrase",
            GLib.Variant("(o)", (self.network,)),
            invocation,
        )
        prompt = self.controller.prompt
        self.assertFalse(self.controller.passphrase_sent)
        self.controller.response(dict(lease="other", requestId=1, promptId=prompt["id"], value="synthetic-password"))
        self.assertFalse(self.controller.passphrase_sent)
        self.controller.response(
            {
                "lease": "screen",
                "requestId": 1,
                "promptId": prompt["id"],
                "value": "synthetic-password",
            }
        )
        self.assertEqual(("synthetic-password",), invocation.value)
        self.assertTrue(self.events[-1]["passphraseSent"])
        self.assertIsNone(self.controller.prompt)
        self.assertIsNone(self.controller.invocation)
        self.assertNotIn("synthetic-password", json.dumps(self.events))
        self.controller.active = None
        self.controller.submit(dict(action="connect", target=self.network, requestId=2, lease="screen"))
        self.assertFalse(self.events[-1]["passphraseSent"])


if __name__ == "__main__":
    unittest.main()

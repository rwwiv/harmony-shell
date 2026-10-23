"""Exercise exported Gio agent callbacks on an owned, private D-Bus daemon."""

import importlib.util
import os
import subprocess
import threading
import time
import unittest
from pathlib import Path
from unittest.mock import patch

from gi.repository import Gio, GLib

SPEC = importlib.util.spec_from_file_location(
    "wireless", Path(__file__).resolve().parents[1] / "wireless_control.py"
)
wireless = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(wireless)


class PrivateBusProxy:
    """Map only this test user's UID to root; production UID rejection has unit coverage."""

    def __init__(self, connection):
        self.connection = connection

    def call(self, *args):
        return self.connection.call(*args)

    def call_sync(self, *args):
        result = self.connection.call_sync(*args)
        if args[3] == "GetConnectionUnixUser":
            if result.unpack() != (os.getuid(),):
                raise AssertionError("Unexpected private bus UID")
            return GLib.Variant("(u)", (0,))
        return result


class PrivateAgentTests(unittest.TestCase):
    def test_pair_caller_and_agent_share_private_connection_and_cancel_keeps_reader(self):
        daemon = subprocess.Popen(
            ["dbus-daemon", "--session", "--nofork", "--print-address=1"],
            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True,
        )
        connections, worker = [], None
        context = GLib.MainContext.default()
        try:
            address = daemon.stdout.readline().strip()
            self.assertTrue(address.startswith("unix:"))
            def connect():
                connection = Gio.DBusConnection.new_for_address_sync(
                    address, Gio.DBusConnectionFlags.AUTHENTICATION_CLIENT
                    | Gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION, None, None)
                connection.set_exit_on_close(False)
                connections.append(connection)
                return connection
            reader, service = connect(), connect()
            service.call_sync(wireless.DBUS, "/org/freedesktop/DBus", wireless.DBUS,
                              "RequestName", GLib.Variant("(su)", (wireless.BLUEZ, 0)),
                              None, Gio.DBusCallFlags.NO_AUTO_START, 2000, None)
            objects = {
                "/adapter": {wireless.ADAPTER: {"Powered": True}},
                "/device": {wireless.DEVICE: {"Adapter": "/adapter", "Name": "Fixture"}},
            }
            controller = wireless.Controller("bluetooth", PrivateBusProxy(reader), lambda value: None)
            controller.owner = service.get_unique_name()
            def refresh():
                controller.ready = True
                controller.objects = objects
                controller.snapshot = wireless.inventory("bluetooth", objects, {})
            refresh()
            registrations, pairs, replies, failures = [], [], [], []
            manager = Gio.DBusNodeInfo.new_for_xml('''<node><interface name="org.bluez.AgentManager1">
                <method name="RegisterAgent"><arg type="o" direction="in"/><arg type="s" direction="in"/></method>
                <method name="UnregisterAgent"><arg type="o" direction="in"/></method>
                </interface></node>''')
            device = Gio.DBusNodeInfo.new_for_xml('''<node><interface name="org.bluez.Device1">
                <method name="Pair"/></interface></node>''')
            def call(connection, sender, path, interface, method, parameters, invocation):
                if method == "RegisterAgent":
                    registrations.append((sender, parameters.unpack()[0]))
                    invocation.return_value(GLib.Variant("()", ()))
                elif method == "UnregisterAgent":
                    invocation.return_value(GLib.Variant("()", ()))
                else:
                    pairs.append((sender, invocation))
                    def answered(connection, result, unused):
                        try:
                            replies.append(connection.call_finish(result).unpack())
                        except GLib.Error as error:
                            replies.append(type(error).__name__)
                    service.call(sender, registrations[-1][1], wireless.BLUEZ + ".Agent1",
                                 "RequestPinCode", GLib.Variant("(o)", ("/device",)),
                                 None, Gio.DBusCallFlags.NO_AUTO_START, 2000, None, answered, None)
            service.register_object("/org/bluez", manager.interfaces[0], call, None, None)
            service.register_object("/device", device.interfaces[0], call, None, None)
            def until(predicate):
                deadline = time.monotonic() + 3
                while not predicate() and time.monotonic() < deadline:
                    context.iteration(False)
                    time.sleep(.005)
                self.assertTrue(predicate())
            real_pairing_connection = wireless.pairing_connection
            def connect_pairing():
                connection = real_pairing_connection()
                connections.append(connection)
                return connection
            with patch.object(wireless.Gio, "dbus_address_get_for_bus_sync", return_value=address), \
                    patch.object(wireless, "pairing_connection", side_effect=connect_pairing), \
                    patch.object(controller, "refresh", side_effect=refresh):
                for attempt in (1, 2):
                    controller.submit(dict(action="pair", target="/device", value=None,
                                           requestId=attempt, lease="screen"))
                    op = controller.tasks.get_nowait()
                    def run():
                        try:
                            controller.run_action(op)
                        except GLib.Error:
                            if not op.get("cancelled"):
                                failures.append("unexpected call failure")
                        finally:
                            controller.cancel_remote(op)
                            controller.unregister_agent()
                    worker = threading.Thread(target=run)
                    worker.start()
                    until(lambda: controller.prompt is not None)
                    pairing = controller.pairing_bus
                    self.assertEqual(registrations[-1][0], pairs[-1][0])
                    self.assertEqual(pairs[-1][0], pairing.get_unique_name())
                    self.assertNotEqual(pairs[-1][0], reader.get_unique_name())
                    if attempt == 2:
                        controller.response(dict(lease="screen", requestId=attempt,
                            promptId=controller.prompt["id"], value="fixture-pin"))
                        until(lambda: ("fixture-pin",) in replies)
                    controller.cancel("screen")
                    until(lambda: not worker.is_alive())
                    worker.join(1)
                    self.assertTrue(pairing.is_closed())
                    self.assertFalse(reader.is_closed())
                    self.assertTrue(controller.ready)
                    self.assertFalse(controller.stop.is_set())
                    self.assertIsNone(controller.prompt)
                    controller.active, controller.cancellable = None, None
                self.assertNotEqual(registrations[0][0], registrations[1][0])
                self.assertEqual(failures, [])
                self.assertTrue(controller.call(wireless.DBUS, "/org/freedesktop/DBus",
                                                wireless.DBUS, "GetId")[0])
        finally:
            if worker and worker.is_alive():
                controller.shutdown()
                worker.join(4)
            for connection in connections:
                if not connection.is_closed():
                    connection.close_sync(None)
            daemon.terminate()
            daemon.wait(timeout=3)
            daemon.stdout.close()

    def test_gio_export_dispatches_prompt_while_daemon_waits_for_response(self):
        daemon = subprocess.Popen(
            ["dbus-daemon", "--session", "--nofork", "--print-address=1"],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
        )
        connections = []
        worker = None
        try:
            address = daemon.stdout.readline().strip()
            self.assertTrue(address.startswith("unix:"))
            flags = (
                Gio.DBusConnectionFlags.AUTHENTICATION_CLIENT
                | Gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION
            )
            for _ in range(2):
                connections.append(
                    Gio.DBusConnection.new_for_address_sync(address, flags, None, None)
                )
            helper, service = connections
            service.call_sync(
                wireless.DBUS,
                "/org/freedesktop/DBus",
                wireless.DBUS,
                "RequestName",
                GLib.Variant("(su)", (wireless.BLUEZ, 0)),
                None,
                Gio.DBusCallFlags.NO_AUTO_START,
                2000,
                None,
            )
            controller = wireless.Controller(
                "bluetooth", PrivateBusProxy(helper), lambda value: None
            )
            controller.owner = service.get_unique_name()
            controller.pairing_bus = helper
            controller.agent_path = wireless.AGENT_PATH + "/test_generation"
            controller.registered = True
            controller.phase = "pairing"
            controller.active = {
                "action": "pair",
                "target": "/device",
                "lease": "screen",
                "requestId": 1,
                "dispatched": True,
            }
            info = Gio.DBusNodeInfo.new_for_xml(wireless.agent_xml("bluetooth"))
            registration = helper.register_object(
                controller.agent_path,
                info.interfaces[0],
                controller.agent_call,
                None,
                None,
            )
            results, failures = [], []

            def request_pin():
                try:
                    results.append(
                        service.call_sync(
                            helper.get_unique_name(),
                            controller.agent_path,
                            wireless.BLUEZ + ".Agent1",
                            "RequestPinCode",
                            GLib.Variant("(o)", ("/device",)),
                            None,
                            Gio.DBusCallFlags.NO_AUTO_START,
                            3000,
                            None,
                        ).unpack()
                    )
                except GLib.Error as error:
                    failures.append(error)

            worker = threading.Thread(target=request_pin)
            worker.start()
            context = GLib.MainContext.default()
            deadline = time.monotonic() + 2
            while controller.prompt is None and time.monotonic() < deadline:
                context.iteration(False)
                time.sleep(0.005)
            self.assertIsNotNone(controller.prompt)
            controller.response(
                {
                    "lease": "screen",
                    "requestId": 1,
                    "promptId": controller.prompt["id"],
                    "value": "fake-pin",
                }
            )
            worker.join(4)
            self.assertFalse(worker.is_alive())
            self.assertEqual([], failures)
            self.assertEqual([("fake-pin",)], results)
            self.assertIsNone(controller.prompt)
            self.assertTrue(helper.unregister_object(registration))
            # Exercise the real async signature and callback context, not only
            # the fake bus used by the worker's timing and scan cases.
            results.clear()
            def observed_call():
                try:
                    controller.call_observing(
                        wireless.DBUS, "/org/freedesktop/DBus", wireless.DBUS,
                        "GetId", "()", (), 2000, Gio.Cancellable())
                    results.append("completed")
                except Exception as error:
                    failures.append(error)
            worker = threading.Thread(target=observed_call)
            worker.start()
            deadline = time.monotonic() + 3
            while worker.is_alive() and time.monotonic() < deadline:
                context.iteration(False)
                time.sleep(0.005)
            worker.join(1)
            self.assertFalse(worker.is_alive())
            self.assertEqual([], failures)
            self.assertEqual(["completed"], results)
        finally:
            for connection in connections:
                connection.close_sync(None)
            if worker:
                worker.join(4)
            daemon.terminate()
            daemon.wait(timeout=3)
            daemon.stdout.close()


if __name__ == "__main__":
    unittest.main()

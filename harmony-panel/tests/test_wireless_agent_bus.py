"""Exercise exported Gio agent callbacks on an owned, private D-Bus daemon."""

import importlib.util
import os
import subprocess
import threading
import time
import unittest
from pathlib import Path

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
            controller.agent_path = wireless.AGENT_PATH + "/test_generation"
            controller.registered = True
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

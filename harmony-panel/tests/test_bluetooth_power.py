import importlib.util
import unittest
from pathlib import Path
from unittest.mock import Mock

spec = importlib.util.spec_from_file_location(
    "bluetooth_power", Path(__file__).resolve().parents[1] / "bluetooth_power.py"
)
power = importlib.util.module_from_spec(spec)
spec.loader.exec_module(power)


class BluetoothPowerTests(unittest.TestCase):
    def test_only_explicit_adapter_power_is_written_with_timeout_no_auto_start(self):
        bus = Mock()
        power.set_power(bus, "hci12", False)
        args = bus.call_sync.call_args.args
        self.assertEqual(
            args[:4],
            ("org.bluez", "/org/bluez/hci12", "org.freedesktop.DBus.Properties", "Set"),
        )
        self.assertEqual(args[4].unpack(), ("org.bluez.Adapter1", "Powered", False))
        self.assertEqual(args[6], power.Gio.DBusCallFlags.NO_AUTO_START)
        self.assertEqual(args[7], 2000)
        bus.call_sync.assert_called_once()

    def test_invalid_inputs_never_touch_bus(self):
        bus = Mock()
        for adapter, enabled in [
            ("../hci0", True),
            ("hci0/device", False),
            ("hci0", "on"),
        ]:
            with (
                self.subTest(adapter=adapter, enabled=enabled),
                self.assertRaises(ValueError),
            ):
                power.set_power(bus, adapter, enabled)
        bus.call_sync.assert_not_called()

    def test_bus_errors_propagate(self):
        bus = Mock()
        bus.call_sync.side_effect = power.GLib.Error("denied")
        with self.assertRaises(power.GLib.Error):
            power.set_power(bus, "hci0", True)

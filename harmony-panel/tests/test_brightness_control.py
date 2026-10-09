"""Synthetic sysfs and subprocesses only; never invoke display hardware tools."""

import fcntl
import importlib.util
import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

PANEL = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location(
    "brightness_control", PANEL / "brightness_control.py"
)
bridge = importlib.util.module_from_spec(spec)
spec.loader.exec_module(bridge)


def edid(serial):
    value = bytearray(128)
    value[:8] = b"\x00\xff\xff\xff\xff\xff\xff\x00"
    value[12] = serial
    value[-1] = -sum(value) % 256
    return bytes(value)


class BackendTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(
            prefix="brightness-test-", dir="/tmp/opencode"
        )
        self.addCleanup(self.temp.cleanup)
        self.sys = Path(self.temp.name)
        (self.sys / "class/drm").mkdir(parents=True)
        (self.sys / "class/backlight").mkdir(parents=True)
        self.values = {11: 20, 12: 40}
        self.commands = []
        self.backend = bridge.Backend(self.sys, self.run_command)
        self.monitors = [
            {"id": "DP-1", "name": "Identical display"},
            {"id": "DP-2", "name": "Identical display"},
        ]
        self.a = self.connector("DP-1", 11, 1)
        self.b = self.connector("DP-2", 12, 2)

    def connector(self, name, bus, serial):
        path = self.sys / "class/drm" / ("card1-" + name)
        path.mkdir()
        (path / "status").write_text("connected")
        (path / "edid").write_bytes(edid(serial))
        gpu = self.sys / "devices/gpu"
        gpu.mkdir(parents=True, exist_ok=True)
        (path / "device").symlink_to(gpu)
        if bus is not None:
            target = self.sys / "devices" / ("i2c-" + str(bus))
            target.mkdir(exist_ok=True)
            (path / "ddc").symlink_to(target)
        return path

    def backlight(self, name, device):
        path = self.sys / "class/backlight" / name
        path.mkdir()
        (path / "device").symlink_to(device)
        (path / "brightness").write_text("0")
        (path / "max_brightness").write_text("200")
        return path

    def run_command(self, argv, **kwargs):
        self.assertNotIn("shell", kwargs)
        self.assertGreater(kwargs["timeout"], 0)
        self.assertLessEqual(kwargs["timeout"], 2)
        self.assertEqual(argv[:3], ["ddcutil", "--noconfig", "--bus"])
        self.commands.append(argv)
        bus = int(argv[3])
        operation = argv[5]
        if operation == "setvcp":
            self.values[bus] = int(argv[-1])
            output = ""
        else:
            self.assertEqual(argv[5:], ["getvcp", "10"])
            output = f"VCP 10 C {self.values[bus]} 100\n"
        return subprocess.CompletedProcess(argv, 0, output, "")

    def test_two_identical_displays_target_b_never_focus_a(self):
        snapshot = self.backend.observe(self.monitors)
        self.commands.clear()
        result = self.backend.set_brightness(
            self.monitors, "DP-2", 65, snapshot["identities"]["DP-2"]
        )
        self.assertEqual(self.values, {11: 20, 12: 65})
        self.assertTrue(all(command[3] == "12" for command in self.commands))
        self.assertEqual(result["rows"][0]["value"], 65)
        self.assertTrue(result["rows"][0]["available"])

    def test_internal_direct_connector_association_can_report_real_zero(self):
        internal = self.connector("eDP-1", None, 3)
        light = self.backlight("intel_backlight", internal)
        monitors = [{"id": "eDP-1", "name": "Laptop"}]
        snapshot = self.backend.observe(monitors)
        self.assertEqual(snapshot["rows"][0]["value"], 0)
        self.assertTrue(snapshot["rows"][0]["available"])
        result = self.backend.set_brightness(
            monitors, "eDP-1", 12.5, snapshot["identities"]["eDP-1"]
        )
        self.assertEqual((light / "brightness").read_text(), "25")
        self.assertEqual(result["rows"][0]["value"], 12.5)
        self.assertEqual(self.commands, [])

    def test_gpu_association_requires_unique_internal_connector_and_backlight(self):
        internal = self.connector("eDP-1", None, 3)
        self.backlight("gpu_light", (internal / "device").resolve())
        monitors = [{"id": "eDP-1", "name": "Laptop"}]
        self.assertTrue(self.backend.observe(monitors)["rows"][0]["available"])
        self.connector("eDP-2", None, 4)
        row = self.backend.observe(monitors)["rows"][0]
        self.assertFalse(row["supported"])
        self.assertIsNone(row["value"])

    def test_ambiguous_backlights_are_unsupported_not_first_selected(self):
        internal = self.connector("eDP-1", None, 3)
        first = self.backlight("first", internal)
        second = self.backlight("second", internal)
        row = self.backend.observe([{"id": "eDP-1", "name": "Laptop"}])["rows"][0]
        self.assertFalse(row["supported"])
        self.assertFalse(row["available"])
        self.assertIsNone(row["value"])
        self.assertEqual((first / "brightness").read_text(), "0")
        self.assertEqual((second / "brightness").read_text(), "0")

    def test_ddc_timeout_is_unknown_partial_results_stay_available_no_fallback(self):
        internal = self.connector("eDP-1", None, 3)
        light = self.backlight("internal", internal)
        run = self.backend.runner

        def timeout_b(argv, **kwargs):
            if argv[3] == "12":
                raise subprocess.TimeoutExpired(argv, kwargs["timeout"])
            return run(argv, **kwargs)

        self.backend.runner = timeout_b
        with self.assertLogs(bridge.LOG, level="WARNING") as logs:
            rows = self.backend.observe(self.monitors)["rows"]
        self.assertTrue(rows[0]["available"])
        self.assertTrue(rows[1]["supported"])
        self.assertFalse(rows[1]["available"])
        self.assertIsNone(rows[1]["value"])
        self.assertIn("connector=DP-2", logs.output[0])
        self.assertEqual((light / "brightness").read_text(), "0")

    def test_ddc_permission_failure_retains_operation_bus_and_diagnostic(self):
        self.backend.runner = Mock(
            return_value=subprocess.CompletedProcess(
                [], 1, "", "Cannot open /dev/i2c-12: Permission denied\n"
            )
        )
        with self.assertLogs(bridge.LOG, level="WARNING") as logs:
            snapshot = self.backend.observe(self.monitors)
        row = snapshot["rows"][1]
        self.assertTrue(row["supported"])
        self.assertFalse(row["available"])
        self.assertIsNone(row["value"])
        self.assertIn("operation=getvcp bus=12", row["error"])
        self.assertIn("Permission denied", row["error"])
        self.assertTrue(
            any(
                "connector=DP-2" in line and "Permission denied" in line
                for line in logs.output
            )
        )

    def test_changed_edid_removed_connector_and_reused_bus_reject_before_write(self):
        for change in ("edid", "disconnect", "bus"):
            with self.subTest(change=change):
                (self.b / "edid").write_bytes(edid(2))
                (self.b / "status").write_text("connected")
                (self.b / "ddc").unlink()
                (self.b / "ddc").symlink_to(self.sys / "devices/i2c-12")
                identity = self.backend.observe(self.monitors)["identities"]["DP-2"]
                if change == "edid":
                    (self.b / "edid").write_bytes(edid(5))
                elif change == "disconnect":
                    (self.b / "status").write_text("disconnected")
                else:
                    (self.b / "ddc").unlink()
                    (self.b / "ddc").symlink_to(self.sys / "devices/i2c-11")
                self.commands.clear()
                row = self.backend.set_brightness(self.monitors, "DP-2", 70, identity)[
                    "rows"
                ][0]
                self.assertFalse(row["available"])
                self.assertIsNone(row["value"])
                self.assertEqual(self.commands, [])
                self.assertEqual(self.values[12], 40)

    def test_hotplug_during_capability_read_rejects_before_write(self):
        identity = self.backend.observe(self.monitors)["identities"]["DP-2"]
        run = self.backend.runner

        def changed(argv, **kwargs):
            result = run(argv, **kwargs)
            (self.b / "edid").write_bytes(edid(9))
            return result

        self.backend.runner = changed
        self.commands.clear()
        row = self.backend.set_brightness(self.monitors, "DP-2", 80, identity)["rows"][
            0
        ]
        self.assertIsNone(row["value"])
        self.assertEqual(len(self.commands), 1)
        self.assertEqual(self.commands[0][5], "getvcp")

    def test_invalid_percent_and_connector_rejected_without_any_command(self):
        identity = self.backend.observe(self.monitors)["identities"]["DP-2"]
        self.commands.clear()
        for value in (
            True,
            None,
            "50; touch injected",
            float("nan"),
            float("inf"),
            -1,
            101,
        ):
            with self.subTest(value=value), self.assertRaises(ValueError):
                self.backend.set_brightness(self.monitors, "DP-2", value, identity)
        with self.assertRaises(ValueError):
            self.backend.set_brightness(self.monitors, "DP-2; injected", 50, identity)
        with self.assertRaises(ValueError):
            self.backend.observe([{"id": "../../devices", "name": "bad"}])
        self.assertEqual(self.commands, [])

    def test_unsupported_vcp_distinct_from_invalid_or_zero_response(self):
        for output, supported, available, value in (
            ("VCP 10 ERR", False, False, None),
            ("broken", True, False, None),
            ("VCP 10 C 0 100", True, True, 0),
            ("VCP 10 C 5 0", True, False, None),
        ):
            with self.subTest(output=output):
                self.backend.runner = Mock(
                    return_value=subprocess.CompletedProcess([], 0, output, "")
                )
                row = self.backend.observe(self.monitors[:1])["rows"][0]
                self.assertEqual(
                    (row["supported"], row["available"], row["value"]),
                    (supported, available, value),
                )

    def test_failed_write_and_unconfirmed_readback_clear_value_no_internal_fallback(
        self,
    ):
        identity = self.backend.observe(self.monitors)["identities"]["DP-2"]
        for failure in ("write", "readback"):
            with self.subTest(failure=failure):
                self.backend.runner = Mock(
                    side_effect=[
                        subprocess.CompletedProcess([], 0, "VCP 10 C 40 100", ""),
                        subprocess.CompletedProcess(
                            [], 1 if failure == "write" else 0, "", ""
                        ),
                        subprocess.CompletedProcess([], 0, "VCP 10 C 40 100", ""),
                    ]
                )
                row = self.backend.set_brightness(self.monitors, "DP-2", 80, identity)[
                    "rows"
                ][0]
                self.assertIsNone(row["value"])
                self.assertFalse(row["available"])
                self.assertTrue(row["error"])

    def test_request_deadline_does_not_spawn_additional_processes(self):
        self.backend.clock = lambda: self.backend.deadline + 1
        rows = self.backend.observe(self.monitors)["rows"]
        self.assertTrue(all(row["value"] is None for row in rows))
        self.assertTrue(all(row["error"] for row in rows))
        self.assertEqual(self.commands, [])

    def test_duplicate_connector_and_missing_inventory_target_are_rejected(self):
        with self.assertRaises(ValueError):
            self.backend.observe([self.monitors[0], self.monitors[0]])
        with self.assertRaises(ValueError):
            self.backend.set_brightness(self.monitors[:1], "DP-2", 80, {})
        self.assertEqual(self.commands, [])

    def test_missing_ddc_mapping_and_duplicate_drm_connector_are_unsupported(self):
        (self.b / "ddc").unlink()
        row = self.backend.observe(self.monitors)["rows"][1]
        self.assertFalse(row["supported"])
        self.assertIsNone(row["value"])
        duplicate = self.sys / "class/drm/card2-DP-1"
        duplicate.mkdir()
        row = self.backend.observe(self.monitors[:1])["rows"][0]
        self.assertFalse(row["supported"])
        self.assertIn("ambiguous", row["error"])

    def test_broken_edid_and_invalid_fresh_backlight_range_prevent_write(self):
        internal = self.connector("eDP-1", None, 3)
        light = self.backlight("internal", internal)
        monitors = [{"id": "eDP-1", "name": "Laptop"}]
        identity = self.backend.observe(monitors)["identities"]["eDP-1"]
        (light / "max_brightness").write_text("0")
        row = self.backend.set_brightness(monitors, "eDP-1", 50, identity)["rows"][0]
        self.assertIsNone(row["value"])
        self.assertEqual((light / "brightness").read_text(), "0")
        (internal / "edid").write_bytes(b"broken")
        row = self.backend.observe(monitors)["rows"][0]
        self.assertFalse(row["available"])
        self.assertIsNone(row["value"])

    def test_cli_lock_rejects_overlapping_request_before_backend_creation(self):
        lock_path = self.sys / "harmony-brightness.lock"
        with lock_path.open("w") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            with (
                patch.dict(os.environ, {"XDG_RUNTIME_DIR": str(self.sys)}),
                patch.object(bridge, "Backend") as backend,
            ):
                result = bridge.main(
                    [json.dumps({"operation": "refresh", "monitors": self.monitors})]
                )
                self.assertEqual(result, 1)
                backend.assert_not_called()


class StateTests(unittest.TestCase):
    def test_qml_state_with_fake_transport(self):
        with tempfile.TemporaryDirectory(
            prefix="brightness-state-test-", dir="/tmp/opencode"
        ) as directory:
            root = Path(directory)
            (root / "BrightnessState.qml").symlink_to(PANEL / "BrightnessState.qml")
            for source in list(PANEL.glob("*.qml")) + list(PANEL.glob("*.js")):
                target = root / source.name
                if not target.exists():
                    target.symlink_to(source)
            for name in ("components", "assets"):
                (root / name).symlink_to(PANEL / name)
            tests = root / "tests"
            tests.mkdir()
            shutil.copyfile(
                PANEL / "tests/tst_BrightnessState.qml",
                tests / "tst_BrightnessState.qml",
            )
            shutil.copyfile(
                PANEL / "tests/tst_BrightnessInteraction.qml",
                tests / "tst_BrightnessInteraction.qml",
            )
            modules = root / "imports"
            core = modules / "Quickshell"
            io = core / "Io"
            io.mkdir(parents=True)
            (core / "qmldir").write_text(
                "module Quickshell\nScope 1.0 Scope.qml\nsingleton Quickshell 1.0 Quickshell.qml\n"
            )
            (core / "Scope.qml").write_text("import QtQuick\nItem {}\n")
            (core / "Quickshell.qml").write_text(
                "pragma Singleton\nimport QtQuick\nQtObject { function shellPath(path) { return path; } }\n"
            )
            (io / "qmldir").write_text(
                "module Quickshell.Io\nProcess 1.0 Process.qml\nSplitParser 1.0 SplitParser.qml\nStdioCollector 1.0 StdioCollector.qml\n"
            )
            (io / "SplitParser.qml").write_text(
                "import QtQuick\nQtObject { signal read(string data) }\n"
            )
            (io / "StdioCollector.qml").write_text(
                'import QtQuick\nQtObject { property string text: ""; signal streamFinished }\n'
            )
            (io / "Process.qml").write_text("""import QtQuick
QtObject {
    property var command: []
    property bool running: false
    property QtObject stdout
    property QtObject stderr
    signal started
    signal exited(int exitCode, int exitStatus)
    onRunningChanged: { if (running) throw new Error("Uninjected process used in test"); }
}
""")
            result = subprocess.run(
                [
                    "/usr/lib/qt6/bin/qmltestrunner",
                    "-import",
                    str(modules),
                    "-input",
                    str(tests),
                ],
                env={**os.environ, "QT_QPA_PLATFORM": "offscreen"},
                capture_output=True,
                text=True,
                check=False,
                timeout=30,
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn(
                "PASS   : qmltestrunner::BrightnessInteraction::"
                "test_failed_in_flight_observation_cancels_drag_without_write()",
                result.stdout,
            )
            self.assertRegex(result.stdout, r"Totals: [1-9][0-9]* passed, 0 failed")


if __name__ == "__main__":
    unittest.main()

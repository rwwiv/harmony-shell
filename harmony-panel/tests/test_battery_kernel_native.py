"""Real asynchronous FileView/Process against isolated power-supply fixtures."""

import json
import os
import shutil
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

PANEL = Path(__file__).parents[1]
SOURCE = """
import QtQuick
import Quickshell
import Quickshell.Io
import "." as Panel
import "Battery.js" as Battery
Scope {
    id: root
    property var observer: null
    property int ticks: 0
    Component {
        id: factory
        Panel.BatteryKernelState {
            supplyRoot: Quickshell.env("TEST_SUPPLIES")
            pollInterval: 150
        }
    }
    Component.onCompleted: observer = factory.createObject(root)
    IpcHandler {
        target: "fixture"
        function refresh(): void { if (root.observer) root.observer.refresh(); }
        function enable(value: bool): void { root.observer.enabled = value; }
        function deadline(value: int): void { root.observer.deadlineInterval = value; }
        function destroy(): void { root.observer.destroy(); root.observer = null; }
        function create(): void { root.observer = factory.createObject(root); }
    }
    FileView { id: output; path: Quickshell.env("TEST_OUTPUT"); preload: false }
    Timer {
        interval: 30
        running: true
        repeat: true
        onTriggered: output.setText(JSON.stringify({
            ticks: ++root.ticks,
            snapshot: root.observer ? root.observer.snapshot : null,
            error: root.observer ? root.observer.errorText : "",
            busy: root.observer ? root.observer.busy : false,
            view: Battery.view({ready: true, present: true, percentage: 1,
                state: "FullyCharged", onBattery: false,
                holdSnapshot: root.observer ? root.observer.snapshot : null})
        }))
    }
}
"""


class BatteryKernelNativeTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory(
            prefix="battery-", dir="/tmp/opencode"
        )
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)
        self.config = self.root / "qml"
        self.config.mkdir()
        for name in ("BatteryKernelState.qml", "BatteryKernel.js", "Battery.js"):
            shutil.copy2(PANEL / name, self.config / name)
        (self.config / "shell.qml").write_text(SOURCE)
        self.supplies = self.root / "supplies"
        self.supplies.mkdir()
        self.output = self.root / "result.json"
        self.log = (self.root / "process.log").open("w+")
        self.addCleanup(self.log.close)
        self.process = None
        self.previous_tick = 0
        self.env = os.environ | {
            "QT_QPA_PLATFORM": "offscreen",
            "QT_QUICK_BACKEND": "software",
            "XDG_RUNTIME_DIR": str(self.root),
            "XDG_CACHE_HOME": str(self.root / "cache"),
            "XDG_STATE_HOME": str(self.root / "state"),
            "TEST_SUPPLIES": str(self.supplies),
            "TEST_OUTPUT": str(self.output),
        }
        self.env.pop("WAYLAND_DISPLAY", None)
        self.env.pop("DBUS_SESSION_BUS_ADDRESS", None)

    def start(self):
        self.process = subprocess.Popen(
            ["/usr/bin/quickshell", "--path", str(self.config)],
            env=self.env,
            stdout=self.log,
            stderr=subprocess.STDOUT,
        )
        self.addCleanup(self.stop)

    def stop(self):
        if self.process is not None:
            self.process.terminate()
            try:
                self.process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                self.process.kill()
                self.process.wait(timeout=2)
                self.fail("fixture shell did not stop within five seconds")

    def logs(self):
        self.log.flush()
        self.log.seek(0)
        return self.log.read()

    def supply(self, name, **fields):
        path = self.supplies / name
        path.mkdir(exist_ok=True)
        (path / "uevent").write_text(
            "DEVTYPE=power_supply\n"
            + "".join(f"POWER_SUPPLY_{key}={value}\n" for key, value in fields.items())
            + f"POWER_SUPPLY_TYPE={fields['TYPE']}\n"
        )
        return path / "uevent"

    def hold(self):
        self.supply("pack-main", TYPE="Battery", PRESENT="1", STATUS="Not charging")
        self.supply("usb-c-power", TYPE="USB", ONLINE="1")

    def ipc(self, *args):
        subprocess.run(
            [
                "/usr/bin/quickshell",
                "ipc",
                "--path",
                str(self.config),
                "call",
                "--",
                "fixture",
                *args,
            ],
            env=self.env,
            check=True,
            capture_output=True,
            text=True,
            timeout=3,
        )

    def expect(self, known, holding=False, error=None, timeout=5):
        deadline = time.monotonic() + timeout
        value = {}
        expected = None if known is None else {"known": known, "holding": holding}
        while time.monotonic() < deadline:
            try:
                value = json.loads(self.output.read_text())
            except (FileNotFoundError, json.JSONDecodeError):
                pass
            if (
                value.get("ticks", 0) > self.previous_tick + 3
                and value.get("snapshot", {}) == expected
                and (error is None or error in value.get("error", ""))
            ):
                self.previous_tick = value["ticks"]
                self.assertEqual(value["view"]["holding"], holding)
                return value
            if self.process.poll() is not None:
                break
            time.sleep(0.03)
        self.fail(f"Expected {expected}, error={error!r}; got {value}\n{self.logs()}")

    def test_kernel_hold_survives_native_full_and_tracks_read_only_transitions(self):
        self.hold()
        self.start()
        result = self.expect(True, True)
        self.assertEqual(result["view"]["state"], "FullyCharged")
        self.assertEqual(result["view"]["lines"][0], "100% · Plugged (Hold)")
        for status in ("Charging", "Discharging", "Full", "Not charging"):
            with self.subTest(status=status):
                self.supply("pack-main", TYPE="Battery", STATUS=status)
                self.expect(True, status == "Not charging")
        self.supply("usb-c-power", TYPE="USB", ONLINE="0")
        self.expect(True)
        self.supply("usb-c-power", TYPE="USB", ONLINE="1", STATUS="Discharging")
        self.expect(True)
        self.supply("usb-c-power", TYPE="USB", ONLINE="1", STATUS="Not charging")
        self.expect(True, True)

    def test_multiple_supplies_hotplug_scope_and_absence(self):
        self.hold()
        # Follow the class symlink as real sysfs does.
        target = self.root / "device"
        (self.supplies / "pack-main").rename(target)
        (self.supplies / "pack-main").symlink_to(target)
        self.supply("mouse", TYPE="Battery", SCOPE="Device", STATUS="Discharging")
        self.supply("empty-bay", TYPE="Battery", PRESENT="0")
        self.supply("offline", TYPE="Mains", ONLINE="0")
        self.start()
        self.expect(True, True)
        self.supply("second-pack", TYPE="Battery", STATUS="Charging")
        self.expect(True)
        self.supply("second-pack", TYPE="Battery", STATUS="Not charging")
        self.expect(True, True)
        self.supply("second-pack", TYPE="Battery", STATUS="Full")
        self.expect(True)
        shutil.rmtree(self.supplies / "second-pack")
        self.expect(True, True)
        (self.supplies / "pack-main").unlink()
        self.expect(False, error="no present system battery")

    def test_incomplete_unreadable_and_malformed_data_clear_hold_and_recover(self):
        self.hold()
        self.start()
        self.expect(True, True)
        for name, content in (
            ("pack-main", "POWER_SUPPLY_TYPE=Battery\n"),
            ("pack-main", "POWER_SUPPLY_TYPE=Battery\nPOWER_SUPPLY_STATUS=Unknown\n"),
            ("pack-main", "POWER_SUPPLY_TYPE=Battery\nPOWER_SUPPLY_STATUS=bogus\n"),
            ("pack-main", "POWER_SUPPLY_TYPE=Battery\nPOWER_SUPPLY_PRESENT=2\n"),
            ("pack-main", "bad input\n"),
            ("usb-c-power", "POWER_SUPPLY_TYPE=Mains\n"),
            ("usb-c-power", "POWER_SUPPLY_TYPE=Mains\nPOWER_SUPPLY_ONLINE=2\n"),
            ("usb-c-power", "POWER_SUPPLY_TYPE=bogus\nPOWER_SUPPLY_ONLINE=1\n"),
            (
                "usb-c-power",
                "POWER_SUPPLY_TYPE=Mains\nPOWER_SUPPLY_ONLINE=1\nPOWER_SUPPLY_ONLINE=0\n",
            ),
            ("usb-c-power", ""),
        ):
            with self.subTest(name=name, content=content):
                (self.supplies / name / "uevent").write_text(content)
                self.expect(False, error=name)
                self.hold()
                self.expect(True, True)
        for name in ("pack-main", "usb-c-power"):
            path = self.supplies / name / "uevent"
            path.chmod(0)
            try:
                self.expect(False, error="Permission denied")
            finally:
                path.chmod(0o600)
            self.expect(True, True)
            path.unlink()
            self.expect(False, error="does not exist")
            self.hold()
            self.expect(True, True)
        before = self.logs().count("malformed uevent")
        (self.supplies / "pack-main" / "uevent").write_text("malformed")
        self.expect(False, error="malformed uevent")
        time.sleep(0.7)
        self.assertEqual(self.logs().count("malformed uevent"), before + 1)
        self.hold()
        self.expect(True, True)

    def test_empty_missing_inventory_disable_destroy_and_recreate(self):
        self.start()
        self.expect(False, error="empty supply inventory")
        self.supplies.rmdir()
        self.expect(False, error="supply discovery exit=")
        self.supplies.mkdir()
        self.hold()
        self.expect(True, True)
        self.ipc("enable", "false")
        self.expect(False)
        self.ipc("enable", "true")
        self.expect(True, True)
        self.ipc("destroy")
        self.expect(None)
        self.ipc("create")
        self.expect(True, True)
        self.assertNotIn("TypeError", self.logs())

    def test_discovery_timeout_serialization_and_child_cleanup(self):
        self.hold()
        tools = self.root / "bin"
        tools.mkdir()
        pid_file = self.root / "find-pids"
        fake = tools / "find"
        fake.write_text(f'#!/bin/sh\necho $$ >> "{pid_file}"\nexec /usr/bin/sleep 20\n')
        fake.chmod(0o700)
        self.env["PATH"] = str(tools) + ":/usr/bin"
        self.start()
        self.expect(False, error="supply discovery exit=124")
        # Poll ticks remain responsive throughout a blocked discovery.
        self.assertGreater(self.previous_tick, 30)
        self.ipc("refresh")
        time.sleep(0.3)
        self.assertLessEqual(len(pid_file.read_text().splitlines()), 2)
        self.ipc("destroy")
        self.expect(None)
        pids = pid_file.read_text().splitlines()
        deadline = time.monotonic() + 4
        while time.monotonic() < deadline and any(
            Path(f"/proc/{pid}").exists() for pid in pids
        ):
            time.sleep(0.05)
        self.assertFalse(
            any(Path(f"/proc/{pid}").exists() for pid in pids),
            "discovery child survived destruction",
        )
        fake.unlink()
        self.ipc("create")
        self.expect(True, True)

    def test_cycle_deadline_clears_previous_hold_and_reaps_discovery(self):
        self.hold()
        tools = self.root / "bin"
        tools.mkdir()
        self.env["PATH"] = str(tools) + ":/usr/bin"
        self.start()
        self.expect(True, True)
        pid_file = self.root / "find-pid"
        fake = tools / "find"
        fake.write_text(f'#!/bin/sh\necho $$ > "{pid_file}"\nexec /usr/bin/sleep 20\n')
        fake.chmod(0o700)
        self.ipc("deadline", "100")
        self.expect(False, error="snapshot deadline exceeded")
        self.ipc("enable", "false")
        pid = pid_file.read_text().strip()
        deadline = time.monotonic() + 4
        while time.monotonic() < deadline and Path(f"/proc/{pid}").exists():
            time.sleep(0.05)
        self.assertFalse(Path(f"/proc/{pid}").exists())
        fake.unlink()
        self.ipc("deadline", "3000")
        self.ipc("enable", "true")
        self.expect(True, True)

    def test_missing_discovery_executable_is_unknown_and_retryable(self):
        self.hold()
        tools = self.root / "bin"
        tools.mkdir()
        self.env["PATH"] = str(tools)
        self.start()
        self.expect(False, error="discovery did not start")
        (tools / "timeout").symlink_to("/usr/bin/timeout")
        (tools / "find").symlink_to("/usr/bin/find")
        self.expect(True, True)

    def test_inventory_limit_is_unknown_instead_of_partial_hold(self):
        self.hold()
        for index in range(63):
            self.supply(f"peripheral-{index}", TYPE="Battery", SCOPE="Device")
        self.start()
        self.expect(False, error="oversized supply inventory")
        shutil.rmtree(self.supplies / "peripheral-0")
        self.expect(True, True)


if __name__ == "__main__":
    unittest.main()

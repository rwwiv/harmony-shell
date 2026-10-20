"""Reminder operations use fake systemd and notification executables only."""

import json
import html
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

PANEL = Path(__file__).parents[1]
MENU = Path.home() / ".local/bin/harmony-menu"
HELPER = Path.home() / ".local/bin/harmony-reminder"
sys.path.insert(0, str(PANEL))
import reminder_menu


class ReminderTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory(prefix="reminder-test-", dir="/tmp/opencode")
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.bin = self.root / "bin"
        self.bin.mkdir()
        self.log = self.root / "calls"
        self.env = os.environ | {
            "PATH": f"{self.bin}:/usr/bin:/bin",
            "HOME": str(self.root), "XDG_RUNTIME_DIR": str(self.root),
            "CALLS": str(self.log), "PYTHONDONTWRITEBYTECODE": "1",
            "HARMONY_REMINDER_NATIVE": "1",
        }
        for name in ("systemctl", "systemd-run", "notification-send"):
            self.executable(name, '''#!/usr/bin/python3
import json, os, sys
with open(os.environ["CALLS"], "a") as f:
    f.write(json.dumps([os.path.basename(sys.argv[0]), *sys.argv[1:]]) + "\\n")
if "list-timers" in sys.argv:
    print(os.environ.get("TIMERS", ""))
if "show" in sys.argv:
    print(os.environ.get("NEXT", "2h"))
if "stop" in sys.argv:
    sys.exit(int(os.environ.get("STOP_STATUS", "0")))
sys.exit(int(os.environ.get(os.path.basename(sys.argv[0]).upper().replace("-", "_") + "_STATUS", "0")))
''')

    def executable(self, name, body):
        target = self.bin / name
        target.write_text(body)
        target.chmod(0o700)

    def calls(self):
        return [json.loads(line) for line in self.log.read_text().splitlines()] if self.log.exists() else []

    def helper(self, *args, **env):
        return subprocess.run([str(HELPER), *args], env=self.env | env,
                              capture_output=True, text=True, timeout=10)

    def test_strict_validation_and_systemd_bound(self):
        with patch.object(reminder_menu.time, "time", return_value=1800), patch.object(reminder_menu.time, "monotonic", return_value=60):
            maximum = 307445734531
            self.assertEqual(reminder_menu.validate_minutes(str(maximum)), str(maximum))
            for value in ("", "0", "-1", "+1", "1.2", " 1", "1\n", "0x10", "1e2", "١", "9" * 5000, str(maximum + 1)):
                with self.subTest(value=value[:30]), self.assertRaises(ValueError):
                    reminder_menu.validate_minutes(value)
        self.assertEqual(reminder_menu.validate_minutes("0008"), "8")
        for value in ("0", "08x", "-1", "1.5", "999999999999999999999999", "$(touch nope)"):
            self.assertNotEqual(self.helper(value).returncode, 0)
        self.assertEqual(self.calls(), [])

    def test_create_keeps_literal_message_and_existing_timer_contract(self):
        message = "-u low $(touch nope); ' \" <b>literal</b>"
        result = self.helper("0009", message)
        self.assertEqual(result.returncode, 0, result.stderr)
        calls = self.calls()
        self.assertEqual([call[0] for call in calls], ["systemd-run", "notification-send"])
        argv = calls[0]
        self.assertIn("--on-active=9m", argv)
        self.assertIn("--collect", argv)
        self.assertEqual(argv[-2], message)
        self.assertEqual(Path(argv[-1]).read_text(), message)
        self.assertFalse((self.root / "nope").exists())
        # Execute only the stored notification command with the fake notifier.
        scheduled = subprocess.run(argv[argv.index("bash"):], env=self.env,
                                   capture_output=True, text=True, timeout=3)
        self.assertEqual(scheduled.returncode, 0, scheduled.stderr)
        self.assertEqual(self.calls()[-1][3], " " + html.escape(message, quote=False))
        self.assertFalse(Path(argv[-1]).exists())

    def test_create_failure_does_not_report_success(self):
        result = self.helper("5", "hello", SYSTEMD_RUN_STATUS="7")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("check pending reminders", result.stderr)
        self.assertEqual([call[0] for call in self.calls()], ["systemd-run"])

    def test_clear_failure_preserves_metadata_and_reports_failure(self):
        message = self.root / "omarchy-reminders/omarchy-reminder-5m-123.message"
        message.parent.mkdir()
        message.write_text("existing")
        result = self.helper("clear", SYSTEMCTL_STATUS="7")
        self.assertNotEqual(result.returncode, 0)
        self.assertTrue(message.exists())
        self.assertFalse(any(call[0] == "notification-send" for call in self.calls()))

    def test_clear_only_targets_valid_reminder_units(self):
        units = "omarchy-reminder-5m-123.timer omarchy-reminder-5m-123.service"
        result = self.helper("clear", TIMERS="irrelevant columns " + units)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.calls()[1], ["systemctl", "--user", "stop", *units.split()])
        self.log.unlink()
        result = self.helper("clear", TIMERS="irrelevant evil.timer evil.service")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(len(self.calls()), 1)

    def test_failed_stop_does_not_delete_metadata_or_notify_success(self):
        message = self.root / "omarchy-reminders/omarchy-reminder-5m-123.message"
        message.parent.mkdir()
        message.write_text("keep")
        result = self.helper("clear", STOP_STATUS="7", TIMERS="x omarchy-reminder-5m-123.timer omarchy-reminder-5m-123.service")
        self.assertNotEqual(result.returncode, 0)
        self.assertTrue(message.exists())
        self.assertEqual([call[0] for call in self.calls()], ["systemctl", "systemctl"])

    def test_explicit_show_handles_long_durations_and_literal_body(self):
        message = self.root / "omarchy-reminders/omarchy-reminder-5m-123.message"
        message.parent.mkdir()
        message.write_text("-u critical <b>& hello</b>")
        result = self.helper("show", SECONDS_SINCE_BOOT="0", NEXT="1y 1month 1w 1d 1h 1min 1s", TIMERS="x omarchy-reminder-5m-123.timer omarchy-reminder-5m-123.service")
        self.assertEqual(result.returncode, 0, result.stderr)
        seconds = 31557600 + 2629800 + 604800 + 86400 + 3600 + 60 + 1
        body = self.calls()[-1][3]
        self.assertIn(f"in {seconds // 60}m 1s", body)
        self.assertTrue(body.startswith(" -u critical &lt;b&gt;&amp; hello&lt;/b&gt;"), body)

    def test_adapter_has_no_execution_on_open_and_rejects_unknown_action(self):
        with patch.object(sys, "argv", ["reminder_menu.py", "open"]), patch.object(reminder_menu, "open_menu") as opened, patch.object(reminder_menu, "execute") as execute:
            self.assertEqual(reminder_menu.main(), 0)
            opened.assert_called_once_with("reminder", "open")
            execute.assert_not_called()
        with self.assertRaises(ValueError):
            reminder_menu.command("capture.screenshot", [])
        self.assertEqual(reminder_menu.command("reminder.create", ["08", "$(nope)"]), ["harmony-reminder", "8", "$(nope)"])

    def prepare_route(self):
        config = self.root / ".config/quickshell/harmony-panel"
        config.mkdir(parents=True)
        for name in ("reminder_menu.py", "session_menu.py"):
            shutil.copyfile(PANEL / name, config / name)
        self.executable("quickshell", '''#!/bin/bash
printf '%s\\n' "ipc $*" >>"$HOME/route-calls"
if [[ ${MODE:-warm} == cold && ! -e $HOME/started ]]; then exit 255; fi
printf '%s\\n' "${ACK:-true}"
exit "${STATUS:-0}"
''')
        self.executable("systemctl", '''#!/bin/bash
printf '%s\\n' "service $*" >>"$HOME/route-calls"
touch "$HOME/started"
''')
        for name in ("walker", "launch-walker", "pgrep", "harmony-reminder"):
            self.executable(name, '#!/bin/bash\necho FORBIDDEN >>"$HOME/route-calls"\nexit 99\n')
        return config.parent / "panel.qml"

    def test_routes_warm_cold_and_ambiguous_results(self):
        config = self.prepare_route()
        log = self.root / "route-calls"
        for alias in ("reminder", "reminder-set", "Reminder", "󰔛  Reminder"):
            result = subprocess.run([str(MENU), alias], env=self.env, capture_output=True, text=True, timeout=5)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(log.read_text().splitlines(), [f"ipc ipc --path {config} call -- reminder open"])
            log.unlink()
        for ack, status in (("false", "0"), ("true", "1"), ("true", "124")):
            result = subprocess.run([str(MENU), "reminder"], env=self.env | {"ACK": ack, "STATUS": status}, capture_output=True, text=True, timeout=5)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("not retried", result.stderr)
            self.assertEqual(len(log.read_text().splitlines()), 1)
            log.unlink()
        result = subprocess.run([str(MENU), "reminder"], env=self.env | {"MODE": "cold"}, capture_output=True, text=True, timeout=8)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(log.read_text().splitlines(), [
            f"ipc ipc --path {config} call -- reminder open",
            f"ipc ipc --path {config} call -- reminder ready",
            "service --user start --no-block harmony-panel.service",
            f"ipc ipc --path {config} call -- reminder ready",
            f"ipc ipc --path {config} call -- reminder open",
        ])
        self.assertEqual(list(self.root.glob("harmony-reminder-ipc.*")), [])

    def test_route_rejects_extra_args_and_opt_out_stays_legacy(self):
        self.prepare_route()
        log = self.root / "route-calls"
        result = subprocess.run([str(MENU), "reminder-set", "5"], env=self.env,
                                capture_output=True, text=True, timeout=3)
        self.assertEqual(result.returncode, 2)
        self.assertFalse(log.exists())
        self.executable("pgrep", '#!/bin/bash\necho legacy-pgrep >>"$HOME/route-calls"\nexit 1\n')
        self.executable("launch-walker", '#!/bin/bash\necho legacy-walker >>"$HOME/route-calls"\nexit 1\n')
        result = subprocess.run([str(MENU), "reminder"], env=self.env | {"HARMONY_REMINDER_NATIVE": "0"},
                                capture_output=True, text=True, timeout=3)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(log.read_text().splitlines(), ["legacy-pgrep", "legacy-walker"])

    def test_service_call_timeout_is_visible_without_success_notification(self):
        self.executable("systemd-run", "#!/bin/bash\nsleep 30\n")
        result = self.helper("5")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("timed out", result.stderr)
        self.assertEqual(self.calls(), [])


if __name__ == "__main__":
    unittest.main()

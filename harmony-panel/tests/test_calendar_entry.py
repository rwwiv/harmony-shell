"""Run the installed Calendar entry with fake-only lookup, never live IPC."""

import os
from pathlib import Path
import subprocess
import tempfile
import unittest


MENU = Path.home() / ".local/bin/harmony-menu"


class CalendarEntryTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory(prefix="calendar-entry-", dir="/tmp/opencode")
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.bin = self.root / "bin"
        self.bin.mkdir()
        self.log = self.root / "calls"
        self.env = {
            key: value for key, value in os.environ.items()
            if not key.startswith("HARMONY_")
            and key not in ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE")
        } | {
            "HOME": str(self.root), "PATH": str(self.bin),
            "XDG_RUNTIME_DIR": str(self.root), "CALLS": str(self.log),
            "ACK": "true", "STATUS": "0",
        }
        self.executable("quickshell", '''#!/bin/bash
printf 'ipc %s\\n' "$*" >>"$CALLS"
printf '%s\\n' "$ACK"
exit "$STATUS"
''')
        # Only the deadline primitive delegates outside this fake-only PATH.
        self.executable("timeout", '''#!/bin/bash
printf 'timeout %s\\n' "$*" >>"$CALLS"
exec /usr/bin/timeout "$@"
''')
        for name in ("walker", "launch-walker", "harmony-walker", "pgrep",
                     "systemctl", "python3", "harmony-launcher"):
            self.executable(name, '#!/bin/bash\nprintf "FORBIDDEN %s\\n" "$0" >>"$CALLS"\nexit 99\n')

    def executable(self, name, source):
        path = self.bin / name
        path.write_text(source)
        path.chmod(0o700)

    def calls(self):
        return self.log.read_text().splitlines() if self.log.exists() else []

    def run_menu(self, *arguments, **env):
        return subprocess.run([str(MENU), *(arguments or ("calendar",))],
                              env=self.env | env, capture_output=True, text=True, timeout=6)

    def assert_one_call(self):
        config = self.root / ".config/quickshell/panel.qml"
        self.assertEqual(self.calls(), [
            f"timeout --foreground --kill-after=1s 2s quickshell ipc --path {config} call -- calendar toggle",
            f"ipc ipc --path {config} call -- calendar toggle",
        ])

    def test_true_acknowledges_one_toggle_without_other_helpers(self):
        for alias in ("calendar", "CALENDAR"):
            with self.subTest(alias=alias):
                self.log.unlink(missing_ok=True)
                result = self.run_menu(alias)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(result.stderr, "")
                self.assert_one_call()

    def test_false_garbage_and_failed_ipc_never_retry_or_cold_start(self):
        for ack, status in (("false", "0"), ("", "0"), ("true extra", "0"),
                            ("true", "1"), ("true", "255"), ("true", "124")):
            with self.subTest(ack=ack, status=status):
                self.log.unlink(missing_ok=True)
                result = self.run_menu(ACK=ack, STATUS=status)
                self.assertEqual(result.returncode, 2, result.stderr)
                self.assertIn("not acknowledged" if status == "0" else
                              f"IPC failed or timed out (status {status})", result.stderr)
                self.assertIn("not retried", result.stderr)
                self.assert_one_call()

    def test_real_deadline_reaps_fake_client_without_replay(self):
        self.executable("quickshell", '''#!/bin/bash
printf 'ipc %s\\n' "$*" >>"$CALLS"
exec /usr/bin/sleep 60
''')
        result = self.run_menu()
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn("status 124", result.stderr)
        self.assertIn("IPC failed or timed out", result.stderr)
        self.assertIn("not retried", result.stderr)
        self.assert_one_call()

    def test_argument_rejected_before_any_command(self):
        result = self.run_menu("calendar", "unexpected")
        self.assertEqual(result.returncode, 2)
        self.assertIn("Usage: harmony-menu calendar", result.stderr)
        self.assertEqual(self.calls(), [])


if __name__ == "__main__":
    unittest.main()

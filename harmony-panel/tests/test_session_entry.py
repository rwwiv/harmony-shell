"""Exercise the shell entrypoint with fake IPC and service boundaries only."""

import os
from pathlib import Path
import shutil
import signal
import subprocess
import tempfile
import time
import unittest


MENU = Path.home() / ".local/bin/harmony-menu"
PANEL = Path(__file__).parents[1]


class SessionEntryTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory(prefix="session-entry-", dir="/tmp/opencode")
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.bin = self.root / "bin"
        self.bin.mkdir()
        self.config = self.root / ".config/quickshell/panel.qml"
        self.helpers = self.config.parent / "harmony-panel"
        self.helpers.mkdir(parents=True)
        shutil.copyfile(PANEL / "session_menu.py", self.helpers / "session_menu.py")
        self.log = self.root / "calls"
        self.env = os.environ | {
            "HOME": str(self.root), "XDG_RUNTIME_DIR": str(self.root),
            "PATH": f"{self.bin}:/usr/bin:/bin", "CALLS": str(self.log),
            "HARMONY_SESSION_FAST_PATH": "1", "PYTHONDONTWRITEBYTECODE": "1",
            "MODE": "warm", "ACK": "true", "STATUS": "0",
        }
        self.executable("quickshell", '''#!/bin/bash
printf 'ipc %s\n' "$*" >>"$CALLS"
if [[ $MODE == cold && ! -e $HOME/started ]]; then
  exit 255
fi
printf '%s\n' "$ACK"
exit "$STATUS"
''')
        self.executable("systemctl", '''#!/bin/bash
printf 'service %s\n' "$*" >>"$CALLS"
if [[ ${SERVICE_STATUS:-0} != 0 ]]; then exit "$SERVICE_STATUS"; fi
: >"$HOME/started"
''')
        self.executable("python3", '''#!/bin/bash
printf 'python %s\n' "$*" >>"$CALLS"
exec /usr/bin/python3 "$@"
''')
        for name in ("walker", "launch-walker", "harmony-walker", "pgrep"):
            self.executable(name, '#!/bin/bash\nprintf "FORBIDDEN %s\\n" "$0" >>"$CALLS"\nexit 99\n')

    def executable(self, name, content):
        path = self.bin / name
        path.write_text(content)
        path.chmod(0o700)

    def calls(self):
        return self.log.read_text().splitlines() if self.log.exists() else []

    def run_menu(self, *args, **env):
        return subprocess.run([str(MENU), *(args or ("system",))],
                              env=self.env | env, capture_output=True, text=True, timeout=10)

    def assert_clean(self):
        self.assertEqual(list(self.root.glob("harmony-session-ipc.*")), [])
        self.assertFalse(any(line.startswith("FORBIDDEN") for line in self.calls()))

    def test_warm_aliases_send_only_one_toggle_without_python_or_walker(self):
        for alias in ("system", "session", "SYSTEM"):
            with self.subTest(alias=alias):
                self.log.unlink(missing_ok=True)
                result = self.run_menu(alias)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(self.calls(), [f"ipc ipc --path {self.config} call -- session toggle"])
                self.assert_clean()

    def test_unavailable_255_uses_existing_cold_recovery(self):
        result = self.run_menu(MODE="cold")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.calls(), [
            f"ipc ipc --path {self.config} call -- session toggle",
            f"python -B {self.helpers}/session_menu.py open",
            f"ipc ipc --path {self.config} call -- session ready",
            "service --user start --no-block harmony-panel.service",
            f"ipc ipc --path {self.config} call -- session ready",
            f"ipc ipc --path {self.config} call -- session toggle",
        ])
        self.assert_clean()

    def test_opt_out_uses_existing_readiness_path(self):
        result = self.run_menu(HARMONY_SESSION_FAST_PATH="0")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(len(self.calls()), 3)
        self.assertTrue(self.calls()[0].startswith("python "))
        self.assertTrue(self.calls()[1].endswith("ready"))
        self.assertTrue(self.calls()[2].endswith("toggle"))
        self.assert_clean()

    def test_failed_service_start_does_not_retry_toggle(self):
        result = self.run_menu(MODE="cold", SERVICE_STATUS="7")
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertIn("exit status 7", result.stderr)
        self.assertEqual(sum(line.endswith("session toggle") for line in self.calls()), 1)
        self.assertFalse((self.root / "started").exists())
        self.assert_clean()

    def test_extra_arguments_fail_before_any_helper(self):
        for alias in ("system", "session"):
            result = self.run_menu(alias, "--unknown")
            self.assertEqual(result.returncode, 2)
            self.assertIn("Usage:", result.stderr)
        self.assertEqual(self.calls(), [])
        self.assert_clean()

    def test_bad_ack_and_ambiguous_failures_never_replay(self):
        for ack, status in [("", "0"), ("false", "0"), ("busy", "0"), ("true extra", "0"),
                            ("true", "1"), ("true", "124"), ("true", "137"), ("true", "127")]:
            with self.subTest(ack=ack, status=status):
                self.log.unlink(missing_ok=True)
                result = self.run_menu(ACK=ack, STATUS=status)
                self.assertEqual(result.returncode, 2)
                self.assertIn("not retried", result.stderr)
                self.assertEqual(len(self.calls()), 1)
                self.assert_clean()

    def test_timeout_and_pid_cancellation_reap_client_without_replay(self):
        self.executable("quickshell", '''#!/usr/bin/python3
import os, pathlib, signal, time
signal.signal(signal.SIGTERM, signal.SIG_IGN)
root = pathlib.Path(os.environ["HOME"])
pending = root / "pending"
pending.write_text(str(os.getpid()))
pending.rename(root / "pid")
time.sleep(60)
''')
        for signum in (None, signal.SIGTERM, signal.SIGHUP, signal.SIGINT):
            with self.subTest(signal=signum):
                marker = self.root / "pid"
                marker.unlink(missing_ok=True)
                process = subprocess.Popen([str(MENU), "system"], env=self.env,
                                           stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
                pid = None
                try:
                    deadline = time.monotonic() + 3
                    while not marker.exists() and time.monotonic() < deadline:
                        time.sleep(.01)
                    self.assertTrue(marker.exists(), "IPC client never started")
                    pid = int(marker.read_text())
                    if signum is not None:
                        process.send_signal(signum)
                    _, stderr = process.communicate(timeout=5)
                    self.assertEqual(process.returncode, 2 if signum is None else 130, stderr)
                    with self.assertRaises(ProcessLookupError):
                        os.kill(pid, 0)
                    self.assertEqual(self.calls(), [])
                    self.assert_clean()
                finally:
                    if process.poll() is None:
                        process.kill()
                        process.communicate(timeout=3)
                    if pid is not None:
                        try:
                            os.kill(pid, signal.SIGKILL)
                        except ProcessLookupError:
                            pass

    def test_real_quickshell_missing_private_instance_returns_255(self):
        result = subprocess.run(["/usr/bin/quickshell", "ipc", "--path", str(self.config),
                                 "call", "--", "session", "ready"],
                                env=self.env, capture_output=True, text=True, timeout=3)
        self.assertEqual(result.returncode, 255, result.stderr)


if __name__ == "__main__":
    unittest.main()

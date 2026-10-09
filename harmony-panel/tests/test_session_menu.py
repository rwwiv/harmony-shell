"""Only fake executable boundaries; never invoke desktop actions."""

import importlib.util
import json
import os
from pathlib import Path
import subprocess
import signal
import tempfile
import time
import unittest
from unittest.mock import patch

SPEC = importlib.util.spec_from_file_location(
    "session_menu", Path(__file__).parents[1] / "session_menu.py"
)
session = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(session)


class SessionTests(unittest.TestCase):
    def test_probe_missing_command_and_unknown_suspend(self):
        with patch.object(session, "suspend_available", side_effect=RuntimeError("offline")):
            result = session.probe(["harmony-nonexistent-session-test"])
        self.assertFalse(result["context"]["commands"]["harmony-nonexistent-session-test"])
        self.assertEqual(result["context"]["features"], {})
        self.assertEqual(result["error"], "offline")

    def test_arguments_are_literal(self):
        with tempfile.TemporaryDirectory(dir="/tmp/opencode") as directory:
            target = Path(directory) / "result"
            session.execute(["python3", "-c", "import sys; from pathlib import Path; Path(sys.argv[1]).write_text(sys.argv[2])", str(target), "$(false); 'quoted'"])
            self.assertEqual(target.read_text(), "$(false); 'quoted'")

    def test_failure_surfaces_stderr(self):
        with self.assertRaisesRegex(RuntimeError, "exited 7: fake failure"):
            session.execute(["python3", "-c", "import sys; print('fake failure', file=sys.stderr); sys.exit(7)"])

    def test_long_running_helper_is_bounded(self):
        with self.assertRaisesRegex(RuntimeError, "exited (124|137)"):
            session.execute(["python3", "-c", "import time; time.sleep(30)"], timeout=0.1)

    def test_launcher_deadline_survives_supervisor_kill(self):
        with tempfile.TemporaryDirectory(dir="/tmp/opencode") as directory:
            marker = Path(directory) / "pids"
            code = "import json,os,sys,time; from pathlib import Path; Path(sys.argv[1]).write_text(json.dumps([os.getpid(),os.getppid()])); time.sleep(30)"
            runner = "import sys; sys.path.insert(0, sys.argv[1]); import session_menu; session_menu.execute(['python3', '-c', sys.argv[2], sys.argv[3]], timeout=.3)"
            process = subprocess.Popen(["python3", "-B", "-c", runner, str(Path(__file__).parents[1]), code, str(marker)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            group = None
            try:
                deadline = time.monotonic() + 3
                while not marker.exists() and time.monotonic() < deadline:
                    time.sleep(.01)
                self.assertTrue(marker.exists())
                pid, group = json.loads(marker.read_text())
                process.kill()
                process.wait(timeout=2)

                def alive():
                    try:
                        return Path(f"/proc/{pid}/stat").read_text().split()[2] != "Z"
                    except FileNotFoundError:
                        return False

                deadline = time.monotonic() + 3
                while alive() and time.monotonic() < deadline:
                    time.sleep(.02)
                self.assertFalse(alive(), "Owned launcher survived its independent deadline")
            finally:
                if process.poll() is None:
                    process.kill()
                process.wait(timeout=2)
                if group is not None:
                    try:
                        os.killpg(group, signal.SIGKILL)
                    except ProcessLookupError:
                        pass

    def test_missing_executable(self):
        with self.assertRaisesRegex(RuntimeError, "Command unavailable"):
            session.execute(["harmony-nonexistent-session-test"])

    def test_suspend_rechecked_before_execution(self):
        with patch.object(session, "suspend_available", return_value=False), patch.object(session.subprocess, "Popen") as spawn:
            with self.assertRaisesRegex(RuntimeError, "Suspend is unavailable"):
                session.execute(["true"], needs_suspend=True)
            spawn.assert_not_called()

    def test_cold_start_and_single_toggle(self):
        calls = []
        ready = iter([False, False, True])

        def run(argv, **_kwargs):
            calls.append(argv)
            output = "true" if argv[-1] != "ready" or next(ready) else "false"
            return subprocess.CompletedProcess(argv, 0, output, "")

        with patch.object(session.subprocess, "run", side_effect=run), patch.object(session.time, "sleep"):
            session.open_menu()
        self.assertEqual(sum(argv[-1] == "toggle" for argv in calls), 1)
        self.assertEqual(sum(argv[0] == "systemctl" for argv in calls), 1)

    def test_ready_instance_not_started_again(self):
        with patch.object(session.subprocess, "run", return_value=subprocess.CompletedProcess([], 0, "true\n", "")) as run:
            session.open_menu()
        self.assertEqual([call.args[0][-1] for call in run.call_args_list], ["ready", "toggle"])

    def test_failed_cold_start_never_toggles(self):
        with patch.object(session.subprocess, "run", side_effect=[subprocess.CompletedProcess([], 1, "", ""), subprocess.CalledProcessError(1, "fake systemctl")]) as run:
            with self.assertRaises(subprocess.CalledProcessError):
                session.open_menu()
        self.assertFalse(any(call.args[0][-1] == "toggle" for call in run.call_args_list))

    def test_cli_aliases_bypass_walker(self):
        with tempfile.TemporaryDirectory(dir="/tmp/opencode") as directory:
            root = Path(directory)
            fake = root / "python3"
            fake.write_text('#!/bin/sh\nprintf "%s\\n" "$@"\n')
            fake.chmod(0o755)
            for alias in ["system", "session"]:
                result = subprocess.run(["/bin/bash", str(Path.home() / ".local/bin/harmony-menu"), alias], env=os.environ | {"HOME": directory, "PATH": directory, "HARMONY_SESSION_FAST_PATH": "0"}, capture_output=True, text=True, timeout=3)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(result.stdout.splitlines(), ["-B", directory + "/.config/quickshell/harmony-panel/session_menu.py", "open"])


if __name__ == "__main__":
    unittest.main()

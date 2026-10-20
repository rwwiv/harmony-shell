"""Only fake executable boundaries; never invoke desktop actions."""

import importlib.util
import contextlib
import io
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

    def test_command_exit_reports_structured_reason(self):
        with self.assertRaisesRegex(session.SessionError, "python3 exited 7") as error:
            session.execute(["python3", "-c", "import sys; print('fake failure', file=sys.stderr); sys.exit(7)"])
        self.assertEqual(error.exception.code, "exit")
        self.assertEqual(error.exception.detail, "python3 exited 7")
        self.assertIn("fake failure", str(error.exception))

    def test_long_running_helper_is_bounded(self):
        with self.assertRaisesRegex(session.SessionError, "exited (124|137)") as error:
            session.execute(["python3", "-c", "import time; time.sleep(30)"], timeout=0.1)
        self.assertEqual(error.exception.code, "timeout")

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
        with self.assertRaisesRegex(session.SessionError, "harmony-nonexistent-session-test") as error:
            session.execute(["harmony-nonexistent-session-test"])
        self.assertEqual(error.exception.code, "command-missing")
        self.assertEqual(str(error.exception), "Command unavailable: harmony-nonexistent-session-test")

    def test_suspend_rechecked_before_execution(self):
        with patch.object(session, "suspend_available", return_value="no"), patch.object(session.subprocess, "Popen") as spawn:
            with self.assertRaisesRegex(session.SessionError, "no") as error:
                session.execute(["true"], needs_suspend=True)
            spawn.assert_not_called()
        self.assertEqual(error.exception.code, "suspend-unsupported")

    def test_run_failure_codes_are_single_json_lines(self):
        cases = [("command-missing", "system-lock"), ("suspend-unsupported", "no"),
                 ("suspend-blocked", "inhibited"), ("suspend-check-failed", "offline"),
                 ("suspend-inhibited", "Editor: unsaved work"), ("exit", "system-reboot exited 1"),
                 ("timeout", "system-lock exited 124")]
        for code, detail in cases:
            with self.subTest(code=code), patch.object(session.sys, "argv", ["session_menu.py", "run", '["fake"]', ""]), patch.object(session, "execute", side_effect=session.SessionError(code, detail)):
                stderr = io.StringIO()
                with contextlib.redirect_stderr(stderr):
                    self.assertEqual(session.main(), 1)
                self.assertEqual(stderr.getvalue().splitlines(), [json.dumps({"code": code, "detail": detail})])

    def test_run_boundary_emits_json_without_plaintext_or_stdout(self):
        cases = [(["harmony-nonexistent-session-test"], "command-missing", "harmony-nonexistent-session-test"),
                 (["python3", "-c", "import sys; print('fake failure', file=sys.stderr); sys.exit(7)"], "exit", "python3 exited 7")]
        for argv, code, detail in cases:
            with self.subTest(code=code):
                result = subprocess.run(
                    ["python3", "-B", str(Path(__file__).parents[1] / "session_menu.py"),
                     "run", json.dumps(argv), ""],
                    capture_output=True, text=True, timeout=3, check=False,
                )
                self.assertEqual(result.returncode, 1)
                self.assertEqual(result.stdout, "")
                self.assertEqual(len(result.stderr.splitlines()), 1)
                self.assertEqual(json.loads(result.stderr), {"code": code, "detail": detail})

    def test_suspend_answers_preserve_blocked_and_authorization(self):
        for answer in ("yes", "challenge", "no", "na", "inhibited", "inhibitor-blocked", "challenge-inhibitor-blocked"):
            with self.subTest(answer=answer), patch.object(session.subprocess, "run", return_value=subprocess.CompletedProcess([], 0, f's "{answer}"\n', "")) as run:
                self.assertEqual(session.suspend_available(), answer)
                self.assertEqual(run.call_args.kwargs["timeout"], 3)
                with patch.object(session.subprocess, "Popen") as spawn:
                    if answer in ("yes", "challenge"):
                        spawn.return_value.wait.return_value = 0
                        session.execute(["true"], needs_suspend=True)
                        spawn.assert_called_once()
                    else:
                        with self.assertRaises(session.SessionError) as error:
                            session.execute(["true"], needs_suspend=True)
                        self.assertEqual(error.exception.code, "suspend-unsupported" if answer in ("no", "na") else "suspend-blocked")
                        spawn.assert_not_called()

    def test_suspend_check_failure_never_dispatches(self):
        for result in (subprocess.CompletedProcess([], 1, "", "offline"), subprocess.CompletedProcess([], 0, 's "unexpected"', ""), subprocess.TimeoutExpired("fake", 3)):
            kwargs = {"side_effect": result} if isinstance(result, Exception) else {"return_value": result}
            with self.subTest(result=result), patch.object(session.subprocess, "run", **kwargs), patch.object(session.subprocess, "Popen") as spawn:
                with self.assertRaises(session.SessionError) as error:
                    session.execute(["true"], needs_suspend=True)
                self.assertEqual(error.exception.code, "suspend-check-failed")
                spawn.assert_not_called()

    def test_inhibitor_parse_and_unparsable_fallback(self):
        for message, code, detail in [('Operation inhibited by "Editor" (PID 123), reason is "unsaved work".', "suspend-inhibited", "Editor: unsaved work"), ("Suspend refused", "exit", "true exited 1")]:
            def spawn(_argv, **kwargs):
                kwargs["stderr"].write(message.encode())
                child = unittest.mock.Mock()
                child.wait.return_value = 1
                return child
            with self.subTest(message=message), patch.object(session, "suspend_available", return_value="yes"), patch.object(session.subprocess, "Popen", side_effect=spawn):
                with self.assertRaises(session.SessionError) as error:
                    session.execute(["true"], needs_suspend=True)
                self.assertEqual(error.exception.code, code)
                self.assertEqual(error.exception.detail, detail)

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
        for call in run.call_args_list:
            self.assertEqual(call.args[0][:6], ["quickshell", "ipc", "--path", str(Path.home() / ".config/quickshell/panel.qml"), "call", "--"])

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

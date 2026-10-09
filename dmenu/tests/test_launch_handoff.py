"""No GUI: descendants must survive the launcher's QProcess pipe closure."""

import ctypes
import os
from pathlib import Path
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest


CONFIG = Path(__file__).resolve().parents[1]


@unittest.skipUnless(shutil.which("systemd-cat") and Path("/run/systemd/journal/stdout").exists(), "systemd journal stream unavailable")
class LaunchHandoffTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory(prefix="harmony-handoff-", dir="/tmp/opencode")
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        # Adopt and reap only our fixture's orphan after GTK's handoff exits.
        self.libc = ctypes.CDLL(None, use_errno=True)
        previous = ctypes.c_int()
        self.assertEqual(self.libc.prctl(37, ctypes.byref(previous), 0, 0, 0), 0)
        self.assertEqual(self.libc.prctl(36, 1, 0, 0, 0), 0)
        self.addCleanup(self.libc.prctl, 36, previous.value, 0, 0, 0)
        self.fixture = self.root / "fixture.py"
        self.fixture.write_text(
            "import os, pathlib, signal, sys, time\n"
            f"root = pathlib.Path({str(self.root)!r})\n"
            "signal.signal(signal.SIGPIPE, signal.SIG_DFL)\n"
            "(root / 'pid').write_text(str(os.getpid()))\n"
            "deadline = time.monotonic() + 10\n"
            "while not (root / 'release').exists():\n"
            "    if time.monotonic() > deadline: sys.exit(9)\n"
            "    time.sleep(.01)\n"
            "os.write(1, b'harmony fixture stdout after handoff\\n')\n"
            "os.write(2, b'harmony fixture stderr after handoff\\n')\n"
            "(root / 'finished').write_text(os.getcwd())\n"
        )
        self.bin = self.root / "bin"
        self.bin.mkdir()
        self.write_command("uwsm-app", "import os, sys\nargs = sys.argv[sys.argv.index('--') + 1:]\nos.execvp(args[0], args)\n")
        for name in ("gtk-launch", "gio"):
            self.write_command(name, f"import os, subprocess\nsubprocess.Popen([{sys.executable!r}, {str(self.fixture)!r}])\nos._exit(0)\n")
        self.env = os.environ | {
            "PATH": str(self.bin) + os.pathsep + os.environ["PATH"],
            "PYTHONDONTWRITEBYTECODE": "1",
        }

    def write_command(self, name, body):
        command = self.bin / name
        command.write_text(f"#!{sys.executable}\n" + body)
        command.chmod(0o700)

    def wait_for_pid(self):
        deadline = time.monotonic() + 5
        while not (self.root / "pid").exists() and time.monotonic() < deadline:
            time.sleep(.01)
        self.assertTrue((self.root / "pid").exists(), "fixture did not start")
        return int((self.root / "pid").read_text())

    def assert_survives_handoff(self, action, target, interrupt=False):
        command = [sys.executable, str(CONFIG / "launcher_entry.py"), action, target]
        pid = None
        try:
            with subprocess.Popen(command, env=self.env, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE) as helper:
                try:
                    pid = self.wait_for_pid()
                    if interrupt:
                        helper.send_signal(signal.SIGTERM)
                    self.assertEqual(helper.wait(timeout=5), 130 if interrupt else 0)
                finally:
                    if helper.poll() is None:
                        helper.kill()
                        helper.wait()
            # QProcess closes these pipes when its direct child exits. Only now
            # allow the app to emit output, eliminating timing-dependent success.
            (self.root / "release").touch()
            deadline = time.monotonic() + 5
            while time.monotonic() < deadline:
                reaped, status = os.waitpid(pid, os.WNOHANG)
                if reaped:
                    pid = None
                    self.assertEqual(os.waitstatus_to_exitcode(status), 0, "application died after successful handoff")
                    self.assertTrue((self.root / "finished").exists())
                    return
                time.sleep(.01)
            self.fail("fixture did not exit")
        finally:
            (self.root / "release").touch()
            if pid is not None:
                os.kill(pid, signal.SIGKILL)
                os.waitpid(pid, 0)

    def test_application_output_survives_helper_pipe_closure(self):
        self.assert_survives_handoff("--launch-app", "org.harmony.HandoffFixture")

    def test_file_handler_output_survives_helper_pipe_closure(self):
        self.assert_survives_handoff("--open-file", str(self.root / "document.txt"))

    def test_cancelling_handoff_reaps_helper_without_killing_started_application(self):
        self.write_command("gtk-launch", f"import subprocess, time\nsubprocess.Popen([{sys.executable!r}, {str(self.fixture)!r}])\ntime.sleep(30)\n")
        self.assert_survives_handoff("--launch-app", "org.harmony.HandoffFixture", interrupt=True)

    def test_desktop_handoff_failure_reports_status_and_journal_without_retry(self):
        attempts = self.root / "attempts"
        self.write_command("gtk-launch", f"import pathlib, sys\nwith pathlib.Path({str(attempts)!r}).open('a') as output: output.write('attempt\\n')\nprint('fixture launch rejected', file=sys.stderr)\nsys.exit(23)\n")
        result = subprocess.run(
            [sys.executable, str(CONFIG / "launcher_entry.py"), "--launch-app", "org.harmony.HandoffFixture"],
            env=self.env, capture_output=True, text=True, timeout=5,
        )
        self.assertEqual(result.returncode, 2)
        self.assertIn("status 23", result.stderr)
        self.assertIn("journalctl --user -t harmony-launcher", result.stderr)
        self.assertEqual(attempts.read_text(), "attempt\n")

    @unittest.skipUnless(os.environ.get("HARMONY_TEST_REAL_HANDOFF") == "1", "opt-in installed UWSM/GTK fixture")
    def test_installed_uwsm_gtk_desktop_handoff_survives_pipe_closure(self):
        # Never restart the live daemon or let the fixture appear in its catalogue.
        runtime = Path(os.environ["XDG_RUNTIME_DIR"])
        self.assertTrue((runtime / "uwsm-app-daemon-in").is_fifo())
        self.assertTrue((runtime / "uwsm-app-daemon-out").is_fifo())
        result = subprocess.run(["systemctl", "--user", "is-active", "wayland-wm-app-daemon.service"], capture_output=True, timeout=5)
        self.assertEqual(result.returncode, 0)
        applications = self.root / "applications"
        applications.mkdir()
        desktop = applications / "org.harmony.HandoffFixture.desktop"
        desktop.write_text(
            "[Desktop Entry]\nType=Application\nName=Harmony handoff fixture\n"
            f"Exec={sys.executable} {self.fixture} %c %k %f\n"
            f"Path={self.root}\nTerminal=false\n"
        )
        self.env.update(PATH=os.environ["PATH"], XDG_DATA_HOME=str(self.root))
        self.assert_survives_handoff("--launch-app", desktop.stem)
        self.assertEqual((self.root / "finished").read_text(), str(self.root))


if __name__ == "__main__":
    unittest.main()

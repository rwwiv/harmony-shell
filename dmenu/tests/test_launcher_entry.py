import importlib.util
import json
import os
import signal
from pathlib import Path
import subprocess
import tempfile
import time
import unittest


LAUNCHER = Path.home() / ".local/bin/harmony-launcher"
CONFIG_SUFFIX = Path(".config/quickshell/dmenu")
MODULE = Path.home() / ".config/quickshell/dmenu/launcher_cli.py"
spec = importlib.util.spec_from_file_location("launcher_cli", MODULE)
assert spec is not None
cli = importlib.util.module_from_spec(spec)
assert spec.loader is not None
spec.loader.exec_module(cli)


class LauncherEntryTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory(prefix="harmony-launcher-test-", dir="/tmp/opencode")
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.home = self.root / "home"
        self.bin = self.root / "bin"
        self.home.joinpath(CONFIG_SUFFIX).mkdir(parents=True)
        self.bin.mkdir()
        self.timeout_log = self.root / "timeout.json"
        self.ipc_log = self.root / "ipc.json"
        self.python_log = self.root / "python.json"
        self.write_executable("python3", """#!/usr/bin/python3
import json, os, sys
from pathlib import Path
with Path(os.environ["FAKE_PYTHON_LOG"]).open("a") as log:
    print(json.dumps(sys.argv[1:], ensure_ascii=False), file=log)
sys.exit(int(os.environ.get("FAKE_PYTHON_STATUS", "0")))
""")
        self.write_executable("quickshell", """#!/usr/bin/python3
import json, os, sys
from pathlib import Path
Path(os.environ["FAKE_IPC_LOG"]).write_text(json.dumps(sys.argv[1:], ensure_ascii=False))
print(os.environ.get("FAKE_IPC_RESPONSE", "opened"))
sys.exit(int(os.environ.get("FAKE_IPC_STATUS", "0")))
""")

    def write_executable(self, name, content):
        path = self.bin / name
        path.write_text(content)
        path.chmod(0o700)

    def environment(self, **overrides):
        return os.environ | {
            "HOME": str(self.home),
            "XDG_RUNTIME_DIR": str(self.root),
            "QS_LAUNCHER_FAST_PATH": "1",
            "PATH": str(self.bin) + os.pathsep + os.environ["PATH"],
            "FAKE_TIMEOUT_LOG": str(self.timeout_log),
            "FAKE_IPC_LOG": str(self.ipc_log),
            "FAKE_PYTHON_LOG": str(self.python_log),
            "PYTHONDONTWRITEBYTECODE": "1",
        } | overrides

    def run_launcher(self, args=(), **environment):
        return subprocess.run(
            [str(LAUNCHER), *args],
            env=self.environment(**environment),
            capture_output=True,
            text=True,
            timeout=5,
        )

    def install_timeout_fake(self):
        self.write_executable("timeout", """#!/usr/bin/python3
import json, os, sys
from pathlib import Path
Path(os.environ["FAKE_TIMEOUT_LOG"]).write_text(json.dumps(sys.argv[1:], ensure_ascii=False))
response = os.environ.get("FAKE_TIMEOUT_RESPONSE")
if response is not None:
    print(response)
sys.exit(int(os.environ.get("FAKE_TIMEOUT_STATUS", "0")))
""")

    def python_invocations(self):
        return [json.loads(line) for line in self.python_log.read_text().splitlines()]

    def test_fast_path_acknowledgements_use_default_parser_options(self):
        expected = cli.parse_launcher_args([])
        expected_options = {
            "width": expected.width,
            "minHeight": expected.minheight,
            "maxHeight": expected.maxheight,
            "prompt": expected.prompt,
        }
        for name, acknowledgement in (("opened", "opened"), ("closed", "closed\n")):
            with self.subTest(name=name):
                result = self.run_launcher(FAKE_IPC_RESPONSE=acknowledgement)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertFalse(self.python_log.exists(), "fast path started Python")
                invocation = json.loads(self.ipc_log.read_text())
                self.assertEqual(invocation[:6], ["ipc", "--path", str(self.home / CONFIG_SUFFIX / "Launcher.qml"), "call", "launcher", "toggle"])
                self.assertEqual(json.loads(invocation[6]), expected_options)

    def test_explicit_arguments_delegate_to_python_without_rewriting(self):
        arguments = ("--prompt", "π search with spaces", "--width", "700")
        result = self.run_launcher(arguments)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse(self.ipc_log.exists(), "explicit arguments used IPC fast path")
        self.assertEqual(
            self.python_invocations(),
            [["-B", str(self.home / CONFIG_SUFFIX / "launcher_entry.py"), *arguments]],
        )

    def test_fast_path_can_be_disabled(self):
        result = self.run_launcher(QS_LAUNCHER_FAST_PATH="0")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse(self.ipc_log.exists(), "disabled fast path called IPC")
        self.assertEqual(
            self.python_invocations(),
            [["-B", str(self.home / CONFIG_SUFFIX / "launcher_entry.py")]],
        )

    def test_unavailable_ipc_recovers_through_python_once(self):
        self.install_timeout_fake()
        for status in ("1", "255"):
            with self.subTest(status=status):
                self.python_log.unlink(missing_ok=True)
                result = self.run_launcher(FAKE_TIMEOUT_STATUS=status)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(self.python_invocations(), [["-B", str(self.home / CONFIG_SUFFIX / "launcher_entry.py")]])
                self.assertEqual(len(json.loads(self.timeout_log.read_text())), 11)
                self.assertEqual(list(self.root.glob("harmony-launcher-ipc.*")), [])

    def test_pid_targeted_cancellation_reaps_ipc_without_replay(self):
        self.write_executable("quickshell", '''#!/usr/bin/python3
import os, signal, sys, time
from pathlib import Path
marker = Path(os.environ["FAKE_IPC_LOG"])
def cancel(signum, frame):
    marker.with_suffix(".cancelled").write_text("cancelled")
    sys.exit(0)
signal.signal(signal.SIGTERM, cancel)
pending = marker.with_suffix(".pending")
pending.write_text(str(os.getpid()))
pending.replace(marker)
time.sleep(60)
''')
        for signum in (signal.SIGTERM, signal.SIGHUP):
            with self.subTest(signal=signum):
                self.ipc_log.unlink(missing_ok=True)
                cancelled = self.ipc_log.with_suffix(".cancelled")
                cancelled.unlink(missing_ok=True)
                with subprocess.Popen([str(LAUNCHER)], env=self.environment(), stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True) as process:
                    try:
                        deadline = time.monotonic() + 3
                        while not self.ipc_log.exists() and time.monotonic() < deadline:
                            time.sleep(0.01)
                        self.assertTrue(self.ipc_log.exists(), "IPC client never started")
                        pid = int(self.ipc_log.read_text())
                        process.send_signal(signum)
                        stdout, stderr = process.communicate(timeout=5)
                        self.assertEqual(process.returncode, 130, stderr)
                        self.assertEqual(stdout, "")
                        self.assertTrue(cancelled.exists(), "IPC client did not receive cancellation")
                        with self.assertRaises(ProcessLookupError):
                            os.kill(pid, 0)
                        self.assertFalse(self.python_log.exists())
                        self.assertEqual(list(self.root.glob("harmony-launcher-ipc.*")), [])
                    finally:
                        if process.poll() is None:
                            process.terminate()
                            process.communicate(timeout=5)

    def test_unacknowledged_ipc_is_not_replayed(self):
        self.install_timeout_fake()
        for name, response in (("missing", ""), ("unexpected", "busy")):
            with self.subTest(name=name):
                self.python_log.unlink(missing_ok=True)
                result = self.run_launcher(FAKE_TIMEOUT_STATUS="0", FAKE_TIMEOUT_RESPONSE=response)
                self.assertEqual(result.returncode, 2)
                self.assertIn("not acknowledged; not retried", result.stderr)
                self.assertFalse(self.python_log.exists(), "unacknowledged IPC replayed through Python")

    def test_terminal_timeout_failures_are_not_replayed(self):
        self.install_timeout_fake()
        cases = (("timeout", "124"), ("killed", "137"), ("signal", "143"), ("missing executable", "127"))
        for name, status in cases:
            with self.subTest(name=name):
                self.python_log.unlink(missing_ok=True)
                result = self.run_launcher(FAKE_TIMEOUT_STATUS=status)
                self.assertEqual(result.returncode, 2)
                self.assertIn(f"status {status}", result.stderr)
                self.assertFalse(self.python_log.exists(), "terminal failure replayed through Python")

    def test_cancellation_returns_130_without_replay(self):
        self.install_timeout_fake()
        result = self.run_launcher(FAKE_TIMEOUT_STATUS="130")
        self.assertEqual(result.returncode, 130, result.stderr)
        self.assertFalse(self.python_log.exists(), "cancelled IPC replayed through Python")

    def test_real_timeout_runs_nonhanging_ipc_with_bounded_invocation(self):
        result = self.run_launcher(FAKE_IPC_RESPONSE="opened")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse(self.python_log.exists(), "real timeout smoke started Python")
        self.assertEqual(
            json.loads(self.ipc_log.read_text()),
            ["ipc", "--path", str(self.home / CONFIG_SUFFIX / "Launcher.qml"), "call", "launcher", "toggle", '{"width":644,"minHeight":350,"maxHeight":350,"prompt":"Search…"}'],
        )

    def test_timeout_wrapper_has_own_two_second_limit_and_one_second_kill_after(self):
        self.install_timeout_fake()
        result = self.run_launcher(FAKE_TIMEOUT_STATUS="1")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            json.loads(self.timeout_log.read_text()),
            ["--foreground", "--kill-after=1s", "2s", "quickshell", "ipc", "--path", str(self.home / CONFIG_SUFFIX / "Launcher.qml"), "call", "launcher", "toggle", '{"width":644,"minHeight":350,"maxHeight":350,"prompt":"Search…"}'],
        )


if __name__ == "__main__":
    unittest.main()

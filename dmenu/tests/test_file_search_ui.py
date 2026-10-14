"""Windowless lifecycle coverage for FileSearch.qml using a private fake helper."""

import contextlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time
import unittest


class FileSearchUiTests(unittest.TestCase):
    @unittest.skipUnless(shutil.which("quickshell"), "quickshell is not installed")
    def test_file_search_lifecycle_uses_only_the_private_fake_helper(self):
        self.run_lifecycle(content=False)

    @unittest.skipUnless(shutil.which("quickshell"), "quickshell is not installed")
    def test_content_search_debounce_modes_cancellation_and_stale_responses(self):
        self.run_lifecycle(content=True)

    def run_lifecycle(self, *, content):
        tests = Path(__file__).parent
        with contextlib.ExitStack() as stack:
            directory = stack.enter_context(tempfile.TemporaryDirectory(
                prefix="qs-file-search-test-", dir="/tmp/opencode" if Path("/tmp/opencode").is_dir() else None,
            ))
            root = Path(directory)
            helper = root / "harmony-launcher"
            log = root / "helper.log"
            helper.write_text(
                f"#!{sys.executable}\n"
                "import json, os, signal, sys, time\n"
                "request = json.loads(sys.stdin.readline())\n"
                "query = request['query']\n"
                "calculator = '--calculate' in sys.argv\n"
                "log = os.environ['FILE_SEARCH_TEST_LOG']; lock = log + '.lock'\n"
                "try: descriptor = os.open(lock, os.O_CREAT | os.O_EXCL | os.O_WRONLY)\n"
                "except FileExistsError:\n"
                "  with open(log, 'a') as stream: stream.write('OVERLAP ' + query + '\\n')\n"
                "  descriptor = None\n"
                "def cleanup(*_):\n"
                "  raise SystemExit\n"
                "signal.signal(signal.SIGTERM, cleanup)\n"
                "try:\n"
                "  with open(log, 'a') as stream: stream.write(('calculate ' if calculator else 'start ') + query + '\\n')\n"
                "  if query == 'slow': time.sleep(2)\n"
                "  if query == 'bad': print('not json')\n"
                "  elif calculator and query == 'not math': print(json.dumps({'status':'invalid', 'rows':[]}))\n"
                "  elif calculator: print(json.dumps({'status':'ok', 'rows':[{'value':'42'}]}))\n"
                "  else: print(json.dumps({'status':'ok', 'rows':[{'name':query, 'path':'/fixture/' + query, 'uri':'file:///fixture/' + query}]}))\n"
                "finally:\n"
                "  if descriptor is not None:\n"
                "    os.close(descriptor); os.unlink(lock)\n",
                encoding="utf-8",
            )
            helper.chmod(0o700)
            shutil.copyfile(tests.parent / "FileSearch.qml", root / "FileSearch.qml")
            shutil.copyfile(tests.parent / "CalculatorSearch.qml", root / "CalculatorSearch.qml")
            shutil.copyfile(tests.parent / "QueryProvider.qml", root / "QueryProvider.qml")
            shutil.copyfile(tests.parent / "SearchMode.js", root / "SearchMode.js")
            shutil.copyfile(tests.parent / "MathQuery.js", root / "MathQuery.js")
            (root / "shell.qml").write_text(
                "import QtQuick\nimport Quickshell\nimport Quickshell.Io\n"
                'import "SearchMode.js" as SearchMode\n'
                "Scope {\n"
                f"  FileSearch {{ id: search; content: {str(content).lower()} }}\n"
                "  CalculatorSearch { id: calculator }\n"
                "  IpcHandler {\n"
                "    target: 'file-search-test'\n"
                "    function ping(): string { return 'ready' }\n"
                "    function configure(active: bool, query: string): string { search.active = active; search.query = query; return 'ok' }\n"
                "    function configureMode(mode: string, query: string): string { const route = SearchMode.resolve(query, mode); search.active = route.files; search.query = route.query; return 'ok' }\n"
                "    function staleResponse(): string { search.acceptResponse(search.generation - 1, search.query, JSON.stringify({status:'ok', rows:[{name:'stale',path:'/fixture/stale',uri:'file:///fixture/stale'}]})); return 'ok' }\n"
                "    function state(): string { return JSON.stringify({active: search.active, busy: search.busy, status: search.status, resultQuery: search.resultQuery, rows: search.rows}) }\n"
                "    function configureCalculator(active: bool, query: string): string { calculator.active = active; calculator.query = query; return 'ok' }\n"
                "    function calculatorState(): string { return JSON.stringify({active: calculator.active, busy: calculator.busy, status: calculator.status, resultQuery: calculator.resultQuery, rows: calculator.rows}) }\n"
                "    function quit(): string { Qt.callLater(Qt.quit); return 'stopping' }\n"
                "  }\n}\n",
                encoding="utf-8",
            )
            environment = os.environ | {
                "PATH": str(root) + os.pathsep + os.environ["PATH"],
                "FILE_SEARCH_TEST_LOG": str(log),
                "QT_QPA_PLATFORM": "offscreen",
                "QT_QUICK_BACKEND": "software",
                "XDG_RUNTIME_DIR": str(root),
                "PYTHONDONTWRITEBYTECODE": "1",
            }
            process = subprocess.Popen(["quickshell", "--path", str(root / "shell.qml")], env=environment, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
            # Stop the fixture before deleting its runtime/config directory;
            # otherwise Quickshell recreates its logs during late shutdown.
            stack.callback(self._stop, process, root, environment)
            time.sleep(0.1)
            if process.poll() is not None:
                stdout, stderr = process.communicate()
                self.fail("windowless FileSearch fixture did not start: " + stdout + stderr)
            self._wait_for(lambda: self._ipc(root, environment, "ping") == "ready")
            self.assertFalse(log.exists(), "startup must not invoke providers")
            if content:
                self._ipc(root, environment, "configure", "true", "abandoned")
                time.sleep(0.2)
                self.assertFalse(log.exists(), "content ran before debounce")
                self._ipc(root, environment, "configure", "true", "replacement")
                time.sleep(0.2)
                self.assertFalse(log.exists(), "typing did not restart debounce")
                self._ipc(root, environment, "configure", "false", "replacement")
                time.sleep(0.65)
                self.assertFalse(log.exists(), "closing did not cancel pending content")
                for mode, query in (("auto", "1+1"), ("apps", "alpha"), ("files", ""), ("files", "x")):
                    self._ipc(root, environment, "configureMode", mode, query)
                    time.sleep(0.65)
                    self.assertFalse(log.exists(), "inactive/short query invoked content")
            self.assertEqual(self._ipc(root, environment, "configure", "true", "alpha"), "ok")
            self._wait_for(lambda: self._state(root, environment)["status"] == "ok")
            self.assertEqual(self._state(root, environment)["rows"], [{"name": "alpha", "path": "/fixture/alpha", "uri": "file:///fixture/alpha"}])
            self._ipc(root, environment, "staleResponse")
            self.assertEqual(self._state(root, environment)["rows"][0]["path"], "/fixture/alpha")

            self.assertEqual(self._ipc(root, environment, "configure", "true", "slow"), "ok")
            self._wait_for(lambda: self._state(root, environment)["busy"])
            # Busy admits the process; the fake helper's start record proves
            # it is running with cleanup installed before we cancel it.
            self._wait_for(lambda: log.read_text(encoding="utf-8").splitlines() == ["start alpha", "start slow"])
            self.assertEqual(self._ipc(root, environment, "configure", "true", "alpha"), "ok")
            self._wait_for(lambda: self._state(root, environment)["status"] == "ok" and self._state(root, environment)["resultQuery"] == "alpha")
            self.assertEqual(self._state(root, environment)["rows"][0]["path"], "/fixture/alpha")

            self.assertEqual(self._ipc(root, environment, "configure", "true", "slow"), "ok")
            self._wait_for(lambda: self._state(root, environment)["busy"])
            self._wait_for(lambda: log.read_text(encoding="utf-8").splitlines() == ["start alpha", "start slow", "start alpha", "start slow"])
            self.assertEqual(self._ipc(root, environment, "configure", "false", "slow"), "ok")
            self._wait_for(lambda: not self._state(root, environment)["busy"])
            hidden = self._state(root, environment)
            self.assertEqual((hidden["status"], hidden["rows"], hidden["resultQuery"]), ("idle", [], ""))
            self._ipc(root, environment, "staleResponse")
            self.assertEqual(self._state(root, environment)["rows"], [])

            self.assertEqual(self._ipc(root, environment, "configure", "true", "bad"), "ok")
            self._wait_for(lambda: self._state(root, environment)["status"] == "error")
            self.assertFalse(self._state(root, environment)["busy"])
            self.assertEqual(log.read_text(encoding="utf-8").splitlines(), ["start alpha", "start slow", "start alpha", "start slow", "start bad"])

            self.assertEqual(self._ipc(root, environment, "configureCalculator", "true", "not math"), "ok")
            self._wait_for(lambda: self._calculator_state(root, environment)["status"] == "invalid")
            invalid = self._calculator_state(root, environment)
            self.assertEqual((invalid["rows"], invalid["resultQuery"]), ([], "not math"))

            self.assertEqual(self._ipc(root, environment, "configureCalculator", "true", "slow"), "ok")
            self._wait_for(lambda: self._calculator_state(root, environment)["busy"])
            self.assertEqual(self._ipc(root, environment, "configureCalculator", "true", "1+1"), "ok")
            self._wait_for(lambda: self._calculator_state(root, environment)["status"] == "ok" and self._calculator_state(root, environment)["resultQuery"] == "1+1")
            self.assertEqual(self._calculator_state(root, environment)["rows"], [{"value": "42"}])

            self.assertEqual(self._ipc(root, environment, "configureCalculator", "true", "slow"), "ok")
            self._wait_for(lambda: self._calculator_state(root, environment)["busy"])
            self.assertEqual(self._ipc(root, environment, "configureCalculator", "false", "slow"), "ok")
            self._wait_for(lambda: not self._calculator_state(root, environment)["busy"])
            hidden_calculator = self._calculator_state(root, environment)
            self.assertEqual((hidden_calculator["status"], hidden_calculator["rows"], hidden_calculator["resultQuery"]), ("idle", [], ""))

    def _ipc(self, root, environment, method, *arguments):
        result = subprocess.run(["quickshell", "ipc", "--path", str(root / "shell.qml"), "call", "file-search-test", method, *arguments], env=environment, capture_output=True, text=True, timeout=2)
        return result.stdout.strip() if result.returncode == 0 else ""

    def _state(self, root, environment):
        return json.loads(self._ipc(root, environment, "state"))

    def _calculator_state(self, root, environment):
        return json.loads(self._ipc(root, environment, "calculatorState"))

    def _wait_for(self, predicate, timeout=3):
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            if predicate():
                return
            time.sleep(0.025)
        self.fail("condition did not become true")

    def _stop(self, process, root, environment):
        if process.poll() is None:
            self._ipc(root, environment, "quit")
            try:
                process.wait(timeout=3)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()
        if process.stdout:
            process.stdout.close()
        if process.stderr:
            process.stderr.close()


if __name__ == "__main__":
    unittest.main()

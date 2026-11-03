"""PortalProbe's real QML state machine with fake modules and an injected process."""

import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


class PortalProbeBackendTests(unittest.TestCase):
    def test_state_machine_without_native_services(self):
        panel = Path(__file__).resolve().parent.parent
        with tempfile.TemporaryDirectory(prefix="portal-probe-", dir="/tmp/opencode") as directory:
            root = Path(directory)
            tests = root / "tests"
            tests.mkdir()
            for name in ["PortalProbe.qml", "PortalProbe.js"]:
                (root / name).symlink_to(panel / name)
            shutil.copyfile(panel / "tests/PortalProbeTest.qml", tests / "tst_Backend.qml")
            modules = root / "imports"
            core = modules / "Quickshell"
            io = core / "Io"
            io.mkdir(parents=True)
            (core / "qmldir").write_text("module Quickshell\nScope 1.0 Scope.qml\n")
            (core / "Scope.qml").write_text("import QtQuick\nItem {}\n")
            (io / "qmldir").write_text("module Quickshell.Io\nProcess 1.0 Process.qml\nSplitParser 1.0 SplitParser.qml\nFileView 1.0 FileView.qml\n")
            (io / "SplitParser.qml").write_text("import QtQuick\nQtObject { signal read(string data) }\n")
            (io / "FileView.qml").write_text("import QtQuick\nQtObject { property string path; property bool printErrors; signal loaded; signal loadFailed(int error); Component.onCompleted: loadFailed(1) }\n")
            (io / "Process.qml").write_text('''import QtQuick
QtObject {
    property var command: []
    property bool running: false
    property bool stdinEnabled: false
    property QtObject stdout
    property QtObject stderr
    signal started
    signal exited(int exitCode, int exitStatus)
    function signal(value) { throw new Error("Uninjected process signalled"); }
    onRunningChanged: { if (running) throw new Error("Uninjected process used"); }
}
''')
            result = subprocess.run(
                ["/usr/lib/qt6/bin/qmltestrunner", "-import", str(modules), "-input", str(tests)],
                env={**os.environ, "QT_QPA_PLATFORM": "offscreen"},
                capture_output=True, text=True, timeout=30,
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("32 passed, 0 failed", result.stdout)
            self.assertIn("harmony-panel portal: probe 1 wlan0 unknown helper-missing 0ms", result.stdout)
            self.assertNotIn("secret-ssid", result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()

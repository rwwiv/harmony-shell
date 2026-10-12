"""Exercise root-owned audio actions and real buttons without native services."""

import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


class AudioDeviceBackendTest(unittest.TestCase):
    def test_shared_audio_actions_with_fake_process(self):
        panel = Path(__file__).resolve().parent.parent
        with tempfile.TemporaryDirectory(prefix="audio-device-test-", dir="/tmp/opencode") as directory:
            root = Path(directory)
            tests = root / "tests"
            tests.mkdir()
            for path in panel.iterdir():
                if path.suffix in {".qml", ".js"} and path.name != "shell.qml":
                    (root / path.name).symlink_to(path)
            (root / "components").symlink_to(panel / "components", target_is_directory=True)
            (root / "assets").symlink_to(panel / "assets", target_is_directory=True)
            shutil.copyfile(panel / "tests/AudioDeviceStateTest.qml", tests / "tst_Backend.qml")
            modules = root / "imports"
            core = modules / "Quickshell"
            io = core / "Io"
            io.mkdir(parents=True)
            (core / "qmldir").write_text("module Quickshell\nScope 1.0 Scope.qml\n")
            (core / "Scope.qml").write_text("import QtQuick\nItem {}\n")
            (io / "qmldir").write_text("module Quickshell.Io\nProcess 1.0 Process.qml\nSplitParser 1.0 SplitParser.qml\n")
            (io / "SplitParser.qml").write_text("import QtQuick\nQtObject { signal read(string data) }\n")
            (io / "Process.qml").write_text('''import QtQuick
QtObject {
    property var command: []
    property bool running: false
    property QtObject stdout
    property QtObject stderr
    signal started
    signal exited(int exitCode, int exitStatus)
    onRunningChanged: { if (running) throw new Error("Uninjected process used in test"); }
}
''')
            result = subprocess.run(
                ["/usr/lib/qt6/bin/qmltestrunner", "-import", str(modules), "-input", str(tests)],
                env={**os.environ, "QT_QPA_PLATFORM": "offscreen"},
                capture_output=True, text=True, timeout=30,
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("14 passed, 0 failed", result.stdout)


if __name__ == "__main__":
    unittest.main()

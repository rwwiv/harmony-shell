"""ToggleState with a private Qt-only process module, never a native action."""

import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


class ToggleStateBackendTest(unittest.TestCase):
    def test_owned_motion_and_latest_intent_with_fake_process(self):
        panel = Path(__file__).resolve().parent.parent
        with tempfile.TemporaryDirectory(prefix="toggle-state-", dir="/tmp/opencode") as directory:
            root = Path(directory)
            tests = root / "tests"
            tests.mkdir()
            for path in panel.iterdir():
                if path.suffix in {".qml", ".js"} and path.name != "shell.qml":
                    (root / path.name).symlink_to(path)
            for name in ("components", "assets"):
                (root / name).symlink_to(panel / name, target_is_directory=True)
            shutil.copyfile(panel / "tests/ToggleStateTest.qml", tests / "tst_Backend.qml")
            modules = root / "imports"
            core = modules / "Quickshell"
            io = core / "Io"
            io.mkdir(parents=True)
            (core / "qmldir").write_text("module Quickshell\nScope 1.0 Scope.qml\nsingleton Quickshell 1.0 Quickshell.qml\n")
            (core / "Scope.qml").write_text("import QtQuick\nItem {}\n")
            (core / "Quickshell.qml").write_text('pragma Singleton\nimport QtQuick\nQtObject { function shellPath(path) { return path; } }\n')
            (io / "qmldir").write_text("module Quickshell.Io\nProcess 1.0 Process.qml\nSplitParser 1.0 SplitParser.qml\n")
            (io / "SplitParser.qml").write_text("import QtQuick\nQtObject { signal read(string data) }\n")
            (io / "Process.qml").write_text('''import QtQuick
Item {
    property var command: []
    property bool stdinEnabled: false
    property bool running: false
    property QtObject stdout
    property QtObject stderr
    property var writes: []
    signal started
    Component.onCompleted: if (running) started()
    function write(data) { writes = writes.concat([data]); return true; }
    function signal(number) { running = false; }
}
''')
            env = {key: value for key, value in os.environ.items()
                   if not key.startswith("HARMONY_") and key not in {"WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE"}}
            env.update(QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="rhi", QSG_RHI_BACKEND="opengl")
            result = subprocess.run(
                ["/usr/lib/qt6/bin/qmltestrunner", "-import", str(modules), "-input", str(tests)],
                env=env, capture_output=True, text=True, timeout=30,
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("8 passed, 0 failed", result.stdout)


if __name__ == "__main__":
    unittest.main()

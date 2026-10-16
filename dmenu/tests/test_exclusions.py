"""Exercise the production exclusions reader without opening a window."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


class ExclusionsTests(unittest.TestCase):
    def test_missing_file_creation_reload_and_read_failure(self):
        with tempfile.TemporaryDirectory(prefix="qs-exclusions-test-") as directory:
            root = Path(directory)
            runtime = root / "runtime"
            runtime.mkdir(mode=0o700)
            source = Path(__file__).parents[1]
            for name in ("Applications.js", "LauncherExclusions.qml"):
                shutil.copyfile(source / name, root / name)
            config = root / "config/harmony"
            config.mkdir(parents=True)
            output = root / "result.json"
            (root / "shell.qml").write_text('''
import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root
    property int stage: 0
    property var snapshots: []
    Component.onCompleted: Quickshell.watchFiles = false
    LauncherExclusions { id: exclusions }
    FileView { id: writer; path: exclusions.path; preload: false }
    FileView {
        id: output
        path: Quickshell.env("TEST_OUTPUT")
        preload: false
        onSaved: Qt.quit()
    }
    Timer {
        interval: 250
        running: true
        repeat: true
        onTriggered: {
            root.snapshots.push(exclusions.ids.slice());
            if (root.stage === 0)
                writer.setText("# managed app\\nopenchamber.desktop\\n");
            else if (root.stage === 1)
                writer.setText("Openchamber.desktop\\n");
            else if (root.stage === 2)
                exclusions.path = Quickshell.env("TEST_BAD_PATH");
            else {
                running = false;
                output.setText(JSON.stringify(root.snapshots));
            }
            root.stage++;
        }
    }
}
''')
            env = os.environ | {
                "QT_QPA_PLATFORM": "offscreen",
                "QT_QUICK_BACKEND": "software",
                "XDG_CONFIG_HOME": str(root / "config"),
                "XDG_CACHE_HOME": str(root / "cache"),
                "XDG_STATE_HOME": str(root / "state"),
                "XDG_RUNTIME_DIR": str(runtime),
                "TEST_OUTPUT": str(output),
                "TEST_BAD_PATH": str(root),
            }
            process = subprocess.run(
                ["quickshell", "--path", str(root)],
                env=env, capture_output=True, text=True, timeout=10,
            )
            self.assertEqual(process.returncode, 0, process.stdout + process.stderr)
            self.assertEqual(json.loads(output.read_text()), [
                [], ["openchamber.desktop"], ["Openchamber.desktop"], ["Openchamber.desktop"],
            ])
            self.assertIn("keeping previous exclusions", process.stdout + process.stderr)


if __name__ == "__main__":
    unittest.main()

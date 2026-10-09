"""Read fixture desktop entries with real Quickshell, without creating a window."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


class CatalogueTests(unittest.TestCase):
    def test_real_catalogue_preserves_ids_and_excludes_hidden_entries(self):
        with tempfile.TemporaryDirectory(prefix="qs-catalogue-test-") as directory:
            root = Path(directory)
            applications = root / "data/applications"
            applications.mkdir(parents=True)
            runtime = root / "runtime"
            runtime.mkdir(mode=0o700)
            for name, extra in (
                ("org.example.A", ""),
                ("org.example.B", ""),
                ("org.example.Hidden", "Hidden=true\n"),
                ("org.example.NoDisplay", "NoDisplay=true\n"),
            ):
                (applications / f"{name}.desktop").write_text(
                    "[Desktop Entry]\nType=Application\nName=Editor\n"
                    "GenericName=Text Editor\nKeywords=code;development;\n"
                    "Icon=text-editor\nExec=/bin/false\n" + extra
                )
            shutil.copyfile(Path(__file__).parents[1] / "Applications.js", root / "Applications.js")
            output = root / "result.json"
            output.write_text("{}")
            (root / "shell.qml").write_text('''
import QtQuick
import Quickshell
import Quickshell.Io
import "Applications.js" as Applications

Scope {
    readonly property var entries: DesktopEntries.applications.values
    Component.onCompleted: Quickshell.watchFiles = false
    FileView {
        id: output
        path: Quickshell.env("TEST_OUTPUT")
        preload: false
        onSaved: Qt.quit()
        onSaveFailed: error => { console.error(error); Qt.quit(); }
    }
    Timer {
        interval: 100
        running: true
        repeat: true
        onTriggered: {
            if (entries.length > 0) {
                running = false;
                output.setText(JSON.stringify(Applications.rows(entries, icon => icon)));
            }
        }
    }
}
''')
            env = os.environ | {
                "QT_QPA_PLATFORM": "offscreen",
                "QT_QUICK_BACKEND": "software",
                "XDG_DATA_HOME": str(root / "data"),
                "XDG_DATA_DIRS": str(root / "empty-data"),
                "XDG_CONFIG_HOME": str(root / "config"),
                "XDG_CACHE_HOME": str(root / "cache"),
                "XDG_STATE_HOME": str(root / "state"),
                "XDG_RUNTIME_DIR": str(runtime),
                "TEST_OUTPUT": str(output),
            }
            process = subprocess.run(
                ["quickshell", "--path", str(root)],
                env=env,
                capture_output=True,
                text=True,
                timeout=10,
            )
            self.assertEqual(process.returncode, 0, process.stdout + process.stderr)
            rows = json.loads(output.read_text())
            self.assertEqual(
                {row["desktopId"].removesuffix(".desktop") for row in rows},
                {"org.example.A", "org.example.B"},
            )
            self.assertEqual(len(rows), 2)
            for row in rows:
                self.assertIn(row["desktopId"], row["text"])
                self.assertIn("Text Editor", row["searchFields"])
                self.assertIn("development", row["searchFields"])
                self.assertEqual(row["iconSource"], "text-editor")


if __name__ == "__main__":
    unittest.main()

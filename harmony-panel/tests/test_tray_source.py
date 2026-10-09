"""Exercise production TrayMenuSource with a stub native menu opener, no bus."""

import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path


class TraySourceTests(unittest.TestCase):
    def test_native_source_adapter(self):
        panel = Path(__file__).resolve().parents[1]
        with tempfile.TemporaryDirectory(
            prefix="tray-source-", dir="/tmp/opencode"
        ) as directory:
            root = Path(directory)
            for path in panel.iterdir():
                if path.suffix in {".qml", ".js"} or path.name in {
                    "components",
                    "assets",
                }:
                    (root / path.name).symlink_to(path)
            tests = root / "tests"
            tests.mkdir()
            shutil.copyfile(
                panel / "tests/TrayMenuSourceTest.qml", tests / "tst_Source.qml"
            )
            module = root / "imports/Quickshell"
            module.mkdir(parents=True)
            (module / "qmldir").write_text(
                "module Quickshell\nQsMenuOpener 1.0 QsMenuOpener.qml\n"
            )
            (module / "QsMenuOpener.qml").write_text("""
import QtQuick
QtObject {
    id: root
    property var menu: null
    readonly property QtObject children: QtObject {
        readonly property var values: root.menu ? root.menu.children : []
    }
}
""")
            env = os.environ | {
                "QT_QPA_PLATFORM": "offscreen",
                "QT_QUICK_BACKEND": "rhi",
                "QSG_RHI_BACKEND": "opengl",
                "XDG_CACHE_HOME": str(root / "cache"),
            }
            env.pop("WAYLAND_DISPLAY", None)
            result = subprocess.run(
                [
                    "/usr/lib/qt6/bin/qmltestrunner",
                    "-import",
                    str(root / "imports"),
                    "-input",
                    str(tests),
                ],
                env=env,
                capture_output=True,
                text=True,
                timeout=20,
                check=False,
            )
            output = result.stdout + result.stderr
            self.assertEqual(result.returncode, 0, output)
            self.assertNotIn("QWARN", output)


if __name__ == "__main__":
    unittest.main()

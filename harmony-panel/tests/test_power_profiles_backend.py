"""Exercise the native adapter with a fake UPower module, never real D-Bus."""

import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path


class PowerProfileBackendTest(unittest.TestCase):
    def test_native_adapter(self):
        panel = Path(__file__).resolve().parent.parent
        if not (panel / "PowerProfileState.qml").exists():
            panel = Path(__file__).resolve().parent
        source_test = panel / "tests/PowerProfileStateTest.qml"
        if not source_test.exists():
            source_test = panel / "PowerProfileStateTest.qml"
        with tempfile.TemporaryDirectory(
            prefix="power-profile-test-", dir="/tmp/opencode"
        ) as directory:
            root = Path(directory)
            tests = root / "tests"
            tests.mkdir()
            shutil.copyfile(
                panel / "PowerProfileState.qml", root / "PowerProfileState.qml"
            )
            shutil.copyfile(source_test, tests / "tst_Backend.qml")
            modules = root / "imports"
            upower = modules / "Quickshell/Services/UPower"
            upower.mkdir(parents=True)
            (upower / "qmldir").write_text(
                "module Quickshell.Services.UPower\n"
                "singleton PowerProfile 1.0 PowerProfile.qml\n"
                "singleton PowerProfiles 1.0 PowerProfiles.qml\n"
            )
            (upower / "PowerProfile.qml").write_text(
                "pragma Singleton\nimport QtQuick\n"
                "QtObject { enum Profile { PowerSaver, Balanced, Performance } }\n"
            )
            (upower / "PowerProfiles.qml").write_text(
                "pragma Singleton\nimport QtQuick\n"
                "QtObject { property int profile: 1; property bool hasPerformanceProfile: false }\n"
            )
            result = subprocess.run(
                [
                    "/usr/lib/qt6/bin/qmltestrunner",
                    "-import",
                    str(modules),
                    "-input",
                    str(tests),
                ],
                check=False,
                env={**os.environ, "QT_QPA_PLATFORM": "offscreen"},
                capture_output=True,
                text=True,
                timeout=15,
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()

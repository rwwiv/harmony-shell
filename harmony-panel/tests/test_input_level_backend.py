"""Exercise the input level wrapper with a fake Pipewire module, never capture."""

import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


class InputLevelBackendTest(unittest.TestCase):
    def test_peak_monitor_with_fake_pipewire(self):
        panel = Path(__file__).resolve().parent.parent
        with tempfile.TemporaryDirectory(prefix="input-level-test-", dir="/tmp/opencode") as directory:
            root = Path(directory)
            tests = root / "tests"
            tests.mkdir()
            for name in ("InputLevelMonitor.qml", "InputLevel.js"):
                (root / name).symlink_to(panel / name)
            shutil.copyfile(panel / "tests/InputLevelMonitorTest.qml", tests / "tst_Backend.qml")
            modules = root / "imports"
            pipewire = modules / "Quickshell/Services/Pipewire"
            pipewire.mkdir(parents=True)
            (pipewire / "qmldir").write_text(
                "module Quickshell.Services.Pipewire\nPwNodePeakMonitor 1.0 PwNodePeakMonitor.qml\n"
            )
            # QML properties generate their own notify signals. Match native
            # peaks-before-peak order, including silent zeros and empty clears.
            (pipewire / "PwNodePeakMonitor.qml").write_text('''import QtQuick
QtObject {
    property QtObject node: null
    property bool enabled: false
    property real peak: 0
    property var peaks: []
    function publish(values, maximum) {
        peaks = values;
        peak = maximum;
    }
    onEnabledChanged: if (!enabled) publish([], 0)
    onNodeChanged: publish([], 0)
}
''')
            environment = {
                key: value for key, value in os.environ.items()
                if key not in {"WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE"}
                and not key.startswith("HARMONY_")
            }
            environment.update(QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="rhi", QSG_RHI_BACKEND="opengl")
            result = subprocess.run(
                ["/usr/lib/qt6/bin/qmltestrunner", "-import", str(modules), "-input", str(tests)],
                env=environment, capture_output=True, text=True, timeout=30,
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("6 passed, 0 failed", result.stdout)


if __name__ == "__main__":
    unittest.main()

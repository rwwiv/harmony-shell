"""Production OSD IPC against fake audio/screens in an isolated offscreen runtime."""

import json
import os
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

PANEL = Path(__file__).resolve().parents[1]
SOURCE = """import QtQuick
import Quickshell
import Quickshell.Io
Scope {
    QtObject {
        id: audio
        property bool available: true
        property real volume: .5
        property bool muted: false
        property var node: ({id: 42})
        function setVolume(value) { volume = value; }
    }
    OsdState {
        id: state
        screens: [{name: "fixture-screen"}]
        focusedScreen: "fixture-screen"
        audioOutput: audio
        audioInput: audio
    }
    OsdRouting { id: routing; controller: state }
    IpcHandler {
        target: "fixture"
        function comparison(): void { routing.layoutSupported = false; }
        function snapshot(): string {
            return JSON.stringify({shown: state.shown, reading: state.snapshot, volume: audio.volume});
        }
    }
}
"""


class OsdNativeTests(unittest.TestCase):
    def test_ticketed_dispatch_readback_stale_replies_and_timeout(self):
        with tempfile.TemporaryDirectory(
            prefix="osd-ipc-", dir="/tmp/opencode"
        ) as directory:
            root = Path(directory)
            config = root / "qml"
            config.mkdir()
            for name in ("OsdState.qml", "OsdRouting.qml"):
                (config / name).symlink_to(PANEL / name)
            (config / "shell.qml").write_text(SOURCE)
            runtime = root / "runtime"
            runtime.mkdir(mode=0o700)
            env = os.environ | {
                "QT_QPA_PLATFORM": "offscreen",
                "QT_QUICK_BACKEND": "software",
                "XDG_RUNTIME_DIR": str(runtime),
                "XDG_CACHE_HOME": str(root / "cache"),
            }
            env.pop("WAYLAND_DISPLAY", None)
            env.pop("HYPRLAND_INSTANCE_SIGNATURE", None)

            def call(target, method, *args):
                return subprocess.run(
                    [
                        "quickshell",
                        "ipc",
                        "--path",
                        str(config),
                        "call",
                        "--",
                        target,
                        method,
                        *map(str, args),
                    ],
                    env=env,
                    capture_output=True,
                    text=True,
                    timeout=3,
                    check=False,
                )

            with (root / "log").open("w+") as log:
                process = subprocess.Popen(
                    ["quickshell", "--path", str(config)],
                    env=env,
                    stdout=log,
                    stderr=subprocess.STDOUT,
                )
                try:
                    deadline = time.monotonic() + 5
                    while time.monotonic() < deadline:
                        result = call("osd", "ready")
                        if result.returncode == 0 or process.poll() is not None:
                            break
                        time.sleep(0.03)
                    log.seek(0)
                    self.assertEqual(result.stdout.strip(), "true", log.read())
                    self.assertFalse(
                        json.loads(call("fixture", "snapshot").stdout)["shown"]
                    )
                    first = json.loads(call("osd", "audio", "output", 5, "").stdout)
                    self.assertEqual(first["node"], 42)
                    state = json.loads(call("fixture", "snapshot").stdout)
                    self.assertAlmostEqual(state["volume"], 0.55)
                    self.assertFalse(state["shown"])
                    self.assertEqual(
                        call(
                            "osd", "confirm", first["ticket"], 0.5, "false"
                        ).stdout.strip(),
                        "pending",
                    )
                    second = json.loads(call("osd", "audio", "output", 1, "").stdout)
                    self.assertEqual(
                        call(
                            "osd", "confirm", first["ticket"], 0.55, "false"
                        ).stdout.strip(),
                        "stale",
                    )
                    self.assertEqual(
                        call(
                            "osd", "confirm", second["ticket"], 0.56, "true"
                        ).stdout.strip(),
                        "shown",
                    )
                    state = json.loads(call("fixture", "snapshot").stdout)
                    self.assertTrue(state["shown"])
                    self.assertTrue(state["reading"]["muted"])
                    self.assertEqual(state["reading"]["level"], 0.56)
                    self.assertEqual(
                        call(
                            "osd", "present", "keyboard", 0, "", "removed"
                        ).stdout.strip(),
                        "false",
                    )
                    time.sleep(1.3)
                    self.assertFalse(
                        json.loads(call("fixture", "snapshot").stdout)["shown"]
                    )
                    call("fixture", "comparison")
                    self.assertEqual(call("osd", "ready").stdout.strip(), "false")
                    self.assertEqual(
                        call("osd", "audio", "output", 5, "").stdout.strip(), ""
                    )
                    self.assertAlmostEqual(
                        json.loads(call("fixture", "snapshot").stdout)["volume"], 0.56
                    )
                finally:
                    process.terminate()
                    try:
                        process.wait(timeout=3)
                    except subprocess.TimeoutExpired:
                        process.kill()
                        process.wait(timeout=3)
                log.seek(0)
                output = log.read()
                for error in ("ERROR", "ReferenceError", "TypeError", "QFATAL"):
                    self.assertNotIn(error, output)


if __name__ == "__main__":
    unittest.main()

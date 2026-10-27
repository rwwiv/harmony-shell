"""Service-free settings watcher fixture, never maps windows or uses hardware IPC."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
import unittest


SOURCE = """
import QtQuick
import Quickshell
import Quickshell.Io
import "." as Panel
import "components" as Shared
Scope {
    Panel.PanelSettings { id: settings }
    Binding { target: Shared.PopupStyle; property: "palette"; value: settings.snapshot.appearance.popup }
    FileView { id: output; path: Quickshell.env("TEST_OUTPUT"); preload: false }
    Timer {
        interval: 20
        running: true
        repeat: true
        onTriggered: output.setText(JSON.stringify({snapshot: settings.snapshot, error: settings.errorText,
            hover: String(Shared.PopupStyle.hoverFill), selected: String(Shared.PopupStyle.selectedFill),
            attention: String(Shared.PopupStyle.attention)}))
    }
}
"""


class ThemeSettingsTests(unittest.TestCase):
    def test_atomic_palette_save_invalid_retains_last_valid_and_partial_resets(self):
        panel = Path(__file__).resolve().parents[1]
        with tempfile.TemporaryDirectory(prefix="theme-settings-", dir="/tmp/opencode") as directory:
            root = Path(directory)
            config = root / "qml"
            config.mkdir()
            for name in ("PanelSettings.qml", "Settings.js"):
                shutil.copy2(panel / name, config / name)
            (config / "components").symlink_to((panel / "components").resolve())
            (config / "shell.qml").write_text(SOURCE)
            settings = root / "config/harmony-panel/settings.json"
            settings.parent.mkdir(parents=True)
            settings.write_text("{}")
            output = root / "result.json"
            env = os.environ | {
                "QT_QPA_PLATFORM": "offscreen",
                "QT_QUICK_BACKEND": "software",
                "XDG_CONFIG_HOME": str(root / "config"),
                "XDG_CACHE_HOME": str(root / "cache"),
                "XDG_STATE_HOME": str(root / "state"),
                "TEST_OUTPUT": str(output),
            }
            env.pop("WAYLAND_DISPLAY", None)
            with (root / "process.log").open("w+") as log:
                process = subprocess.Popen(["quickshell", "--path", str(config)], env=env, stdout=log, stderr=subprocess.STDOUT)
                try:
                    def expect(predicate):
                        deadline = time.monotonic() + 5
                        result = {}
                        while time.monotonic() < deadline and process.poll() is None:
                            try:
                                result = json.loads(output.read_text())
                                if predicate(result):
                                    return result
                            except (FileNotFoundError, json.JSONDecodeError):
                                pass
                            time.sleep(0.02)
                        log.seek(0)
                        self.fail(f"Settings did not converge: {result}\n{log.read()}")

                    def save(value):
                        temporary = settings.with_suffix(".new")
                        temporary.write_text(json.dumps(value))
                        temporary.replace(settings)

                    defaults = expect(lambda result: not result["error"])["snapshot"]
                    self.assertTrue(defaults["appearance"]["popup"]["accent"]["enabled"])
                    self.assertEqual(defaults["appearance"]["popup"]["text"]["foreground"], "#D1D4D1")
                    self.assertEqual(defaults["appearance"]["popup"]["text"]["secondary"], "#B0B4AE")
                    self.assertEqual(defaults["appearance"]["popup"]["button"]["normal"], "#34312E")
                    self.assertEqual(defaults["appearance"]["popup"]["attention"]["color"], "#F07083")
                    save({"appearance": {"popup": {"attention": {"color": "#6099C0"}}}})
                    attention = expect(lambda result: not result["error"] and result["snapshot"]["appearance"]["popup"]["attention"]["color"] == "#6099C0")
                    self.assertEqual(attention["attention"], "#6099c0")
                    save({"appearance": {"popup": {"attention": {"color": "#fff"}}}})
                    rejected = expect(lambda result: result["error"].endswith("$.appearance.popup.attention.color: expected #RRGGBB color"))
                    self.assertEqual(rejected["snapshot"], attention["snapshot"])
                    self.assertEqual(rejected["attention"], attention["attention"])
                    save({})
                    initial = expect(lambda result: not result["error"] and result["snapshot"]["appearance"]["popup"]["attention"]["color"] == "#F07083")
                    save({"appearance": {"popup": {"accent": {"color": "#6099C0"}, "button": {"normal": "#252C31"}}}})
                    tinted = expect(lambda result: not result["error"] and result["snapshot"]["appearance"]["popup"]["button"]["normal"] == "#252C31")
                    self.assertEqual(tinted["hover"], initial["hover"])
                    self.assertEqual(tinted["selected"], initial["selected"])
                    self.assertEqual(initial["hover"], "#3e3b37")
                    self.assertEqual(initial["selected"], "#413d39")
                    self.assertNotEqual(tinted["hover"], tinted["selected"])
                    save({"appearance": {"popup": {"accent": {"enabled": False, "color": "#6099C0"}, "button": {"hover": "#393F43", "focus": "#41474B"}, "text": {"foreground": "#66A5AD"}}}})
                    neutral = expect(lambda result: not result["snapshot"]["appearance"]["popup"]["accent"]["enabled"] and not result["error"])
                    valid = neutral["snapshot"]
                    self.assertEqual(neutral["hover"], "#393f43")
                    self.assertEqual(neutral["selected"], "#41474b")
                    self.assertEqual(valid["appearance"]["popup"]["text"]["foreground"], "#66A5AD")
                    save({"appearance": {"popup": {"accent": {"enabled": "false"}}}})
                    rejected = expect(lambda result: "expected boolean" in result["error"])
                    self.assertEqual(rejected["snapshot"], valid)
                    self.assertEqual(rejected["hover"], neutral["hover"])
                    self.assertEqual(rejected["selected"], neutral["selected"])
                    save({"appearance": {"popup": {"text": {"foreground": "#fff"}}}})
                    rejected = expect(lambda result: "expected #RRGGBB color" in result["error"])
                    self.assertEqual(rejected["snapshot"], valid)
                    save({"appearance": {"popup": {"text": {"secondary": "#6099C0"}}}})
                    recovered = expect(lambda result: not result["error"] and result["snapshot"]["appearance"]["popup"]["text"]["secondary"] == "#6099C0")
                    self.assertTrue(recovered["snapshot"]["appearance"]["popup"]["accent"]["enabled"])
                    self.assertEqual(recovered["snapshot"]["appearance"]["popup"]["text"]["foreground"], defaults["appearance"]["popup"]["text"]["foreground"])
                    self.assertEqual(recovered["hover"], initial["hover"])
                    self.assertEqual(recovered["selected"], initial["selected"])
                    self.assertTrue(defaults["appearance"]["calendarMonthFadeTogether"])
                    save({"appearance": {"calendarMonthFadeTogether": False}})
                    opaque = expect(lambda result: not result["error"] and
                                    result["snapshot"]["appearance"]["calendarMonthFadeTogether"] is False)
                    save({"appearance": {"calendarMonthFadeTogether": "false"}})
                    rejected = expect(lambda result: result["error"].endswith(
                        "$.appearance.calendarMonthFadeTogether: expected boolean"))
                    self.assertEqual(rejected["snapshot"], opaque["snapshot"])
                    save({})
                    expect(lambda result: not result["error"] and
                           result["snapshot"]["appearance"]["calendarMonthFadeTogether"] is True)
                finally:
                    process.terminate()
                    try:
                        process.wait(timeout=3)
                    except subprocess.TimeoutExpired:
                        process.kill()
                        process.wait(timeout=3)

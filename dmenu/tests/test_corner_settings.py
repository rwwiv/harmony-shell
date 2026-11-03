"""Production corner bindings ignore live panel settings in inert surfaces."""

import json
import os
import re
import shutil
import subprocess
import tempfile
import time
import unittest
from pathlib import Path


class CornerSettingsTests(unittest.TestCase):
    def test_both_roots_stay_rounded_without_writing_settings_or_recreating_surfaces(
        self,
    ):
        source = Path(__file__).parents[1]
        for host in ("Launcher.qml", "shell.qml"):
            with (
                self.subTest(host=host),
                tempfile.TemporaryDirectory(
                    prefix="picker-settings-", dir="/tmp/opencode"
                ) as directory,
            ):
                root = Path(directory)
                config = root / "qml"
                config.mkdir()
                for path in source.iterdir():
                    if path.suffix in (".qml", ".js") and path.name not in (
                        "shell.qml",
                        "Launcher.qml",
                    ):
                        shutil.copy2(path, config / path.name)
                # Preserve the real consumer-local import paths without duplicating storage.
                (config / "components").symlink_to(
                    (source / "components").resolve(), target_is_directory=True
                )
                # Fixture-only observer proves each settings change has been read.
                (config / "harmony").symlink_to(
                    source.parent / "harmony-panel", target_is_directory=True
                )
                text = (source / host).read_text()
                binding = re.search(
                    r'    Binding \{\s*target: Shared\.PopupStyle\s*property: "roundedCorners".*?\n    \}',
                    text,
                    re.DOTALL,
                )
                self.assertNotIn("Harmony.PanelSettings", text)
                self.assertNotIn('import "harmony"', text)
                self.assertIsNotNone(binding)
                (config / "shell.qml").write_text(
                    """
import QtQuick
import Quickshell
import Quickshell.Io
import "components" as Shared
import "harmony" as Harmony
Scope {
    id: root
    Harmony.PanelSettings { id: settings }
"""
                    + binding[0]
                    + """
    Component.onCompleted: Quickshell.watchFiles = false
    property var original: [picker, launcher]
    property int ticks: 0
    property var request: ({apps: false, inputOnly: true, options: [],
        width: 644, minHeight: 0, maxHeight: 350, prompt: "Search…",
        palette: {base: "#1c1917", text: "#888f94", border: "#b4bdc3", "selected-text": "#e0e0e0"}})
    PickerSurface { id: picker; request: root.request; availableWidth: 1920; availableHeight: 1080 }
    LauncherSurface { id: launcher; request: root.request; availableWidth: 1920; availableHeight: 1080 }
    Shared.PopupSelector { id: choice; model: ["One", "Two"] }
    Shared.PopupCommand { id: command; text: "Choose" }
    FileView { id: output; path: Quickshell.env("TEST_OUTPUT"); preload: false }
    Timer {
        interval: 40; running: true; repeat: true
        onTriggered: output.setText(JSON.stringify({ticks: ++root.ticks,
            radii: [picker.card.radius, launcher.card.radius], error: settings.errorText,
             sharedRadii: [choice.field.background.radius, choice.dropdown.inputSurface.radius, command.background.radius],
            rounded: settings.snapshot.appearance.roundedCorners,
            localRounded: Shared.PopupStyle.roundedCorners,
            stable: root.original[0] === picker && root.original[1] === launcher}))
    }
}
"""
                )
                runtime = root / "runtime"
                runtime.mkdir(mode=0o700)
                settings_path = root / "config/harmony-panel/settings.json"
                settings_path.parent.mkdir(parents=True)
                settings_path.write_text('{"appearance":{"roundedCorners":false}}')
                settings_path.chmod(0o444)
                output = root / "result.json"
                env = {
                    key: value
                    for key, value in os.environ.items()
                    if not key.startswith("HARMONY_")
                    and key not in ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE")
                } | {
                    "QT_QPA_PLATFORM": "offscreen",
                    "QT_QUICK_BACKEND": "rhi",
                    "QSG_RHI_BACKEND": "opengl",
                    "PYTHONDONTWRITEBYTECODE": "1",
                    "XDG_RUNTIME_DIR": str(runtime),
                    "XDG_CONFIG_HOME": str(root / "config"),
                    "XDG_CACHE_HOME": str(root / "cache"),
                    "XDG_STATE_HOME": str(root / "state"),
                    "TEST_OUTPUT": str(output),
                }
                env.pop("WAYLAND_DISPLAY", None)
                with (root / "process.log").open("w+") as log:
                    process = subprocess.Popen(
                        ["quickshell", "--path", str(config)],
                        env=env,
                        stdout=log,
                        stderr=subprocess.STDOUT,
                    )
                    previous_tick = 0

                    def expect(
                        rounded=True,
                        error="",
                        *,
                        settings_path=settings_path,
                        process=process,
                        output=output,
                    ):
                        nonlocal previous_tick
                        contents = settings_path.read_bytes()
                        deadline = time.monotonic() + 6
                        result = {}
                        while time.monotonic() < deadline and process.poll() is None:
                            try:
                                result = json.loads(output.read_text())
                            except (FileNotFoundError, json.JSONDecodeError):
                                pass
                            if (
                                result.get("ticks", 0) > previous_tick + 2
                                and result.get("radii") == [8, 8]
                                and result.get("rounded") == rounded
                                and (
                                    error in result.get("error", "")
                                    if error
                                    else not result.get("error")
                                )
                            ):
                                break
                            time.sleep(0.04)
                        log.seek(0)
                        logs = log.read()
                        self.assertIsNone(process.poll(), logs)
                        self.assertGreater(
                            result.get("ticks", 0), previous_tick + 2, logs
                        )
                        self.assertEqual(result.get("radii"), [8, 8], logs)
                        self.assertEqual(result.get("sharedRadii"), [6, 8, 4], logs)
                        self.assertEqual(result.get("rounded"), rounded, logs)
                        self.assertTrue(result.get("localRounded"), logs)
                        self.assertEqual(settings_path.read_bytes(), contents)
                        self.assertTrue(result.get("stable"), logs)
                        if error:
                            self.assertIn(error, result.get("error", ""), logs)
                        else:
                            self.assertEqual(result.get("error"), "", logs)
                        previous_tick = result["ticks"]

                    try:
                        expect(False)
                        for rounded in (True, False, True):
                            replacement = settings_path.with_suffix(".new")
                            replacement.write_text(
                                json.dumps({"appearance": {"roundedCorners": rounded}})
                            )
                            replacement.chmod(0o444)
                            replacement.replace(settings_path)
                            expect(rounded)
                        replacement = settings_path.with_suffix(".new")
                        replacement.write_text("{}")
                        replacement.chmod(0o444)
                        replacement.replace(settings_path)
                        expect()
                    finally:
                        process.terminate()
                        try:
                            process.wait(timeout=3)
                        except subprocess.TimeoutExpired:
                            process.kill()
                            process.wait(timeout=3)
                    log.seek(0)
                    logs = log.read()
                    for failure in (
                        "ERROR",
                        "TypeError",
                        "ReferenceError",
                        "Reloading configuration",
                    ):
                        self.assertNotIn(failure, logs)

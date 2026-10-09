"""Settings routes through fake menus/helpers; never connect to the desktop."""

import json
import os
from pathlib import Path
import subprocess
import tempfile
import time
import unittest


MENU = Path.home() / ".local/bin/harmony-menu"


class MenuSettingsTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory(prefix="menu-settings-", dir="/tmp/opencode")
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.bin = self.root / "bin"
        self.bin.mkdir()
        self.log = self.root / "calls"
        self.choices = self.root / "choices"
        self.env = os.environ | {
            "HOME": str(self.root), "PATH": str(self.bin),
            "CALLS": str(self.log), "CHOICES": str(self.choices),
            "STATUS": "0", "HANG": "0", "EDITOR_STATUS": "0",
        }
        # A closed PATH makes accidental real desktop/service helpers impossible.
        (self.bin / "timeout").symlink_to("/usr/bin/timeout")
        for name in ("pgrep", "launch-walker", "launch-editor", "notify-send",
                     "quickshell", "launch-audio", "launch-wifi", "launch-bluetooth",
                     "restart-hypridle", "restart-hyprsunset", "restart-swayosd",
                     "restart-walker", "restart-xcompose"):
            helper = self.bin / name
            helper.write_text('''#!/usr/bin/python3
import json, os, pathlib, signal, sys, time
name = pathlib.Path(sys.argv[0]).name
call = [name, *sys.argv[1:]]
if name == "launch-walker":
    call.append(sys.stdin.read())
with open(os.environ["CALLS"], "a") as log:
    log.write(json.dumps(call) + "\\n")
if name == "pgrep":
    sys.exit(1)
if name == "launch-walker":
    path = pathlib.Path(os.environ["CHOICES"])
    choices = json.loads(path.read_text())
    choice = choices.pop(0)
    path.write_text(json.dumps(choices))
    print(choice)
if name == "quickshell":
    if os.environ["HANG"] == "1":
        signal.signal(signal.SIGTERM, signal.SIG_IGN)
        pathlib.Path(os.environ["HOME"], "client-pid").write_text(str(os.getpid()))
        time.sleep(60)
    sys.exit(int(os.environ["STATUS"]))
if name == "launch-editor":
    sys.exit(int(os.environ["EDITOR_STATUS"]))
''')
            helper.chmod(0o700)

    def run_menu(self, route, *choices, **env):
        self.log.unlink(missing_ok=True)
        self.choices.write_text(json.dumps(choices))
        return subprocess.run(["/bin/bash", str(MENU), route], env=self.env | env,
                              capture_output=True, text=True, timeout=7)

    def calls(self, name=None):
        calls = [json.loads(line) for line in self.log.read_text().splitlines()]
        return [call for call in calls if name is None or call[0] == name]

    def assert_editor(self, target):
        self.assertEqual(self.calls("launch-editor"), [["launch-editor", str(self.root / target)]])
        self.assertEqual({call[0] for call in self.calls()},
                         {"pgrep", "launch-walker", "notify-send", "launch-editor"})

    def test_editor_routes_use_exact_imported_lua_targets(self):
        for route, choices, target in (
            ("style", ("Hyprland",), ".config/hypr/looknfeel.lua"),
            ("setup", ("Monitors",), ".config/hypr/monitors.lua"),
            ("setup", ("Keybindings",), ".config/hypr/bindings/bindings.lua"),
            ("setup", ("Input",), ".config/hypr/input.lua"),
            ("setup", ("Config", "Hyprland"), ".config/hypr/hyprland.lua"),
        ):
            with self.subTest(target=target):
                path = self.root / target
                path.parent.mkdir(parents=True, exist_ok=True)
                path.touch()
                result = self.run_menu(route, *choices)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assert_editor(target)

    def test_setup_entries_follow_lua_files_not_stale_conf_files(self):
        hypr = self.root / ".config/hypr"
        (hypr / "bindings").mkdir(parents=True)
        for old in ("bindings.conf", "input.conf"):
            (hypr / old).touch()
        for bindings, input_config in ((False, False), (True, False), (False, True), (True, True)):
            with self.subTest(bindings=bindings, input=input_config):
                for exists, name in ((bindings, "bindings/bindings.lua"), (input_config, "input.lua")):
                    path = hypr / name
                    path.touch() if exists else path.unlink(missing_ok=True)
                result = self.run_menu("setup", "Monitors")
                self.assertEqual(result.returncode, 0, result.stderr)
                options = self.calls("launch-walker")[0][-1]
                self.assertEqual("Keybindings" in options, bindings)
                self.assertEqual("Input" in options, input_config)

    def test_panel_settings_and_legacy_selection_never_restart(self):
        for choice in ("Harmony panel settings", "Waybar"):
            with self.subTest(choice=choice):
                result = self.run_menu("setup", "Config", choice)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assert_editor(".config/harmony-panel/settings.json")
                options = self.calls("launch-walker")[-1][-1]
                self.assertIn("Harmony panel settings", options)
                self.assertNotIn("Waybar", options)

    def test_panel_editor_failure_is_returned_without_restart(self):
        result = self.run_menu("setup", "Config", "Harmony panel settings", EDITOR_STATUS="7")
        self.assertEqual(result.returncode, 7)
        self.assert_editor(".config/harmony-panel/settings.json")

    def assert_single_bar_call(self):
        self.assertEqual(self.calls("quickshell"), [[
            "quickshell", "ipc", "--path", str(self.root / ".config/quickshell/harmony-panel"),
            "call", "--", "bar", "toggle",
        ]])
        self.assertEqual({call[0] for call in self.calls()}, {"pgrep", "launch-walker", "quickshell"})

    def test_bar_void_success_uses_existing_target_once(self):
        result = self.run_menu("toggle", "Top Bar")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assert_single_bar_call()

    def test_bar_failure_and_missing_instance_surface_without_replay(self):
        for status in (1, 7, 124, 127, 137, 255):
            with self.subTest(status=status):
                result = self.run_menu("toggle", "Top Bar", STATUS=str(status))
                self.assertEqual(result.returncode, status)
                self.assertIn(f"status {status}", result.stderr)
                self.assertIn("not retried", result.stderr)
                self.assert_single_bar_call()

    def test_bar_timeout_kills_stuck_client_without_replay(self):
        start = time.monotonic()
        result = self.run_menu("toggle", "Top Bar", HANG="1")
        self.assertLess(time.monotonic() - start, 5)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("not retried", result.stderr)
        self.assert_single_bar_call()
        pid = int((self.root / "client-pid").read_text())
        with self.assertRaises(ProcessLookupError):
            os.kill(pid, 0)

    def test_bar_timeout_arguments_are_explicit(self):
        (self.bin / "timeout").unlink()
        (self.bin / "timeout").write_text('''#!/bin/bash
printf '%s\\n' "$*" >"$HOME/timeout-args"
shift 3
exec "$@"
''')
        (self.bin / "timeout").chmod(0o700)
        result = self.run_menu("toggle", "Top Bar")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue((self.root / "timeout-args").read_text().startswith(
            "--foreground --kill-after=1s 2s quickshell ipc "))
        self.assert_single_bar_call()

    def test_audio_network_bluetooth_keep_existing_helpers(self):
        for choice, helper in (("Audio", "launch-audio"), ("Wifi", "launch-wifi"),
                               ("Bluetooth", "launch-bluetooth")):
            with self.subTest(choice=choice):
                result = self.run_menu("setup", choice)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(self.calls(helper), [[helper]])
                self.assertEqual({call[0] for call in self.calls()}, {"pgrep", "launch-walker", helper})

    def test_other_config_routes_preserve_existing_editor_and_restart_contract(self):
        for choice, target, restart in (
            ("Hypridle", ".config/hypr/hypridle.conf", "restart-hypridle"),
            ("Hyprlock", ".config/hypr/hyprlock.conf", None),
            ("Hyprsunset", ".config/hypr/hyprsunset.conf", "restart-hyprsunset"),
            ("Swayosd", ".config/swayosd/config.toml", "restart-swayosd"),
            ("Walker", ".config/walker/config.toml", "restart-walker"),
            ("XCompose", ".XCompose", "restart-xcompose"),
        ):
            with self.subTest(choice=choice):
                result = self.run_menu("setup", "Config", choice)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(self.calls("launch-editor"), [["launch-editor", str(self.root / target)]])
                restarts = [call for call in self.calls() if call[0].startswith("restart-")]
                self.assertEqual(restarts, [[restart]] if restart else [])


if __name__ == "__main__":
    unittest.main()

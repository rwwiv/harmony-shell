"""Offline session-scoped intent tests; no compositor or service operations."""

import importlib.util
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

PANEL = Path(__file__).resolve().parents[1]
if not (PANEL / "idle_intent.py").exists():
    PANEL = Path(__file__).resolve().parent
SPEC = importlib.util.spec_from_file_location("idle_intent", PANEL / "idle_intent.py")
intent = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(intent)


class IdleIntentTests(unittest.TestCase):
    def test_session_key_changes_only_with_boot_or_compositor_session(self):
        key = intent.session_key({"HYPRLAND_INSTANCE_SIGNATURE": "session-a"}, "boot-a")
        self.assertEqual(
            key,
            intent.session_key({"HYPRLAND_INSTANCE_SIGNATURE": "session-a"}, "boot-a"),
        )
        self.assertNotEqual(
            key,
            intent.session_key({"HYPRLAND_INSTANCE_SIGNATURE": "session-b"}, "boot-a"),
        )
        self.assertNotEqual(
            key,
            intent.session_key({"HYPRLAND_INSTANCE_SIGNATURE": "session-a"}, "boot-b"),
        )

    def test_missing_session_identity_does_not_use_global_file(self):
        with self.assertRaises(ValueError):
            intent.session_key({}, "boot")

    def test_missing_file_starts_off_and_same_session_restores_both_states(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "state.json"
            self.assertEqual(
                intent.load(path, "key"), {"found": False, "enabled": False}
            )
            for value in (True, False):
                intent.save(path, "key", value)
                self.assertEqual(
                    intent.load(path, "key"), {"found": True, "enabled": value}
                )
                self.assertEqual(path.stat().st_mode & 0o777, 0o600)
            self.assertEqual(list(Path(directory).glob(".keep-awake-*")), [])

    def test_atomic_replace_failure_preserves_old_value_and_cleans_temporary(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "state.json"
            intent.save(path, "key", True)
            with (
                patch.object(intent.os, "replace", side_effect=OSError("write failed")),
                self.assertRaises(OSError),
            ):
                intent.save(path, "key", False)
            self.assertTrue(intent.load(path, "key")["enabled"])
            self.assertEqual(list(Path(directory).glob(".keep-awake-*")), [])

    def test_corrupt_wrong_session_and_nonboolean_values_are_errors(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "state.json"
            intent.save(path, "key", True)
            for value in [
                "invalid",
                "[]",
                "x" * 4097,
                json.dumps({"version": 1, "session": "other", "enabled": True}),
                json.dumps({"version": 1, "session": "key", "enabled": 1}),
            ]:
                path.write_text(value)
                with self.assertRaises(ValueError):
                    intent.load(path, "key")

    def test_symlinks_and_world_readable_state_are_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "state.json"
            intent.save(path, "key", True)
            link = Path(directory) / "link"
            link.symlink_to(path)
            with self.assertRaises(OSError):
                intent.load(link, "key")
            path.chmod(0o644)
            with self.assertRaises(ValueError):
                intent.load(path, "key")

    def test_session_files_are_separate_in_same_runtime_directory(self):
        with tempfile.TemporaryDirectory() as directory:
            env = {
                "XDG_RUNTIME_DIR": directory,
                "HYPRLAND_INSTANCE_SIGNATURE": "session-a",
            }
            path, key = intent.state_path(env)
            intent.save(path, key, True)
            env["HYPRLAND_INSTANCE_SIGNATURE"] = "session-b"
            other, other_key = intent.state_path(env)
            self.assertNotEqual(path, other)
            self.assertFalse(intent.load(other, other_key)["found"])
            self.assertTrue(intent.load(path, key)["enabled"])

    def test_unsafe_runtime_directory_and_nonboolean_save_are_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            root.chmod(0o755)
            with self.assertRaises(ValueError):
                intent.state_path(
                    {
                        "XDG_RUNTIME_DIR": directory,
                        "HYPRLAND_INSTANCE_SIGNATURE": "session",
                    }
                )
            for value in (1, "true", None):
                with self.assertRaises(ValueError):
                    intent.save(root / "state.json", "key", value)


if __name__ == "__main__":
    unittest.main()

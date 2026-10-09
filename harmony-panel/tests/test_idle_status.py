import importlib.util
import subprocess
import sys
import unittest
from pathlib import Path
from unittest.mock import Mock

panel = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(panel))
spec = importlib.util.spec_from_file_location("idle_status", panel / "idle_status.py")
idle = importlib.util.module_from_spec(spec)
spec.loader.exec_module(idle)
sys.path.pop(0)


def state(active):
    return "LoadState=loaded\nActiveState=" + active + "\n"


class IdleTests(unittest.TestCase):
    def test_active_and_inactive_are_confirmed_opposites(self):
        for active, expected in [("active", False), ("inactive", True)]:
            runner = Mock(return_value=state(active))
            self.assertEqual(
                idle.collect(runner=runner), {"enabled": expected, "error": ""}
            )
            self.assertEqual(runner.call_count, 1)

    def test_missing_failed_transitioning_and_malformed_are_unknown(self):
        for output in [
            "",
            "LoadState=not-found\nActiveState=inactive",
            state("failed"),
            state("activating"),
            state("deactivating"),
        ]:
            runner = Mock(return_value=output)
            result = idle.collect(True, runner)
            self.assertIsNone(result["enabled"])
            self.assertTrue(result["error"])
            self.assertEqual(runner.call_count, 1)

    def test_command_errors_block_toggle(self):
        for error in [
            FileNotFoundError(),
            subprocess.TimeoutExpired("systemctl", 5),
            subprocess.CalledProcessError(1, "systemctl"),
        ]:
            runner = Mock(side_effect=error)
            result = idle.collect(True, runner)
            self.assertIsNone(result["enabled"])
            self.assertTrue(result["error"])
            self.assertEqual(runner.call_count, 1)

    def test_toggle_directions_read_back_and_refresh_waybar(self):
        for before, after in [("active", "inactive"), ("inactive", "active")]:
            runner = Mock(side_effect=[state(before), "", state(after), ""])
            result = idle.collect(True, runner)
            self.assertEqual(result, {"enabled": after == "inactive", "error": ""})
            self.assertEqual(
                runner.call_args_list[1].args[0],
                [str(Path.home() / ".local/bin/idle-toggle")],
            )
            self.assertEqual(
                runner.call_args.args[0], ["pkill", "-SIGRTMIN+9", "waybar"]
            )

    def test_success_exit_with_failed_state_change_is_not_success(self):
        result = idle.collect(
            True, Mock(side_effect=[state("active"), "", state("active"), ""])
        )
        self.assertFalse(result["enabled"])
        self.assertIn("not confirmed", result["error"])

    def test_action_failure_reads_back_partial_success(self):
        result = idle.collect(
            True,
            Mock(
                side_effect=[
                    state("active"),
                    subprocess.CalledProcessError(1, "idle-toggle"),
                    state("inactive"),
                    "",
                ]
            ),
        )
        self.assertTrue(result["enabled"])
        self.assertIn("action failed", result["error"])

    def test_readback_failure_unknown(self):
        result = idle.collect(
            True, Mock(side_effect=[state("active"), "", ValueError(), ""])
        )
        self.assertIsNone(result["enabled"])
        self.assertIn("after action", result["error"])


if __name__ == "__main__":
    unittest.main()

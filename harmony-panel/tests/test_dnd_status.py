import importlib.util
import json
import subprocess
import unittest
from pathlib import Path
from unittest.mock import Mock

spec = importlib.util.spec_from_file_location(
    "dnd_status", Path(__file__).resolve().parents[1] / "dnd_status.py"
)
dnd = importlib.util.module_from_spec(spec)
spec.loader.exec_module(dnd)


def modes(*values):
    return json.dumps({"type": "as", "data": [list(values)]})


class DndTests(unittest.TestCase):
    def test_modes_use_exact_membership_and_read_only_nonactivation(self):
        for values, expected in [
            ((), False),
            (("default",), False),
            (("do-not-disturb",), True),
            (("not-do-not-disturb",), False),
        ]:
            runner = Mock(return_value=modes(*values))
            self.assertEqual(
                dnd.collect(runner=runner), {"enabled": expected, "error": ""}
            )
            self.assertEqual(runner.call_count, 1)
            self.assertIn("--auto-start=no", runner.call_args.args[0])

    def test_read_failures_are_unknown_and_block_toggle(self):
        for failure in [
            FileNotFoundError(),
            subprocess.TimeoutExpired("busctl", 2),
            subprocess.CalledProcessError(1, "busctl"),
            ValueError(),
        ]:
            runner = Mock(side_effect=failure)
            result = dnd.collect(True, runner)
            self.assertIsNone(result["enabled"])
            self.assertTrue(result["error"])
            self.assertEqual(runner.call_count, 1)

    def test_malformed_modes_never_report_off(self):
        for raw in [
            "",
            "null",
            "[]",
            "{}",
            '{"type":"as","data":[null]}',
            '{"type":"as","data":[[1]]}',
        ]:
            result = dnd.collect(runner=Mock(return_value=raw))
            self.assertIsNone(result["enabled"])
            self.assertTrue(result["error"])

    def test_toggle_both_directions_reuses_helper_and_confirms(self):
        for before, after in [
            (modes(), modes("do-not-disturb")),
            (modes("do-not-disturb"), modes()),
        ]:
            runner = Mock(side_effect=[before, "", after, ""])
            result = dnd.collect(True, runner)
            self.assertEqual(result["enabled"], "do-not-disturb" in after)
            self.assertEqual(result["error"], "")
            self.assertEqual(
                runner.call_args_list[1].args[0],
                [str(Path.home() / ".local/bin/dnd-toggle")],
            )
            self.assertEqual(
                runner.call_args_list[-1].args[0], ["pkill", "-SIGRTMIN+8", "waybar"]
            )

    def test_failed_action_still_reads_actual_state_and_refreshes_waybar(self):
        runner = Mock(
            side_effect=[
                modes(),
                subprocess.CalledProcessError(1, "toggle"),
                modes("do-not-disturb"),
                "",
            ]
        )
        result = dnd.collect(True, runner)
        self.assertTrue(result["enabled"])
        self.assertIn("action failed", result["error"])
        self.assertEqual(runner.call_count, 4)

    def test_unconfirmed_action_reports_error(self):
        result = dnd.collect(True, Mock(side_effect=[modes(), "", modes(), ""]))
        self.assertFalse(result["enabled"])
        self.assertIn("not confirmed", result["error"])

    def test_failed_readback_is_unknown(self):
        result = dnd.collect(True, Mock(side_effect=[modes(), "", ValueError(), ""]))
        self.assertIsNone(result["enabled"])
        self.assertIn("after DND action", result["error"])

    def test_waybar_absence_is_normal_but_other_failures_surface(self):
        for code in [1, 2, 124]:
            runner = Mock(
                side_effect=[
                    modes(),
                    "",
                    modes("do-not-disturb"),
                    subprocess.CalledProcessError(code, "pkill"),
                ]
            )
            result = dnd.collect(True, runner)
            self.assertEqual(bool(result["error"]), code != 1)


if __name__ == "__main__":
    unittest.main()

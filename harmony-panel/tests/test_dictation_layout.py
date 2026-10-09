"""Dictation stays out of the production clock; retain centered collision handling."""

from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import test_bar_spacing as bar

PANEL = Path(__file__).resolve().parents[1]


class LayoutTests(unittest.TestCase):
    def test_dictation_states_leave_clock_centered_without_a_bar_indicator(self):
        self.assertNotRegex((PANEL / "PanelInstance.qml").read_text(), r"\bDictationIndicator\s*\{")
        source = bar.SOURCE.replace("id: serviceData", "id: serviceData\n        property var dictationState: null")
        source = source.replace('clock: geometry(named(canvas, "panelClock")),',
                                 'clock: geometry(named(canvas, "panelClock")), hasDictation: named(canvas, "panelDictation") !== null,')
        scenarios = [
            (1200, "recording", "1:05", True),
            (1200, "recording", "Recording", True),
            (1200, "transcribing", "Transcribing", True),
            (1200, "unknown", "Dictation unknown", True),
            (1200, "idle", "", True),
            # The seven-module row is 76 wider than the legacy five; 752 keeps the
            # clearance the five-module row had at 600, and 600 now collides.
            (752, "transcribing", "Transcribing", True),
            (600, "transcribing", "Transcribing", False),
            (400, "transcribing", "Transcribing", False),
        ]
        with patch.object(bar, "SOURCE", source):
            for width, state, label, visible in scenarios:
                with self.subTest(width=width, state=state), tempfile.TemporaryDirectory(
                         prefix="dictation-layout-", dir="/tmp/opencode") as directory:
                    setup = f'services.dictationState = {{feedback: "{label}", snapshot: {{state: "{state}"}}}};'
                    result, image = bar.render_panel(Path(directory), setup, width)
                    image.close()
                    clock = result["clock"]
                    self.assertFalse(result["hasDictation"])
                    self.assertEqual(clock["x"] + clock["width"] / 2, width / 2)
                    self.assertEqual(clock["y"] + clock["height"] / 2, result["height"] / 2)
                    self.assertGreater(clock["width"], 0)
                    self.assertEqual(clock["visible"], visible)
                    first = min(result["modules"], key=lambda module: module["x"])
                    if visible:
                        self.assertLessEqual(clock["x"] + clock["width"] + 8, first["x"])
                    else:
                        self.assertGreater(clock["x"] + clock["width"] + 8, first["x"])
                    modules = sorted(result["modules"], key=lambda module: module["x"])
                    for left, right in zip(modules, modules[1:]):
                        self.assertLessEqual(left["x"] + left["width"], right["x"])


if __name__ == "__main__":
    unittest.main()

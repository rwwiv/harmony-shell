"""Dictation stays out of the production bar, so the clock keeps the centre."""

from pathlib import Path
import unittest

PANEL = Path(__file__).resolve().parents[1]


class LayoutTests(unittest.TestCase):
    def test_panel_instantiates_no_dictation_indicator(self):
        self.assertNotRegex((PANEL / "PanelInstance.qml").read_text(), r"\bDictationIndicator\s*\{")


if __name__ == "__main__":
    unittest.main()

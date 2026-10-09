"""Keep literal durations out of panel compositions, with explicit exceptions."""

import re
import tempfile
import unittest
from pathlib import Path

PANEL = Path(__file__).resolve().parents[1]
DURATION = re.compile(r"\bduration:\s*[^\n]*\d")
ALLOWLIST = {
    "CalendarMenu.qml": {"duration: 450", "duration: 200"},
    "TrayButton.qml": {"duration: 200"},
    "OsdState.qml": {"property int duration: 1200"},
}


def duration_errors(root, allowlist=ALLOWLIST):
    errors = []
    seen = set()
    for path in sorted(root.glob("*.qml")):
        text = path.read_text()
        lines = text.splitlines()
        for match in DURATION.finditer(text):
            number = text.count("\n", 0, match.start()) + 1
            stripped = lines[number - 1].strip()
            seen.add((path.name, stripped))
            if stripped not in allowlist.get(path.name, set()):
                errors.append(f"{path}:{number}: unexpected literal: {stripped}")
    for filename, lines in sorted(allowlist.items()):
        for line in sorted(lines):
            if (filename, line) not in seen:
                errors.append(f"{root / filename}: missing allowlisted text: {line}")
    return errors


class MotionLiteralTests(unittest.TestCase):
    def test_panel_compositions_use_tokens_or_exact_exceptions(self):
        errors = duration_errors(PANEL)
        self.assertEqual(errors, [], "\n".join(errors))

    def test_unlisted_duration_reports_file_and_line(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            path = root / "Example.qml"
            path.write_text("Item {\n    duration: 150\n}\n")
            self.assertEqual(
                duration_errors(root, {}),
                [f"{path}:2: unexpected literal: duration: 150"],
            )

    def test_allowlisted_text_in_wrong_file_reports_file_and_line(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            path = root / "Example.qml"
            path.write_text("Item {\n    duration: 200\n}\n")
            errors = duration_errors(root, {"TrayButton.qml": {"duration: 200"}})
            self.assertIn(f"{path}:2: unexpected literal: duration: 200", errors)
            self.assertIn(
                f"{root / 'TrayButton.qml'}: missing allowlisted text: duration: 200",
                errors,
            )

    def test_removed_allowlisted_text_fails(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "TrayButton.qml").write_text("Item {}\n")
            self.assertEqual(
                duration_errors(root, {"TrayButton.qml": {"duration: 200"}}),
                [f"{root / 'TrayButton.qml'}: missing allowlisted text: duration: 200"],
            )

    def test_nested_fixtures_and_named_tokens_are_out_of_scope(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "tests").mkdir()
            (root / "tests" / "Fixture.qml").write_text("duration: 150\n")
            (root / "Example.qml").write_text(
                "duration: Style.contentMotionDuration\ninterval: 150\n"
            )
            self.assertEqual(duration_errors(root, {}), [])


if __name__ == "__main__":
    unittest.main()

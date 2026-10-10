"""Shared QML and JS must load independently of their symlinked URL."""

import re
import unittest
from pathlib import Path

COMPONENTS = Path(__file__).resolve().parents[2] / "components"
IMPORT = re.compile(r"^[ \t]*\.?import[ \t]+[^\n]+", re.MULTILINE)


class ComponentLayeringTests(unittest.TestCase):
    def test_shared_imports_stay_inside_components(self):
        violations = []
        for path in sorted(COMPONENTS.iterdir()):
            if path.suffix not in {".qml", ".js"}:
                continue
            source = path.read_text()
            for match in IMPORT.finditer(source):
                if ".." in match[0] or "harmony-panel" in match[0]:
                    line = source.count("\n", 0, match.start()) + 1
                    violations.append(f"{path.name}:{line}: {match[0].strip()}")
        self.assertEqual(violations, [])

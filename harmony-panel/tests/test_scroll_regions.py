"""Keep every production scroll region on Harmony's shared popup primitives."""

import re
import tempfile
import unittest
from pathlib import Path


PANEL = Path(__file__).resolve().parents[1]
COMPONENTS = PANEL.parents[0] / "components"
VIEW_DECLARATION = re.compile(r"\b(ListView|Flickable|GridView|ScrollView)\s*\{")
EDGE_FADE_DECLARATION = re.compile(r"\bPopupEdgeFade\s*\{")
IDENTIFIER = re.compile(r"^\s*id:\s*([A-Za-z_]\w*)\s*$", re.MULTILINE)
VIEW_PROPERTY = re.compile(r"^\s*view:\s*([A-Za-z_]\w*)\s*$", re.MULTILINE)
NATIVE_SCROLLBAR = re.compile(r"\b(?:Controls\.)?ScrollBar\s*\{")

# Exceptions must say why a declaration cannot use PopupEdgeFade. No exceptions
# exist today; retaining this explicit map makes any future exemption reviewable.
ALLOWLIST: dict[str, str] = {}


def closing_brace(source, opening):
    depth = 0
    for offset in range(opening, len(source)):
        if source[offset] == "{":
            depth += 1
        elif source[offset] == "}":
            depth -= 1
            if depth == 0:
                return offset
    raise ValueError("unterminated QML declaration")


def line_number(source, offset):
    return source.count("\n", 0, offset) + 1


def popup_edge_fade_views(source, start, end):
    views = set()
    for match in EDGE_FADE_DECLARATION.finditer(source, start, end):
        body_end = closing_brace(source, match.end() - 1)
        if body_end > end:
            continue
        view = VIEW_PROPERTY.search(source, match.end(), body_end)
        if view:
            views.add(view.group(1))
    return views


def scroll_region_errors(paths, allowlist=ALLOWLIST):
    errors = []
    for path in sorted(paths):
        source = path.read_text()
        fades = popup_edge_fade_views(source, 0, len(source))
        for match in VIEW_DECLARATION.finditer(source):
            start = match.end() - 1
            end = closing_brace(source, start)
            line = line_number(source, match.start())
            key = f"{path.name}:{line}"
            if key in allowlist:
                continue
            identifier = IDENTIFIER.search(source, match.end(), end)
            if not identifier:
                errors.append(f"{path}:{line}: {match.group(1)} has no id for PopupEdgeFade")
            elif identifier.group(1) not in fades:
                errors.append(f"{path}:{line}: {match.group(1)} {identifier.group(1)} lacks PopupEdgeFade")
        for match in NATIVE_SCROLLBAR.finditer(source):
            if path.name == "PopupScrollIndicator.qml" and match.group(0).startswith("Controls."):
                continue
            errors.append(f"{path}:{line_number(source, match.start())}: native ScrollBar is not allowed")
    return errors


def production_qml(root):
    return [
        path
        for path in root.rglob("*.qml")
        if "tests" not in path.relative_to(root).parts and "dmenu" not in path.relative_to(root).parts
    ]


class ScrollRegionTests(unittest.TestCase):
    def test_production_regions_have_edge_fades_and_shared_indicators(self):
        paths = production_qml(PANEL) + production_qml(COMPONENTS)
        self.assertEqual(scroll_region_errors(paths), [])

    def test_missing_fade_reports_region_identifier(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "Example.qml"
            path.write_text("Item {\n    ListView {\n        id: entries\n    }\n}\n")
            self.assertEqual(
                scroll_region_errors([path]),
                [f"{path}:2: ListView entries lacks PopupEdgeFade"],
            )

    def test_native_scrollbar_reports_file_and_line(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "Example.qml"
            path.write_text("Item {\n    Controls.ScrollBar { }\n}\n")
            self.assertEqual(
                scroll_region_errors([path]),
                [f"{path}:2: native ScrollBar is not allowed"],
            )


if __name__ == "__main__":
    unittest.main()

"""Keep every production scroll region on Harmony's shared popup primitives."""

import re
import tempfile
import unittest
from pathlib import Path


PANEL = Path(__file__).resolve().parents[1]
COMPONENTS = PANEL.parents[0] / "components"
VIEW_DECLARATION = re.compile(r"\b(ListView|Flickable|GridView|ScrollView)\s*\{")
CHOICE_LIST_DECLARATION = re.compile(r"\bPopupChoiceList\s*\{")
EDGE_FADE_DECLARATION = re.compile(r"\bPopupEdgeFade\s*\{")
IDENTIFIER = re.compile(r"^\s*id:\s*([A-Za-z_]\w*)\s*$", re.MULTILINE)
VIEW_PROPERTY = re.compile(r"^\s*view:\s*([A-Za-z_]\w*)\s*$", re.MULTILINE)
NATIVE_SCROLLBAR = re.compile(r"\b(?:Controls\.)?ScrollBar\s*\{")

# Exceptions must say why a declaration cannot use PopupEdgeFade, and are keyed by
# file name and view id so that an edit above the view does not invalidate one. An
# exempt view must carry no PopupEdgeFade (exempt_region_errors).
#
# A select peeks instead of fading (design language rule 16): it is capped to a few
# rows and floats over other controls, so a ramp smudges its hovered row and lets
# those controls show through. Past its cap it shows half of the next row instead.
ALLOWLIST: dict[str, str] = {
    "CaptureView.qml:choices": "select: Capture's capped mode chooser peeks instead of fading",
    "ReminderMenu.qml:choices": "select: Reminder's capped duration chooser peeks instead of fading",
    "PopupChoiceList.qml:root": (
        "select: the list under Audio's devices, Battery's profiles, PopupChoice and PopupSelector"
    ),
    "VpnMenu.qml:list": (
        "select: Tailscale's account and exit-node lists, which peek once C4.3b swaps in PopupSelector"
    ),
}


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
            identifier = IDENTIFIER.search(source, match.end(), end)
            if not identifier:
                errors.append(f"{path}:{line}: {match.group(1)} has no id for PopupEdgeFade")
            elif f"{path.name}:{identifier.group(1)}" in allowlist:
                continue
            elif identifier.group(1) not in fades:
                errors.append(f"{path}:{line}: {match.group(1)} {identifier.group(1)} lacks PopupEdgeFade")
        for match in NATIVE_SCROLLBAR.finditer(source):
            if path.name == "PopupScrollIndicator.qml" and match.group(0).startswith("Controls."):
                continue
            errors.append(f"{path}:{line_number(source, match.start())}: native ScrollBar is not allowed")
    return errors


def exempt_region_errors(paths, allowlist=ALLOWLIST):
    """Each exemption names a real scroll view, and that view carries no PopupEdgeFade."""
    errors = []
    named = set()
    for path in sorted(paths):
        source = path.read_text()
        fades = popup_edge_fade_views(source, 0, len(source))
        for match in VIEW_DECLARATION.finditer(source):
            end = closing_brace(source, match.end() - 1)
            identifier = IDENTIFIER.search(source, match.end(), end)
            if not identifier or f"{path.name}:{identifier.group(1)}" not in allowlist:
                continue
            name = identifier.group(1)
            named.add(f"{path.name}:{name}")
            if name in fades:
                where = f"{path}:{line_number(source, match.start())}"
                errors.append(f"{where}: {match.group(1)} {name} is exempt and must not carry PopupEdgeFade")
    errors.extend(f"{key}: exemption names no scroll region" for key in sorted(set(allowlist) - named))
    return errors


def choice_list_fade_errors(paths):
    """A PopupChoiceList is a select wherever a consumer declares it, so it never fades."""
    errors = []
    for path in sorted(paths):
        source = path.read_text()
        fades = popup_edge_fade_views(source, 0, len(source))
        for match in CHOICE_LIST_DECLARATION.finditer(source):
            end = closing_brace(source, match.end() - 1)
            identifier = IDENTIFIER.search(source, match.end(), end)
            name = identifier.group(1) if identifier else None
            if name in fades:
                where = f"{path}:{line_number(source, match.start())}"
                errors.append(f"{where}: PopupChoiceList {name} is a select and must not carry PopupEdgeFade")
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

    def test_selects_peek_and_carry_no_edge_fade(self):
        paths = production_qml(PANEL) + production_qml(COMPONENTS)
        self.assertEqual(exempt_region_errors(paths), [])
        self.assertEqual(choice_list_fade_errors(paths), [])

    def test_exempt_region_is_not_asked_for_a_fade(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "Example.qml"
            path.write_text("Item {\n    ListView {\n        id: entries\n    }\n}\n")
            exemption = {"Example.qml:entries": "select"}
            self.assertEqual(scroll_region_errors([path], exemption), [])
            self.assertEqual(exempt_region_errors([path], exemption), [])
            self.assertEqual(
                scroll_region_errors([path], {}),
                [f"{path}:2: ListView entries lacks PopupEdgeFade"],
            )

    def test_exempt_region_that_gains_a_fade_is_reported(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "Example.qml"
            path.write_text(
                "Item {\n    ListView {\n        id: entries\n        PopupEdgeFade {\n"
                "            view: entries\n        }\n    }\n}\n"
            )
            self.assertEqual(
                exempt_region_errors([path], {"Example.qml:entries": "select"}),
                [f"{path}:2: ListView entries is exempt and must not carry PopupEdgeFade"],
            )

    def test_exemption_naming_no_scroll_region_is_reported(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "Example.qml"
            path.write_text("Item {\n    ListView {\n        id: entries\n    }\n}\n")
            self.assertEqual(
                exempt_region_errors([path], {"Example.qml:renamed": "select"}),
                ["Example.qml:renamed: exemption names no scroll region"],
            )

    def test_choice_list_with_a_fade_is_reported(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "Example.qml"
            path.write_text(
                "Item {\n    PopupChoiceList {\n        id: devices\n    }\n"
                "    PopupEdgeFade {\n        view: devices\n    }\n}\n"
            )
            self.assertEqual(
                choice_list_fade_errors([path]),
                [f"{path}:2: PopupChoiceList devices is a select and must not carry PopupEdgeFade"],
            )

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

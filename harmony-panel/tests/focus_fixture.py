"""Copy focus ownership with an inert native grab for service-free fixtures."""

from pathlib import Path

PANEL = Path(__file__).parents[1]


def install_focus_handoff(root):
    source = (PANEL / "NativeFocusHandoff.qml").read_text()
    source = source.replace("import Quickshell\n", "").replace("import Quickshell.Hyprland\n", "")
    source = source.replace("Scope {", "Item {").replace("HyprlandFocusGrab {", "FakeFocusGrab {")
    (root / "NativeFocusHandoff.qml").write_text(source)
    (root / "FocusHandoffPolicy.js").write_text((PANEL / "FocusHandoffPolicy.js").read_text())
    (root / "FakeFocusGrab.qml").write_text(
        "import QtQuick\nQtObject { property var windows: []; property bool active: false; signal cleared }"
    )

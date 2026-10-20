"""Copy focus ownership with an inert native grab for service-free fixtures."""

from pathlib import Path

PANEL = Path(__file__).parents[1]


def install_outside_stub(root):
    (root / "OutsidePressBroker.qml").write_text(
        "import QtQuick\nQtObject { property bool enabled: false; property int opening: 0; "
        "property var surfaces: []; property var innerLayers: []; property string role: ''; "
        "property bool admitBars: true; property bool armed: false; "
        "signal acknowledged; signal observedPress; signal dismissed; "
        "onEnabledChanged: if (!enabled) armed = false; "
        "onOpeningChanged: armed = false; onInnerLayersChanged: armed = false; "
        "function acceptRegistration() { armed = enabled; acknowledged(); } }"
    )


def install_focus_handoff(root):
    install_outside_stub(root)
    source = (PANEL / "NativeFocusHandoff.qml").read_text()
    source = source.replace("import Quickshell\n", "").replace("import Quickshell.Hyprland\n", "")
    source = source.replace("Scope {", "Item {").replace("HyprlandFocusGrab {", "FakeFocusGrab {")
    (root / "NativeFocusHandoff.qml").write_text(source)
    (root / "FocusHandoffPolicy.js").write_text((PANEL / "FocusHandoffPolicy.js").read_text())
    (root / "FakeFocusGrab.qml").write_text(
        "import QtQuick\nQtObject { property var windows: []; property bool active: false; signal cleared }"
    )

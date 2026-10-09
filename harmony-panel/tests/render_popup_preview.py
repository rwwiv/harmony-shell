"""Render service-free popup previews with synthetic data and the live palette."""

import argparse
import json
import os
import sys
from pathlib import Path

os.environ["QT_QPA_PLATFORM"] = "offscreen"
os.environ["QT_SCALE_FACTOR"] = "1"
from PySide6.QtCore import QTimer, QUrl
from PySide6.QtGui import QGuiApplication
from PySide6.QtQuick import QQuickView


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument(
        "--panel",
        choices=(
            "network",
            "audio",
            "dictation",
            "dropdowns",
            "battery",
            "bluetooth",
            "vpn",
            "controls",
            "controls-menu",
            "symbols",
            "heavy",
            "osd",
        ),
        default="network",
    )
    parser.add_argument(
        "--sections", action="store_true", help="Compact Network review"
    )
    args = parser.parse_args()
    if args.sections and args.panel != "network":
        parser.error("--sections applies only to Network")
    target = args.output.expanduser()
    if target.exists():
        raise SystemExit("Refusing to overwrite preview")
    # Status artwork uses shader masks, which software rendering omits.
    shader_artwork = args.panel in ("battery", "bluetooth", "vpn", "controls-menu", "symbols", "heavy")
    os.environ["QT_QUICK_BACKEND"] = "rhi" if shader_artwork else "software"
    if shader_artwork:
        os.environ["QSG_RHI_BACKEND"] = "opengl"
    app = QGuiApplication([sys.argv[0]])
    view = QQuickView()
    settings = Path.home() / ".config/harmony-panel/settings.json"
    appearance = (
        json.loads(settings.read_text()).get("appearance", {})
        if settings.exists()
        else {}
    )
    view.setInitialProperties(
        {"settingsJson": json.dumps({"appearance": appearance})}
    )
    source = (
        "ChoiceDropdownPreview.qml"
        if args.panel == "dropdowns"
        else
        "HeavyFamilyPreview.qml"
        if args.panel == "heavy"
        else "HarmonySymbolPreview.qml"
        if args.panel == "symbols"
        else "BatteryPanelPreview.qml"
        if args.panel == "battery"
        else "BluetoothPanelPreview.qml"
        if args.panel == "bluetooth"
        else "VpnPanelPreview.qml"
        if args.panel == "vpn"
        else "ControlsPanelPreview.qml"
        if args.panel == "controls-menu"
        else "OsdSurfacePreview.qml"
        if args.panel == "osd"
        else "ControlShapePreview.qml"
        if args.panel == "controls"
        else "AudioPanelPreview.qml"
        if args.panel == "audio"
        else "DictationPanelPreview.qml"
        if args.panel == "dictation"
        else "NetworkSectionsPreview.qml"
        if args.sections
        else "NetworkPanelPreview.qml"
    )
    view.setSource(QUrl.fromLocalFile(str(Path(__file__).with_name(source))))
    if view.status() == QQuickView.Error:
        for error in view.errors():
            print(error.toString(), file=sys.stderr)
        raise SystemExit("Preview failed to load")
    view.show()

    def capture():
        try:
            image = view.grabWindow()
            if image.isNull():
                raise RuntimeError("Empty preview")
            target.parent.mkdir(parents=True, exist_ok=True)
            if not image.save(str(target)):
                raise RuntimeError("Cannot save preview")
        except (OSError, RuntimeError) as error:
            print(f"Preview capture failed: {error}", file=sys.stderr)
            app.exit(1)
        else:
            app.quit()

    QTimer.singleShot(800, capture)
    return app.exec()


if __name__ == "__main__":
    sys.exit(main())

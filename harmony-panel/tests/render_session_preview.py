"""Render production SessionMenu with inert controller, native logical scale."""

import argparse
import json
import os
import sys
from pathlib import Path

os.environ["QT_QPA_PLATFORM"] = "offscreen"
os.environ["QT_SCALE_FACTOR"] = "1"
os.environ["QT_QUICK_BACKEND"] = "rhi"
os.environ["QSG_RHI_BACKEND"] = "opengl"
from PySide6.QtCore import QTimer, QUrl, Qt
from PySide6.QtGui import QGuiApplication
from PySide6.QtQuick import QQuickView
from PySide6.QtTest import QTest


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    target = parser.parse_args().output.expanduser()
    if target.exists():
        raise SystemExit("Refusing to overwrite preview")
    app = QGuiApplication([sys.argv[0]])
    view = QQuickView()
    settings = Path.home() / ".config/harmony-panel/settings.json"
    appearance = json.loads(settings.read_text()).get("appearance", {}) if settings.exists() else {}
    view.setInitialProperties({"settingsJson": json.dumps({"appearance": appearance})})
    view.setSource(QUrl.fromLocalFile(str(Path(__file__).with_name("SessionPanelPreview.qml"))))
    if view.status() == QQuickView.Error:
        raise SystemExit("Preview failed to load")
    view.show()
    view.requestActivate()

    def capture():
        # Exercise real Qt keyboard navigation on the inert confirmation fixture.
        QTest.keyClick(view, Qt.Key_Tab)
        QTest.keyClick(view, Qt.Key_Tab)
        image = view.grabWindow()
        target.parent.mkdir(parents=True, exist_ok=True)
        if image.isNull() or not image.save(str(target)):
            print("Session preview capture failed", file=sys.stderr)
            app.exit(1)
        else:
            app.quit()

    QTimer.singleShot(800, capture)
    return app.exec()


if __name__ == "__main__":
    sys.exit(main())

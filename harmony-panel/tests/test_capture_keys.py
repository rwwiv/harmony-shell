"""Cross-surface keyboard activation with inert controllers and an offscreen window."""

import os
import tempfile
import unittest
from pathlib import Path

os.environ["QT_QPA_PLATFORM"] = "offscreen"
os.environ.setdefault("QT_QUICK_BACKEND", "software")

from PySide6.QtCore import QCoreApplication, QEvent, Qt, QUrl
from PySide6.QtGui import QGuiApplication, QKeyEvent
from PySide6.QtQuick import QQuickView
from PySide6.QtTest import QTest

PANEL = Path(__file__).resolve().parents[1]


class CaptureKeyTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        # With Qt's GLib event dispatcher in the process, a GLib.MainLoop thread on the default
        # GMainContext never dispatches, and test_toggle_monitor's fake D-Bus service runs in
        # one. QT_NO_GLIB only matters while the application is constructed; it is restored
        # afterwards so child processes keep the default.
        app = QGuiApplication.instance()
        if app is None:
            previous = os.environ.get("QT_NO_GLIB")
            os.environ["QT_NO_GLIB"] = "1"
            try:
                app = QGuiApplication([])
            finally:
                if previous is None:
                    del os.environ["QT_NO_GLIB"]
                else:
                    os.environ["QT_NO_GLIB"] = previous
        cls.app = app

    def test_held_controls_return_does_not_commit_new_capture_surface(self):
        for key in (Qt.Key_Return, Qt.Key_Enter):
            with (
                self.subTest(key=key),
                tempfile.TemporaryDirectory(
                    prefix="capture-keys-", dir="/tmp/opencode"
                ) as directory,
            ):
                path = Path(directory) / "preview.qml"
                path.write_text(f'''import QtQuick
import "{PANEL.as_uri()}" as Panel
Item {{
    width: 500; height: 500
    property int commits: 0
    QtObject {{
        id: recorder
        property var active: false
        property var elapsedSeconds: null
        property bool stopBusy: false
        property string errorText: ""
    }}
    QtObject {{ id: captureController; property bool busy: false }}
    Panel.ControlsMenu {{
        id: controls
        width: 328; height: implicitHeight
        recordingController: recorder; captureController: captureController
        animationsEnabled: false
        onCaptureRequested: mode => {{ capture.visible = true; capture.reset(mode); }}
    }}
    Panel.CaptureView {{
        id: capture
        objectName: "captureView"
        y: 220; width: implicitWidth; height: implicitHeight
        visible: false; animationsEnabled: false; cachedMode: "text"
        onCommitted: parent.commits++
    }}
}}
''')
                view = QQuickView()
                try:
                    view.setSource(QUrl.fromLocalFile(str(path)))
                    self.assertEqual(view.status(), QQuickView.Ready, view.errors())
                    view.show()
                    QTest.qWait(20)
                    root = view.rootObject()
                    button = root.findChild(type(root), "recordCommand")
                    self.assertIsNotNone(button)
                    button.forceActiveFocus(Qt.TabFocusReason)
                    QTest.keyPress(view, key)
                    self.assertEqual(root.property("commits"), 0)
                    self.assertEqual(
                        view.activeFocusItem().objectName(), "capture.command.record"
                    )
                    for _ in range(3):
                        event = QKeyEvent(
                            QEvent.KeyPress, key, Qt.NoModifier, "", True, 1
                        )
                        QCoreApplication.sendEvent(view, event)
                    self.assertEqual(root.property("commits"), 0)
                    QTest.keyRelease(view, key)
                    self.assertEqual(root.property("commits"), 0)
                    QTest.keyClick(view, key)
                    self.assertEqual(root.property("commits"), 1)
                finally:
                    view.close()
                    view.deleteLater()
                    QCoreApplication.sendPostedEvents(None, QEvent.DeferredDelete)


if __name__ == "__main__":
    unittest.main()

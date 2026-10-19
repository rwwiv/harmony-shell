"""Real mouse/touchpad wheel delivery over history cards, without native hosts."""

import os
from pathlib import Path
import unittest

os.environ["QT_QPA_PLATFORM"] = "offscreen"
os.environ["QT_QUICK_BACKEND"] = "software"

from PySide6.QtCore import QCoreApplication, QMetaObject, QPoint, QPointF, QUrl, Qt
from PySide6.QtGui import QGuiApplication, QInputDevice, QPointingDevice, QWheelEvent
from PySide6.QtQml import QQmlComponent, QQmlEngine
from PySide6.QtTest import QTest


PANEL = Path(__file__).resolve().parents[1]
APP = QGuiApplication.instance() or QGuiApplication([])


class NotificationScrollTests(unittest.TestCase):
    def setUp(self):
        self.engine = QQmlEngine()
        self.addCleanup(self.engine.deleteLater)
        source = (PANEL / "NotificationListSurface.qml").read_text()
        types = source[source.index("    component Content: FocusScope {"):source.rfind("}")]
        fixture = '''pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import ".."
import "../components"
import "../components/PanelStyle.js" as Style
import "../Notifications.js" as Rules
import "../NotificationFrame.js" as Frame
Window {
    id: window
    width: 800; height: 600
    QtObject {
        id: fixtureController
        property var entries: []
        property var drawnIds: []
        property int unseen: 0
        function listMapped() {}
        function dismissEntry(entry, fromList) { return false; }
        function invokeEntry(entry, identifier) { return false; }
    }
    TYPES
    Content {
        id: content
        x: 100; y: 40; height: 320
        animationsEnabled: false
        surfaceActive: true
        controller: fixtureController
    }
    readonly property real offset: content.listView.contentY
    readonly property real swipe: content.slots.length ? content.slots[0].card.swipeOffset : 0
    readonly property bool swiping: content.slots.length ? content.slots[0].card.wheelSwiping : false
    readonly property real bodyOffset: content.slots.length ? content.slots[0].card.bodyViewport.contentY : 0
    readonly property point headerPoint: content.slots.length ? content.slots[0].card.mapToItem(window.contentItem, 80, 20) : Qt.point(0, 0)
    readonly property point bodyPoint: content.slots.length ? content.slots[0].card.bodyViewport.mapToItem(window.contentItem, 15, 10) : Qt.point(0, 0)
    readonly property point caretPoint: content.slots.length ? content.slots[0].card.expandControl.mapToItem(window.contentItem, 12, 12) : Qt.point(0, 0)
    readonly property point gapPoint: content.slots.length ? content.slots[0].card.mapToItem(window.contentItem, 80, content.slots[0].card.height + 4) : Qt.point(0, 0)
    function reset() { content.scroll.stop(); content.listView.contentY = 0; }
    function expandFirst() { content.slots[0].card.bodyExpanded = true; }
    Component.onCompleted: {
        const entries = [];
        for (let key = 12; key > 0; --key)
            entries.push({key:key, received:key, summary:"Message " + key,
                body:"A long message for scrolling over the card. ".repeat(8),
                members:[], actions:[], hints:{}, image:"", count:1});
        fixtureController.entries = entries;
        content.open(false);
        content.frameSubmitted(true);
    }
}
'''.replace("TYPES", types)
        self.component = QQmlComponent(self.engine)
        self.component.setData(fixture.encode(), QUrl.fromLocalFile(str(PANEL / "tests/ScrollFixture.qml")))
        self.window = self.component.create()
        self.assertIsNotNone(self.window, "\n".join(error.toString() for error in self.component.errors()))
        self.addCleanup(self.window.deleteLater)
        self.addCleanup(self.window.close)
        self.window.show()
        self.window.requestActivate()
        QTest.qWait(30)
        self.touchpad = QPointingDevice(
            "notification test touchpad", 11, QInputDevice.DeviceType.TouchPad,
            QPointingDevice.PointerType.Finger,
            QInputDevice.Capability.Position | QInputDevice.Capability.Scroll | QInputDevice.Capability.PixelScroll,
            1, 0,
        )
        self.timestamp = 1000

    def wheel(self, point, pixel, angle, phase, device):
        event = QWheelEvent(
            QPointF(point), QPointF(self.window.mapToGlobal(point.toPoint())),
            pixel, angle, Qt.NoButton, Qt.NoModifier, phase, False,
            Qt.MouseEventSource.MouseEventNotSynthesized, device,
        )
        self.timestamp += 20
        event.setTimestamp(self.timestamp)
        QCoreApplication.sendEvent(self.window, event)
        APP.processEvents()

    def test_mouse_wheel_scrolls_over_header_body_caret_and_gap(self):
        for name in ("headerPoint", "bodyPoint", "caretPoint", "gapPoint"):
            with self.subTest(region=name):
                QMetaObject.invokeMethod(self.window, "reset")
                self.wheel(self.window.property(name), QPoint(), QPoint(0, -120),
                           Qt.ScrollPhase.NoScrollPhase, QPointingDevice.primaryPointingDevice())
                self.assertEqual(self.window.property("offset"), 48)

    def test_touchpad_scrolls_over_header_body_caret_and_gap(self):
        for name in ("headerPoint", "bodyPoint", "caretPoint", "gapPoint"):
            with self.subTest(region=name):
                QMetaObject.invokeMethod(self.window, "reset")
                point = self.window.property(name)
                self.wheel(point, QPoint(), QPoint(), Qt.ScrollPhase.ScrollBegin, self.touchpad)
                self.wheel(point, QPoint(0, -45), QPoint(0, -120), Qt.ScrollPhase.ScrollUpdate, self.touchpad)
                self.assertEqual(self.window.property("offset"), 45)
                self.wheel(point, QPoint(), QPoint(), Qt.ScrollPhase.ScrollEnd, self.touchpad)

    def test_horizontal_touchpad_swipe_is_not_history_scroll(self):
        point = self.window.property("bodyPoint")
        self.wheel(point, QPoint(12, 0), QPoint(120, 0), Qt.ScrollPhase.ScrollBegin, self.touchpad)
        self.assertGreater(self.window.property("swipe"), 0)
        self.assertEqual(self.window.property("offset"), 0)
        self.wheel(point, QPoint(), QPoint(), Qt.ScrollPhase.ScrollEnd, self.touchpad)
        self.assertFalse(self.window.property("swiping"))

    def test_diagonal_gestures_route_to_the_dominant_axis(self):
        point = self.window.property("bodyPoint")
        self.wheel(point, QPoint(5, -45), QPoint(10, -120), Qt.ScrollPhase.ScrollUpdate, self.touchpad)
        self.assertEqual(self.window.property("offset"), 45)
        self.assertEqual(self.window.property("swipe"), 0)
        self.wheel(point, QPoint(), QPoint(), Qt.ScrollPhase.ScrollEnd, self.touchpad)
        QMetaObject.invokeMethod(self.window, "reset")
        point = self.window.property("bodyPoint")
        self.wheel(point, QPoint(35, -4), QPoint(120, -10), Qt.ScrollPhase.ScrollUpdate, self.touchpad)
        self.assertEqual(self.window.property("offset"), 0)
        self.assertGreater(self.window.property("swipe"), 0)
        self.wheel(point, QPoint(), QPoint(), Qt.ScrollPhase.ScrollEnd, self.touchpad)

    def test_unphased_touchpad_notches_scroll_over_body(self):
        self.wheel(self.window.property("bodyPoint"), QPoint(), QPoint(0, -120),
                   Qt.ScrollPhase.NoScrollPhase, self.touchpad)
        self.assertEqual(self.window.property("offset"), 48)

    def test_expanded_body_scrolls_history_not_a_nested_viewport(self):
        QMetaObject.invokeMethod(self.window, "expandFirst")
        QTest.qWait(30)
        point = self.window.property("bodyPoint")
        self.wheel(point, QPoint(0, -45), QPoint(0, -120), Qt.ScrollPhase.ScrollUpdate, self.touchpad)
        self.assertEqual(self.window.property("offset"), 45)
        self.assertEqual(self.window.property("bodyOffset"), 0)


if __name__ == "__main__":
    unittest.main()

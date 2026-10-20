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
        groupSources: false
        surfaceActive: true
        controller: fixtureController
    }
    readonly property real offset: content.listView.contentY
    readonly property real swipe: content.slots.length ? content.slots[0].card.swipeOffset : 0
    readonly property bool swiping: content.slots.length ? content.slots[0].card.wheelSwiping : false
    readonly property real bodyOffset: content.slots.length ? content.slots[0].card.bodyViewport.contentY : 0
    readonly property real targetOffset: content.scroll.wheelTarget
    readonly property bool wheelAnimating: content.scroll.wheelAnimation.running
    readonly property int wheelDuration: content.scroll.wheelAnimation.duration
    readonly property bool momentum: content.scroll.momentumActive
    property real startOffset: 0
    readonly property var wheelCard: content.visibleSlots().find(slot => slot.y >= content.listView.contentY)?.card || null
    readonly property point sourcePoint: content.groups.length ? content.groups[0].toggleControl.mapToItem(window.contentItem, 20, 12) : Qt.point(0, 0)
    readonly property point headerPoint: wheelCard ? wheelCard.mapToItem(window.contentItem, 80, 20) : Qt.point(0, 0)
    readonly property point bodyPoint: wheelCard ? wheelCard.bodyViewport.mapToItem(window.contentItem, 15, 10) : Qt.point(0, 0)
    readonly property point caretPoint: wheelCard ? wheelCard.expandControl.mapToItem(window.contentItem, 12, 12) : Qt.point(0, 0)
    readonly property point gapPoint: wheelCard ? wheelCard.mapToItem(window.contentItem, 80, wheelCard.height + 4) : Qt.point(0, 0)
    function reset() { content.scroll.stop(); content.listView.contentY = startOffset; }
    function expandFirst() { content.slots[0].card.bodyExpanded = true; }
    function enableGroups() {
        fixtureController.entries = fixtureController.entries.map((entry, index) => Object.assign({}, entry, {appName: "Source " + Math.floor(index / 3)}));
        content.groupSources = true;
    }
    Component.onCompleted: {
        const entries = [];
        for (let key = 30; key > 0; --key)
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
                self.assertTrue(self.window.property("wheelAnimating"))
                self.assertEqual(self.window.property("targetOffset"), 240)
                self.assertEqual(self.window.property("wheelDuration"), 220)
                QTest.qWait(320)
                self.assertEqual(self.window.property("offset"), 240)

    def test_grouped_history_wheel_scrolls_over_source_header_cards_and_stack_gap(self):
        QMetaObject.invokeMethod(self.window, "enableGroups")
        QTest.qWait(30)
        for name in ("sourcePoint", "headerPoint", "bodyPoint", "gapPoint"):
            with self.subTest(region=name):
                QMetaObject.invokeMethod(self.window, "reset")
                self.wheel(self.window.property(name), QPoint(0, -15), QPoint(0, -120),
                           Qt.ScrollPhase.NoScrollPhase, self.touchpad)
                self.assertEqual(self.window.property("targetOffset"), 240)
                self.assertTrue(self.window.property("wheelAnimating"))
                QTest.qWait(260)
                self.assertEqual(self.window.property("offset"), 240)
                self.assertFalse(self.window.property("momentum"))

    def test_touchpad_scrolls_over_header_body_caret_and_gap(self):
        for name in ("headerPoint", "bodyPoint", "caretPoint", "gapPoint"):
            with self.subTest(region=name):
                QMetaObject.invokeMethod(self.window, "reset")
                point = self.window.property(name)
                self.wheel(point, QPoint(), QPoint(), Qt.ScrollPhase.ScrollBegin, self.touchpad)
                self.wheel(point, QPoint(0, -45), QPoint(0, -120), Qt.ScrollPhase.ScrollUpdate, self.touchpad)
                self.assertEqual(self.window.property("offset"), 157.5)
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
        self.assertEqual(self.window.property("offset"), 157.5)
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
        self.assertTrue(self.window.property("wheelAnimating"))
        QTest.qWait(320)
        self.assertEqual(self.window.property("offset"), 240)

    def test_expanded_body_scrolls_history_not_a_nested_viewport(self):
        QMetaObject.invokeMethod(self.window, "expandFirst")
        QTest.qWait(30)
        point = self.window.property("bodyPoint")
        self.wheel(point, QPoint(0, -44), QPoint(0, -120), Qt.ScrollPhase.ScrollUpdate, self.touchpad)
        self.assertEqual(self.window.property("offset"), 154)
        self.assertEqual(self.window.property("bodyOffset"), 0)

    def test_captured_pixel_backed_notch_is_smooth_and_has_no_release_tail(self):
        for direction in (-1, 1):
            with self.subTest(direction=direction):
                self.window.setProperty("startOffset", 400)
                QMetaObject.invokeMethod(self.window, "reset")
                point = self.window.property("bodyPoint")
                self.wheel(point, QPoint(0, 15 * direction), QPoint(0, 120 * direction),
                           Qt.ScrollPhase.NoScrollPhase, self.touchpad)
                expected = 400 - direction * 240
                self.assertTrue(self.window.property("wheelAnimating"))
                self.assertEqual(self.window.property("targetOffset"), expected)
                self.assertFalse(self.window.property("momentum"))
                QTest.qWait(60)
                self.assertGreater(abs(self.window.property("offset") - 400), 0)
                self.assertLess(abs(self.window.property("offset") - 400), 240)
                QTest.qWait(260)
                self.assertEqual(self.window.property("offset"), expected)
                QTest.qWait(400)
                self.assertEqual(self.window.property("offset"), expected)
                self.assertFalse(self.window.property("momentum"))

    def test_captured_rapid_notches_accumulate_without_fling(self):
        for direction in (-1, 1):
            with self.subTest(direction=direction):
                self.window.setProperty("startOffset", 900)
                QMetaObject.invokeMethod(self.window, "reset")
                point = self.window.property("bodyPoint")
                for delay in (0, 52, 76):
                    QTest.qWait(delay)
                    self.wheel(point, QPoint(0, 15 * direction), QPoint(0, 120 * direction),
                               Qt.ScrollPhase.NoScrollPhase, self.touchpad)
                    self.assertFalse(self.window.property("momentum"))
                expected = 900 - direction * 3 * 240
                self.assertEqual(self.window.property("targetOffset"), expected)
                QTest.qWait(320)
                self.assertEqual(self.window.property("offset"), expected)
                QTest.qWait(400)
                self.assertEqual(self.window.property("offset"), expected)
                self.assertFalse(self.window.property("momentum"))

    def test_continuous_or_phased_pixels_do_not_become_notches(self):
        cases = [
            (QPoint(0, -15), QPoint(0, -120), Qt.ScrollPhase.ScrollUpdate),
            (QPoint(0, -14), QPoint(0, -120), Qt.ScrollPhase.NoScrollPhase),
            (QPoint(0, -30), QPoint(0, -120), Qt.ScrollPhase.NoScrollPhase),
            (QPoint(0, -15), QPoint(0, -119), Qt.ScrollPhase.NoScrollPhase),
            (QPoint(0, -15), QPoint(), Qt.ScrollPhase.NoScrollPhase),
            (QPoint(1, -15), QPoint(1, -120), Qt.ScrollPhase.NoScrollPhase),
        ]
        for pixel, angle, phase in cases:
            with self.subTest(pixel=pixel, angle=angle, phase=phase):
                QMetaObject.invokeMethod(self.window, "reset")
                self.wheel(self.window.property("bodyPoint"), pixel, angle, phase, self.touchpad)
                self.assertEqual(self.window.property("offset"), -pixel.y() * 3.5)
                self.assertFalse(self.window.property("wheelAnimating"))

    def test_touchpad_gain_is_immediate_and_symmetric_without_wheel_animation(self):
        for direction in (-1, 1):
            with self.subTest(direction=direction):
                self.window.setProperty("startOffset", 400)
                QMetaObject.invokeMethod(self.window, "reset")
                point = self.window.property("bodyPoint")
                self.wheel(point, QPoint(), QPoint(), Qt.ScrollPhase.ScrollBegin, self.touchpad)
                self.wheel(point, QPoint(0, 7 * direction), QPoint(),
                           Qt.ScrollPhase.ScrollUpdate, self.touchpad)
                self.assertEqual(self.window.property("offset"), 400 - 24.5 * direction)
                self.assertFalse(self.window.property("wheelAnimating"))
                self.wheel(point, QPoint(), QPoint(), Qt.ScrollPhase.ScrollEnd, self.touchpad)
                self.assertFalse(self.window.property("momentum"))


if __name__ == "__main__":
    unittest.main()

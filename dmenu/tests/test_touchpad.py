"""Mouse and touchpad scrolling with real QWheelEvents in an offscreen Qt process."""

import importlib.util
import os
import subprocess
import sys
import textwrap
import unittest
from pathlib import Path

RUNNER = r"""
import json
import os
from pathlib import Path
import shutil
import tempfile
import unittest

from PySide6.QtCore import QCoreApplication, QObject, QPoint, QPointF, QUrl, Qt, qInstallMessageHandler
from PySide6.QtGui import QGuiApplication, QInputDevice, QPointingDevice, QWheelEvent
from PySide6.QtQuick import QQuickView
from PySide6.QtTest import QTest


application = QGuiApplication.instance() or QGuiApplication([])

STOP_ACTIONS = (
    ("keyboard", lambda test: QTest.keyClick(test.view, Qt.Key_Down)),
    ("query", lambda test: test.picker.setProperty("query", "item-001")),
    ("reset", lambda test: test.picker.resetForOpen()),
    ("click", lambda test: QTest.mouseClick(test.view, Qt.MouseButton.LeftButton, Qt.KeyboardModifier.NoModifier, QPoint(20, 100))),
)


class PickerTouchpadTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory(prefix="qs-touchpad-test-", dir="/tmp/opencode")
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name) / "dmenu"
        self.root.mkdir()
        source = Path(os.environ["PICKER_TEST_SOURCE"])
        shutil.copytree(source.parent / "components", self.root / "components",
                        ignore=shutil.ignore_patterns("tests", "__pycache__"))
        for name in ("WheelTrace.qml", "LauncherSurface.qml", "PickerSurface.qml", "Picker.qml", "PickerStyle.qml", "TouchpadScrollController.qml", "ListEdgeFade.qml", "Filter.js", "SearchResults.js", "SearchMode.js", "MathQuery.js"):
            shutil.copyfile(source / name, self.root / name)

        self.view = QQuickView()
        self.addCleanup(self.close_view)
        self.view.setResizeMode(QQuickView.ResizeMode.SizeRootObjectToView)
        self.view.setInitialProperties({"request": {
            "maxHeight": 300,
            "minHeight": 100,
            "width": 600,
            "inputOnly": False,
            "apps": False,
            "options": ["item-%03d" % index for index in range(100)],
            "palette": {"base": "#111111", "text": "#eeeeee", "border": "#888888", "selected-text": "#ffffff"},
            "prompt": "pick",
        }})
        self.view.setSource(QUrl.fromLocalFile(str(self.root / "Picker.qml")))
        self.assertEqual(self.view.status(), QQuickView.Status.Ready, self.view.errors())
        self.view.resize(600, 400)
        self.view.show()
        self.view.requestActivate()
        self.wait(20)
        self.picker = self.view.rootObject()
        self.list = self.picker.findChild(QObject, "results")
        self.assertIsNotNone(self.list)
        self.controller = self.picker.findChild(QObject, "touchpadScrollController")
        self.assertIsNotNone(self.controller)
        self.touchpad = QPointingDevice(
            "synthetic touchpad", 1, QInputDevice.DeviceType.TouchPad,
            QPointingDevice.PointerType.Finger,
            QInputDevice.Capability.Position | QInputDevice.Capability.Scroll | QInputDevice.Capability.PixelScroll,
            1, 0,
        )
        self.timestamp = 1000

    def close_view(self):
        self.view.close()
        self.view.deleteLater()
        self.wait(1)

    def wait(self, milliseconds):
        QTest.qWait(milliseconds)
        application.processEvents()

    def wheel(self, pixel=0, angle=None, phase=Qt.ScrollPhase.NoScrollPhase, device=None, source=None):
        if angle is None:
            angle = pixel
        # QtTest's synthesized wheel input misses native mouse delivery failures.
        event = QWheelEvent(
            QPointF(300, 200), QPointF(300, 200), QPoint(0, pixel), QPoint(0, angle),
            Qt.MouseButton.NoButton, Qt.KeyboardModifier.NoModifier, phase, False,
            source if source is not None else (Qt.MouseEventSource.MouseEventNotSynthesized if device else Qt.MouseEventSource.MouseEventSynthesizedBySystem),
            device or self.touchpad,
        )
        self.timestamp += 20
        event.setTimestamp(self.timestamp)
        QCoreApplication.sendEvent(self.view, event)
        application.processEvents()

    def begin_gesture(self, position=300.0):
        self.list.setProperty("contentY", position)
        self.wheel(phase=Qt.ScrollPhase.ScrollBegin)

    def start_momentum(self, pixel=-2):
        self.begin_gesture(500.0)
        self.wheel(pixel=pixel, phase=Qt.ScrollPhase.ScrollUpdate)
        self.wait(20)
        self.wheel(pixel=pixel, phase=Qt.ScrollPhase.ScrollUpdate)
        self.wait(20)
        self.wheel(phase=Qt.ScrollPhase.ScrollEnd)
        self.assertTrue(self.controller.property("momentumActive"))

    def assert_stopped_at(self, position):
        self.assertFalse(self.controller.property("momentumActive"))
        self.wait(100)
        self.assertEqual(self.list.property("contentY"), position)

    def test_controller_uses_picker_defaults_and_list(self):
        self.assertTrue(self.picker.property("touchpadMomentum"))
        self.assertEqual(self.picker.property("touchpadScrollScale"), 3.5)
        self.assertIsNone(self.controller.property("target"))
        self.assertEqual(self.controller.property("speed"), 3.5)
        self.assertEqual(self.controller.property("wheelStep"), 84)
        self.assertEqual(self.controller.property("wheelAnimationDuration"), 220)
        self.picker.setProperty("touchpadScrollScale", 1.25)
        self.assertEqual(self.controller.property("speed"), 1.25)

    def test_pixel_delta_scales_fractional_displacement(self):
        self.begin_gesture()
        before = self.list.property("contentY")
        self.wheel(pixel=-7, phase=Qt.ScrollPhase.ScrollUpdate)
        self.assertEqual(self.list.property("contentY") - before, 24.5)
        self.wheel(pixel=-1, phase=Qt.ScrollPhase.ScrollUpdate)
        self.assertEqual(self.list.property("contentY") - before, 28.0)
        self.wheel(phase=Qt.ScrollPhase.ScrollEnd)

    def test_pixel_delta_takes_precedence_over_angle_delta(self):
        self.begin_gesture()
        before = self.list.property("contentY")
        self.wheel(pixel=-7, angle=-120, phase=Qt.ScrollPhase.ScrollUpdate)
        self.assertEqual(self.list.property("contentY") - before, 24.5)
        self.wheel(phase=Qt.ScrollPhase.ScrollEnd)

    def test_release_starts_momentum_then_stops(self):
        self.start_momentum()
        released = self.list.property("contentY")
        self.wait(80)
        self.assertGreater(self.list.property("contentY"), released)
        self.wait(2500)
        self.assert_stopped_at(self.list.property("contentY"))

    def test_paused_fingers_do_not_start_momentum(self):
        self.begin_gesture(500.0)
        self.wheel(pixel=-2, phase=Qt.ScrollPhase.ScrollUpdate)
        self.wait(120)
        self.wheel(phase=Qt.ScrollPhase.ScrollEnd)
        released = self.list.property("contentY")
        self.assert_stopped_at(released)

    def test_platform_momentum_does_not_add_synthetic_tail(self):
        self.begin_gesture(500.0)
        self.wheel(pixel=-4, phase=Qt.ScrollPhase.ScrollUpdate)
        self.wheel(pixel=-3, phase=Qt.ScrollPhase.ScrollMomentum)
        platform_position = self.list.property("contentY")
        self.wheel(phase=Qt.ScrollPhase.ScrollEnd)
        self.assert_stopped_at(platform_position)

    def test_new_gesture_stops_tail_and_can_reverse_direction(self):
        self.start_momentum()
        self.wait(30)
        self.begin_gesture(self.list.property("contentY"))
        before = self.list.property("contentY")
        self.wheel(pixel=4, phase=Qt.ScrollPhase.ScrollUpdate)
        self.assertEqual(self.list.property("contentY"), before - 14.0)
        self.wheel(phase=Qt.ScrollPhase.ScrollEnd)

    def test_pixel_gesture_stops_at_both_bounds(self):
        self.begin_gesture()
        top = self.list.property("originY")
        bottom = top + self.list.property("contentHeight") - self.list.property("height")
        self.wheel(pixel=-100000, phase=Qt.ScrollPhase.ScrollUpdate)
        self.assertEqual(self.list.property("contentY"), bottom)
        self.wheel(phase=Qt.ScrollPhase.ScrollEnd)
        self.begin_gesture()
        self.wheel(pixel=100000, phase=Qt.ScrollPhase.ScrollUpdate)
        self.assertEqual(self.list.property("contentY"), top)
        self.wheel(phase=Qt.ScrollPhase.ScrollEnd)

    def test_unphased_pixel_gesture_releases_after_handler_becomes_inactive(self):
        self.list.setProperty("contentY", 500.0)
        self.wheel(pixel=-2)
        self.wait(20)
        self.wheel(pixel=-2)
        immediate = self.list.property("contentY")
        self.wait(150)
        self.assertTrue(self.controller.property("momentumActive"))
        self.wait(80)
        self.assertGreater(self.list.property("contentY"), immediate)

    def test_keyboard_query_reset_and_click_cancel_momentum(self):
        for name, action in STOP_ACTIONS:
            with self.subTest(name=name):
                self.picker.resetForOpen()
                self.wait(20)
                self.start_momentum()
                action(self)
                application.processEvents()
                self.assert_stopped_at(self.list.property("contentY"))

    def test_disabled_momentum_falls_back_to_native_wheel(self):
        self.picker.setProperty("touchpadMomentum", False)
        self.list.setProperty("contentY", 500.0)
        before = self.list.property("contentY")
        self.wheel(pixel=-30, angle=-120, phase=Qt.ScrollPhase.NoScrollPhase)
        self.wait(20)
        self.assertGreater(self.list.property("contentY"), before)
        self.assertFalse(self.controller.property("momentumActive"))

    def test_mouse_wheel_scrolls_both_directions_with_and_without_phases(self):
        device = QPointingDevice.primaryPointingDevice()
        for phase in (Qt.ScrollPhase.NoScrollPhase, Qt.ScrollPhase.ScrollUpdate):
            with self.subTest(phase=phase):
                self.picker.resetForOpen()
                self.list.setProperty("contentY", 500.0)
                for angle in (-120, 120):
                    before = self.list.property("contentY")
                    if phase == Qt.ScrollPhase.ScrollUpdate:
                        self.wheel(phase=Qt.ScrollPhase.ScrollBegin, device=device)
                    self.wheel(angle=angle, phase=phase, device=device)
                    self.wait(100)
                    after = self.list.property("contentY")
                    if phase == Qt.ScrollPhase.ScrollUpdate:
                        self.wheel(phase=Qt.ScrollPhase.ScrollEnd, device=device)
                    if angle < 0:
                        self.assertGreater(after, before)
                    else:
                        self.assertLess(after, before)
                    self.assertFalse(self.controller.property("momentumActive"))
                    self.picker.stopScrolling()

    def test_mouse_wheel_cancels_touchpad_tail_and_scrolls_natively(self):
        device = QPointingDevice.primaryPointingDevice()
        for phase in (Qt.ScrollPhase.NoScrollPhase, Qt.ScrollPhase.ScrollUpdate):
            with self.subTest(phase=phase):
                # Let the prior unphased handler's inactivity release finish
                # before starting a separate synthetic gesture.
                self.wait(150)
                self.start_momentum()
                before = self.list.property("contentY")
                if phase == Qt.ScrollPhase.ScrollUpdate:
                    self.wheel(phase=Qt.ScrollPhase.ScrollBegin, device=device)
                self.wheel(angle=-120, phase=phase, device=device)
                self.assertFalse(self.controller.property("momentumActive"))
                self.wait(100)
                self.assertGreater(self.list.property("contentY"), before)
                if phase == Qt.ScrollPhase.ScrollUpdate:
                    self.wheel(phase=Qt.ScrollPhase.ScrollEnd, device=device)
                self.picker.stopScrolling()


class LauncherSurfaceWheelTests(unittest.TestCase):
    # Share event delivery and cleanup, not the standalone Picker test cases.
    close_view = PickerTouchpadTests.close_view
    wait = PickerTouchpadTests.wait
    wheel = PickerTouchpadTests.wheel

    def setUp(self):
        PickerTouchpadTests.setUp(self)
        self.view.setSource(QUrl())
        self.view.setResizeMode(QQuickView.ResizeMode.SizeViewToRootObject)
        self.apps = [{"desktopId": "editor-%03d" % index,
                      "text": "Editor %03d" % index, "detail": "", "iconSource": "",
                      "searchFields": ["editor"]} for index in range(100)]
        self.view.setInitialProperties({
            "availableWidth": 1920, "availableHeight": 1080,
            "opened": False, "searchFirst": True, "applications": self.apps,
            "request": {"maxHeight": 350, "minHeight": 350, "width": 644,
                        "inputOnly": False, "apps": True, "options": [], "prompt": "Search",
                        "palette": {"base": "#111111", "text": "#eeeeee",
                                    "border": "#888888", "selected-text": "#ffffff"}},
        })
        self.view.setSource(QUrl.fromLocalFile(str(self.root / "LauncherSurface.qml")))
        self.assertEqual(self.view.status(), QQuickView.Status.Ready, self.view.errors())
        self.surface = self.view.rootObject()
        self.list = self.surface.findChild(QObject, "results")
        self.picker = self.list.parent().parent().parent()
        self.controller = self.picker.findChild(QObject, "touchpadScrollController")
        self.surface.setProperty("opened", True)
        self.picker.setProperty("query", "editor")
        self.wait(200)
        self.assertEqual(self.list.property("count"), 100)
        self.assertGreater(self.list.property("contentHeight"), self.list.property("height"))

    def test_mouse_scrolls_expanded_launcher_from_top_and_retains_query_and_selection(self):
        device = QPointingDevice.primaryPointingDevice()
        for source in (Qt.MouseEventSource.MouseEventNotSynthesized,
                       Qt.MouseEventSource.MouseEventSynthesizedBySystem):
            for phased in (False, True):
                with self.subTest(source=source, phased=phased):
                    self.picker.stopScrolling()
                    self.list.setProperty("contentY", self.list.property("originY"))
                    before = self.list.property("contentY")
                    selected = self.picker.property("selectedIndex")
                    if phased:
                        self.wheel(phase=Qt.ScrollPhase.ScrollBegin, device=device, source=source)
                    self.wheel(angle=-120, device=device, source=source,
                               phase=Qt.ScrollPhase.ScrollUpdate if phased else Qt.ScrollPhase.NoScrollPhase)
                    self.wait(100)
                    down = self.list.property("contentY")
                    self.assertGreater(down, before)
                    if phased:
                        self.wheel(phase=Qt.ScrollPhase.ScrollEnd, device=device, source=source)
                    self.wait(250)
                    self.assertGreater(self.list.property("contentY"), before)
                    self.assertEqual(self.list.property("count"), 100)
                    self.assertEqual(self.picker.property("query"), "editor")
                    self.assertEqual(self.picker.property("selectedIndex"), selected)
                    self.picker.stopScrolling()
                    before_up = self.list.property("contentY")
                    self.wheel(angle=120, device=device, source=source)
                    self.wait(100)
                    self.assertLess(self.list.property("contentY"), before_up)

    def test_late_file_results_do_not_rewind_mouse_scroll(self):
        self.wheel(angle=-120, device=QPointingDevice.primaryPointingDevice())
        self.wait(100)
        self.picker.stopScrolling()
        position = self.list.property("contentY")
        self.assertGreater(position, 0)
        self.surface.setProperty("fileResultQuery", "editor")
        self.surface.setProperty("fileResults", [{"kind": "file", "path": "/fixture/editor.txt",
                                                  "text": "editor.txt", "detail": "", "iconSource": ""}])
        self.wait(200)
        self.assertEqual(self.list.property("count"), 101)
        self.assertEqual(self.picker.property("selectedIndex"), 0)
        self.assertEqual(self.list.property("contentY"), position)

    def test_wheel_notches_animate_84_pixels_in_220ms_without_a_tail(self):
        messages = []
        previous = qInstallMessageHandler(lambda kind, context, message: messages.append(message))
        self.addCleanup(lambda: qInstallMessageHandler(previous))
        for device in (QPointingDevice.primaryPointingDevice(), self.touchpad):
            for traced in (False, True):
                for angle in (-120, 120):
                    with self.subTest(device=device.type(), traced=traced, angle=angle):
                        self.surface.setProperty("scrollTrace", traced)
                        PickerTouchpadTests.begin_gesture(self, 500.0)
                        self.wheel(pixel=-2, phase=Qt.ScrollPhase.ScrollUpdate)
                        self.wait(20)
                        self.wheel(pixel=-2, phase=Qt.ScrollPhase.ScrollUpdate)
                        self.wheel(phase=Qt.ScrollPhase.ScrollEnd)
                        self.assertTrue(self.controller.property("momentumActive"))
                        before = self.list.property("contentY")
                        selected = self.picker.property("selectedIndex")
                        self.wheel(angle=angle, device=device)
                        expected = before - angle / 120 * 84
                        self.assertEqual(self.list.property("contentY"), before)
                        self.assertFalse(self.controller.property("momentumActive"))
                        self.wait(60)
                        progress = (self.list.property("contentY") - before) * (-angle / 120)
                        self.assertGreater(progress, 0)
                        self.assertLess(progress, 84)
                        for _ in range(4):
                            self.wait(30)
                            current = (self.list.property("contentY") - before) * (-angle / 120)
                            self.assertGreaterEqual(current, progress)
                            self.assertLessEqual(current, 84)
                            progress = current
                        self.wait(80)
                        self.assertEqual(self.list.property("contentY"), expected)
                        self.wait(100)
                        self.assertEqual(self.list.property("contentY"), expected)
                        self.assertEqual(self.picker.property("query"), "editor")
                        self.assertEqual(self.picker.property("selectedIndex"), selected)
                        self.assertFalse(self.controller.property("momentumActive"))

    def test_captured_pixel_backed_notches_use_wheel_smoothing_without_a_tail(self):
        for angle in (-120, 120):
            with self.subTest(angle=angle):
                self.picker.stopScrolling()
                self.list.setProperty("contentY", 500)
                self.wheel(pixel=angle // 8, angle=angle, device=self.touchpad,
                           source=Qt.MouseEventSource.MouseEventNotSynthesized)
                self.assertEqual(self.list.property("contentY"), 500)
                self.assertFalse(self.controller.property("momentumActive"))
                self.wait(60)
                distance = abs(self.list.property("contentY") - 500)
                self.assertGreater(distance, 0)
                self.assertLess(distance, 84)
                self.wait(220)
                expected = 500 - angle / 120 * 84
                self.assertEqual(self.list.property("contentY"), expected)
                self.wait(300)
                self.assertEqual(self.list.property("contentY"), expected)
                self.assertFalse(self.controller.property("momentumActive"))

    def test_captured_pixel_backed_burst_accumulates_without_release_momentum(self):
        self.picker.stopScrolling()
        self.list.setProperty("contentY", 500)
        for delay in (0, 52, 76):
            self.wait(delay)
            self.wheel(pixel=-15, angle=-120, device=self.touchpad,
                       source=Qt.MouseEventSource.MouseEventNotSynthesized)
        self.assertEqual(self.controller.property("wheelTarget"), 752)
        self.assertFalse(self.controller.property("momentumActive"))
        self.wait(260)
        self.assertEqual(self.list.property("contentY"), 752)
        self.wait(300)
        self.assertEqual(self.list.property("contentY"), 752)

    def test_wheel_step_clamps_bounds_and_preserves_partial_notches(self):
        for device in (QPointingDevice.primaryPointingDevice(), self.touchpad):
            with self.subTest(device=device.type()):
                self.list.setProperty("contentY", 500)
                self.wheel(angle=-60, device=device)
                self.wait(260)
                self.assertEqual(self.list.property("contentY"), 542)
                top = self.list.property("originY")
                bottom = top + self.list.property("contentHeight") - self.list.property("height")
                self.list.setProperty("contentY", bottom - 1)
                self.wheel(angle=-120, device=device)
                self.wait(260)
                self.assertEqual(self.list.property("contentY"), bottom)
                self.list.setProperty("contentY", top + 1)
                self.wheel(angle=120, device=device)
                self.wait(260)
                self.assertEqual(self.list.property("contentY"), top)

    def test_zero_wheel_step_restores_native_distance_and_animation(self):
        self.picker.setProperty("mouseWheelStep", 0)
        for device in (QPointingDevice.primaryPointingDevice(), self.touchpad):
            for angle in (-120, 120):
                with self.subTest(device=device.type(), angle=angle):
                    self.picker.stopScrolling()
                    self.list.setProperty("contentY", 500)
                    self.wheel(angle=angle, device=device)
                    self.assertEqual(self.list.property("contentY"), 500)
                    self.wait(400)
                    distance = application.styleHints().wheelScrollLines() * 24
                    self.assertAlmostEqual(self.list.property("contentY"), 500 - angle / 120 * distance, delta=1)

    def test_angle_only_touchpad_scrolls_with_trace_on_and_off(self):
        # Live Wayland trace: TouchPad=4, Finger=2, phase=0, pixels=0.
        self.assertEqual(self.touchpad.type().value, 4)
        self.assertEqual(self.touchpad.pointerType().value, 2)
        messages = []
        previous = qInstallMessageHandler(lambda kind, context, message: messages.append(message))
        self.addCleanup(lambda: qInstallMessageHandler(previous))
        for source in (Qt.MouseEventSource.MouseEventNotSynthesized,
                       Qt.MouseEventSource.MouseEventSynthesizedBySystem):
            positions = []
            for enabled in (False, True):
                with self.subTest(source=source, trace=enabled):
                    self.picker.stopScrolling()
                    self.list.setProperty("contentY", self.list.property("originY"))
                    self.surface.setProperty("scrollTrace", enabled)
                    messages.clear()
                    selected = self.picker.property("selectedIndex")
                    self.wheel(angle=-120, device=self.touchpad, source=source)
                    self.wait(400)
                    down = self.list.property("contentY")
                    self.assertGreater(down, self.list.property("originY"))
                    self.wheel(angle=120, device=self.touchpad, source=source)
                    self.wait(400)
                    up = self.list.property("contentY")
                    self.assertLess(up, down)
                    self.assertFalse(self.controller.property("momentumActive"))
                    self.assertEqual(self.picker.property("query"), "editor")
                    self.assertEqual(self.picker.property("selectedIndex"), selected)
                    positions.append((down, up))
                    records = [json.loads(message.removeprefix("harmony-scroll "))
                               for message in messages if message.startswith("harmony-scroll ")]
                    if enabled:
                        for boundary in ("host", "picker", "list"):
                            incoming = [record for record in records if record["boundary"] == boundary and "before" in record]
                            self.assertEqual([record["angleY"] for record in incoming], [-120, 120])
                            for record in incoming:
                                self.assertEqual(record["deviceType"], 4)
                                self.assertEqual(record["pointerType"], 2)
                                self.assertEqual(record["phase"], 0)
                                self.assertEqual(record["pixelY"], 0)
                                self.assertEqual(record["pixelX"], 0)
                    else:
                        self.assertEqual(records, [])
            if len(positions) == 2:
                for untraced, traced in zip(*positions):
                    self.assertAlmostEqual(untraced, traced, delta=2)

    def test_angle_only_touchpad_cancels_tail_and_steps(self):
        for source in (Qt.MouseEventSource.MouseEventNotSynthesized,
                       Qt.MouseEventSource.MouseEventSynthesizedBySystem):
            for angle in (-120, 120):
                with self.subTest(source=source, angle=angle):
                    PickerTouchpadTests.begin_gesture(self, 500.0)
                    self.wheel(pixel=-2, phase=Qt.ScrollPhase.ScrollUpdate)
                    self.wait(20)
                    self.wheel(pixel=-2, phase=Qt.ScrollPhase.ScrollUpdate)
                    self.wheel(phase=Qt.ScrollPhase.ScrollEnd)
                    self.assertTrue(self.controller.property("momentumActive"))
                    before = self.list.property("contentY")
                    self.wheel(angle=angle, device=self.touchpad, source=source)
                    self.assertFalse(self.controller.property("momentumActive"))
                    expected = before - angle / 120 * 84
                    self.assertEqual(self.list.property("contentY"), before)
                    self.wait(400)
                    after = self.list.property("contentY")
                    self.assertEqual(after, expected)
                    if angle < 0:
                        self.assertGreater(after, before)
                    else:
                        self.assertLess(after, before)
                    self.assertFalse(self.controller.property("momentumActive"))

    def test_rapid_notches_accumulate_and_reversals_start_at_current_position(self):
        for device in (QPointingDevice.primaryPointingDevice(), self.touchpad):
            for angle in (-120, 120):
                with self.subTest(device=device.type(), angle=angle):
                    self.picker.stopScrolling()
                    self.list.setProperty("contentY", 500)
                    for _ in range(3):
                        self.wheel(angle=angle, device=device)
                        self.wait(30)
                    self.wait(260)
                    self.assertEqual(self.list.property("contentY"), 500 - angle / 120 * 84 * 3)
                    self.wheel(angle=angle, device=device)
                    self.wait(50)
                    before = self.list.property("contentY")
                    self.wheel(angle=-angle, device=device)
                    self.assertEqual(self.list.property("contentY"), before)
                    self.wait(50)
                    self.assertGreater((self.list.property("contentY") - before) * angle, 0)
                    self.wait(210)
                    self.assertAlmostEqual(self.list.property("contentY"), before + angle / 120 * 84)

    def test_top_notch_has_intermediate_frames_and_same_frame_burst_accumulates(self):
        for device in (QPointingDevice.primaryPointingDevice(), self.touchpad):
            with self.subTest(device=device.type()):
                self.picker.stopScrolling()
                top = self.list.property("originY")
                self.list.setProperty("contentY", top)
                self.wheel(angle=-120, device=device)
                self.wait(60)
                self.assertGreater(self.list.property("contentY") - top, 0)
                self.assertLess(self.list.property("contentY") - top, 84)
                self.wait(200)
                self.assertEqual(self.list.property("contentY"), top + 84)
                for _ in range(3):
                    self.wheel(angle=-120, device=device)
                self.wait(260)
                self.assertEqual(self.list.property("contentY"), top + 84 * 4)

    def test_phased_angle_input_takes_over_wheel_animation(self):
        for device in (QPointingDevice.primaryPointingDevice(), self.touchpad):
            with self.subTest(device=device.type()):
                self.picker.stopScrolling()
                self.list.setProperty("contentY", 500)
                self.wheel(angle=-120, device=device)
                self.wait(50)
                before = self.list.property("contentY")
                self.wheel(angle=120, phase=Qt.ScrollPhase.ScrollUpdate, device=device)
                self.wait(400)
                after = self.list.property("contentY")
                if device.type() == QInputDevice.DeviceType.Mouse:
                    self.assertLess(after, before)
                else:
                    self.assertEqual(after, before)
                self.wheel(phase=Qt.ScrollPhase.ScrollEnd, device=device)
                self.wait(100)
                # Native ScrollEnd can align a fractional position to pixels.
                self.assertAlmostEqual(self.list.property("contentY"), after, delta=1)

    def test_pixel_and_phased_input_interrupt_wheel_without_stale_writes(self):
        for phase in (Qt.ScrollPhase.NoScrollPhase, Qt.ScrollPhase.ScrollUpdate,
                      Qt.ScrollPhase.ScrollMomentum):
            with self.subTest(phase=phase):
                self.picker.stopScrolling()
                self.list.setProperty("contentY", 500)
                self.wheel(angle=-120, device=QPointingDevice.primaryPointingDevice())
                self.wait(50)
                before = self.list.property("contentY")
                self.wheel(pixel=4, phase=phase)
                self.assertEqual(self.list.property("contentY"), before - 14)
                self.wait(300)
                self.assertEqual(self.list.property("contentY"), before - 14)
                self.assertFalse(self.controller.property("momentumActive"))

    def test_keyboard_query_reset_close_disable_and_model_changes_cancel_wheel(self):
        actions = STOP_ACTIONS[:3] + (
            ("click", lambda test: QTest.mouseClick(test.view, Qt.MouseButton.LeftButton, Qt.KeyboardModifier.NoModifier, QPoint(100, 150))),
            ("close", lambda test: test.surface.setProperty("opened", False)),
            ("disable", lambda test: test.picker.setProperty("touchpadMomentum", False)),
            ("hidden", lambda test: test.picker.setProperty("visible", False)),
            ("viewport", lambda test: test.surface.setProperty("availableHeight", 350)),
            ("model", lambda test: test.surface.setProperty("applications", test.apps[:-1])),
            ("shrink", lambda test: test.surface.setProperty("applications", test.apps[:2])),
        )
        for name, action in actions:
            with self.subTest(name=name):
                self.surface.setProperty("applications", self.apps)
                self.surface.setProperty("availableHeight", 1080)
                self.surface.setProperty("opened", True)
                self.picker.setProperty("visible", True)
                self.picker.setProperty("touchpadMomentum", True)
                self.picker.resetForOpen()
                self.picker.setProperty("query", "editor")
                self.wait(200)
                self.list.setProperty("contentY", 500)
                self.wheel(angle=-120, device=QPointingDevice.primaryPointingDevice())
                self.wait(50)
                action(self)
                self.wait(20)
                position = self.list.property("contentY")
                self.wait(300)
                self.assertEqual(self.list.property("contentY"), position)

    def test_zero_duration_retains_immediate_shared_step(self):
        self.picker.setProperty("mouseWheelAnimationDuration", 0)
        self.list.setProperty("contentY", 500)
        self.wheel(angle=-120, device=QPointingDevice.primaryPointingDevice())
        self.assertEqual(self.list.property("contentY"), 584)
        self.wait(300)
        self.assertEqual(self.list.property("contentY"), 584)

    def test_pending_restore_yields_to_query_keyboard_and_reopen(self):
        for action in ("query", "keyboard", "reopen"):
            with self.subTest(action=action):
                self.picker.resetForOpen()
                self.picker.setProperty("query", "editor")
                self.wait(200)
                self.list.setProperty("contentY", 500)
                # Catalogue replacement also arrives independently of input.
                self.surface.setProperty("applications", list(self.apps))
                if action == "query":
                    self.picker.setProperty("query", "editor 00")
                elif action == "keyboard":
                    QTest.keyClick(self.view, Qt.Key_Down)
                else:
                    self.surface.setProperty("opened", False)
                    self.picker.resetForOpen()
                    self.surface.setProperty("opened", True)
                self.wait(200)
                self.assertLessEqual(self.list.property("contentY"), self.picker.property("rowHeight"))

    def test_same_query_catalogue_shrink_clamps_restored_viewport(self):
        self.list.setProperty("contentY", 500)
        self.surface.setProperty("applications", self.apps[:2])
        self.wait(200)
        self.assertEqual(self.list.property("count"), 2)
        self.assertEqual(self.list.property("contentY"), self.list.property("originY"))

    def test_opt_in_trace_observes_host_and_list_without_consuming_mouse(self):
        messages = []
        previous = qInstallMessageHandler(lambda kind, context, message: messages.append(message))
        self.addCleanup(lambda: qInstallMessageHandler(previous))
        positions = {}
        for enabled in (False, True):
            for source in (Qt.MouseEventSource.MouseEventNotSynthesized,
                           Qt.MouseEventSource.MouseEventSynthesizedBySystem):
                with self.subTest(enabled=enabled, source=source):
                    self.picker.stopScrolling()
                    self.list.setProperty("contentY", 0)
                    self.surface.setProperty("scrollTrace", enabled)
                    messages.clear()
                    self.wheel(angle=-120, device=QPointingDevice.primaryPointingDevice(), source=source)
                    self.wait(400)
                    self.assertGreater(self.list.property("contentY"), 0)
                    position = self.list.property("contentY")
                    if enabled:
                        self.assertEqual(position, positions[source])
                    else:
                        positions[source] = position
                    records = [json.loads(message.removeprefix("harmony-scroll "))
                               for message in messages if message.startswith("harmony-scroll ")]
                    if not enabled:
                        self.assertEqual(records, [])
                    else:
                        self.assertEqual({record["boundary"] for record in records}, {"host", "picker", "list"})
                        for boundary in ("host", "picker", "list"):
                            incoming = next(record for record in records if record["boundary"] == boundary and "before" in record)
                            self.assertEqual(incoming["angleY"], -120)
                            self.assertEqual(incoming["deviceType"], QInputDevice.DeviceType.Mouse.value)
                            self.assertTrue(any(record["boundary"] == boundary and "after" in record for record in records))
                        self.assertFalse(any("editor" in message.lower() for message in messages))

    def test_trace_preserves_phased_mouse_and_touchpad_displacement(self):
        messages = []
        previous = qInstallMessageHandler(lambda kind, context, message: messages.append(message))
        self.addCleanup(lambda: qInstallMessageHandler(previous))
        for device in (QPointingDevice.primaryPointingDevice(), self.touchpad):
            pixel = -60 if device.type() == QInputDevice.DeviceType.TouchPad else 0
            for source in (Qt.MouseEventSource.MouseEventNotSynthesized,
                           Qt.MouseEventSource.MouseEventSynthesizedBySystem):
                positions = []
                for enabled in (False, True):
                    self.picker.stopScrolling()
                    self.list.setProperty("contentY", 500)
                    self.surface.setProperty("scrollTrace", enabled)
                    messages.clear()
                    self.wheel(phase=Qt.ScrollPhase.ScrollBegin, device=device, source=source)
                    self.wheel(pixel=pixel, angle=-120, phase=Qt.ScrollPhase.ScrollUpdate, device=device, source=source)
                    self.wait(100)
                    self.wheel(pixel=pixel, angle=-120, phase=Qt.ScrollPhase.ScrollUpdate, device=device, source=source)
                    self.wait(120)
                    self.wheel(phase=Qt.ScrollPhase.ScrollEnd, device=device, source=source)
                    self.wait(400)
                    positions.append(self.list.property("contentY"))
                    self.assertGreater(positions[-1], 500, (device.type(), source, enabled))
                    records = [json.loads(message.removeprefix("harmony-scroll "))
                               for message in messages if message.startswith("harmony-scroll ")]
                    if enabled:
                        for boundary in ("host", "picker", "list"):
                            incoming = [record for record in records if record["boundary"] == boundary and "before" in record]
                            self.assertTrue(any(record["phase"] == Qt.ScrollPhase.ScrollUpdate.value for record in incoming), (boundary, device.type(), source, records))
                    else:
                        self.assertEqual(records, [])
                # Native Flickable integrates animation frames; software-render
                # scheduling can round the final mouse position by a pixel.
                self.assertAlmostEqual(positions[0], positions[1], delta=2)


if __name__ == "__main__":
    unittest.main()
"""


@unittest.skipUnless(importlib.util.find_spec("PySide6"), "PySide6 is not installed")
class TouchpadTests(unittest.TestCase):
    def test_touchpad_wheel_events_reach_native_list_view(self):
        environment = os.environ | {
            "QT_QPA_PLATFORM": "offscreen",
            "QT_QUICK_BACKEND": "software",
            "PICKER_TEST_SOURCE": str(Path(__file__).parents[1]),
            "PYTHONDONTWRITEBYTECODE": "1",
        }
        result = subprocess.run(
            [sys.executable, "-c", textwrap.dedent(RUNNER)],
            env=environment,
            capture_output=True,
            text=True,
            timeout=60,
            check=False,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()

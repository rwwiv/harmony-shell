"""Native focus policy and Qt event delivery, with no compositor or services."""

import os
from pathlib import Path
import tempfile
import unittest

os.environ["QT_QPA_PLATFORM"] = "offscreen"

from PySide6.QtCore import QCoreApplication, QEvent, QMetaObject, QObject, QPoint, QUrl, Qt
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QJSEngine, QQmlComponent, QQmlEngine
from PySide6.QtQuick import QQuickWindow
from PySide6.QtTest import QTest
from focus_fixture import install_outside_stub

PANEL = Path(__file__).parents[1]
SHARED = PANEL.parent / "components"
APP = QGuiApplication.instance() or QGuiApplication([])


class FocusHandoffTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory(prefix="focus-handoff-", dir="/tmp/opencode")
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)
        install_outside_stub(self.root)
        self.engine = QQmlEngine()
        self.components = []
        self.qml_errors = []
        self.engine.warnings.connect(lambda errors: self.qml_errors.extend(error.toString() for error in errors))
        self.addCleanup(self.engine.deleteLater)
        self.addCleanup(lambda: self.assertEqual(self.qml_errors, []))
        source = (PANEL / "NativeFocusHandoff.qml").read_text()
        source = source.replace("import Quickshell\n", "").replace("import Quickshell.Hyprland\n", "")
        source = source.replace("Scope {", "Item {").replace("HyprlandFocusGrab {", "FakeGrab {")
        (self.root / "NativeFocusHandoff.qml").write_text(source)
        (self.root / "FocusHandoffPolicy.js").symlink_to(PANEL / "FocusHandoffPolicy.js")
        (self.root / "PointerFocus.qml").symlink_to(SHARED / "PointerFocus.qml")
        (self.root / "components").symlink_to(SHARED, target_is_directory=True)
        (self.root / "FakeGrab.qml").write_text("import QtQuick\nQtObject { property var windows: []; property bool active: false; signal cleared }")

    def fixture(self, body):
        component = QQmlComponent(self.engine)
        self.components.append(component)
        component.setData(("import QtQuick\nimport QtQuick.Controls.Basic\nimport \"components\"\nWindow { id: window; width: 240; height: 160; " + body + "\n}").encode(), QUrl.fromLocalFile(str(self.root / "fixture.qml")))
        window = component.create()
        self.assertIsNotNone(window, "\n".join(error.toString() for error in component.errors()))
        self.assertIsInstance(window, QQuickWindow)
        self.addCleanup(window.deleteLater)
        self.addCleanup(window.close)
        window.show()
        APP.processEvents()
        return window

    def move(self, window, x, y):
        QTest.mouseMove(window, QPoint(x, y), 1)
        APP.processEvents()

    def test_history_releases_its_grab_without_closing_under_panel_popup(self):
        import re
        source = (PANEL / "NotificationListSurface.qml").read_text()
        lease = source.split("        NativeFocusHandoff {", 1)[1].split("\n        }", 1)[0]
        opened = re.search(r"^            opened: (.+)$", lease, re.MULTILINE)[1]
        ready = re.search(r"^            ready: (.+)$", lease, re.MULTILINE)[1]
        window = self.fixture("""
            QtObject { id:root; property bool popupOwnsFocus:false; property bool shown:true; property int scrollPosition:120 }
            QtObject { id:host; property bool visible:true }
            QtObject { id:content; property bool shown:true; property bool mapped:true }
            NativeFocusHandoff {
                id:lease; objectName:"lease"; windows:[window]; targetWindow:window
                opened: OPENED
                ready: READY
                onDismissed: if (!root.popupOwnsFocus) root.shown=false
            }
            function cover() { root.popupOwnsFocus=true; lease.nativeGrab.cleared(); }
            function uncover() { root.popupOwnsFocus=false; }
            property bool historyShown:root.shown
            property int historyScroll:root.scrollPosition
        """.replace("OPENED", opened).replace("READY", ready))
        handoff = window.findChild(QObject, "lease")
        self.assertTrue(handoff.property("active"))
        QMetaObject.invokeMethod(window, "cover")
        self.assertFalse(handoff.property("active"))
        self.assertTrue(window.property("historyShown"))
        self.assertEqual(window.property("historyScroll"), 120)
        QMetaObject.invokeMethod(window, "uncover")
        self.assertTrue(handoff.property("active"))
        self.assertTrue(window.property("historyShown"))

    def test_policy_stationary_drag_yield_and_explicit_rearm(self):
        engine = QJSEngine()
        source = (PANEL / "FocusHandoffPolicy.js").read_text().replace(".pragma library", "")
        self.assertFalse(engine.evaluate(source).isError())
        result = engine.evaluate("""
            let state = begin(true);
            state = sample(state, {x: 1, y: 2}, false);
            if (!state.bootstrap) throw Error('baseline');
            state = sample(state, {x: 1, y: 2}, false);
            if (!state.bootstrap) throw Error('stationary');
            state = sample(state, {x: -500, y: 2}, true);
            if (!state.bootstrap || !state.pending) throw Error('drag');
            state = release(state);
            if (state.bootstrap) throw Error('release');
            state = sample(state, {x: 1, y: 2}, false);
            if (state.bootstrap) throw Error('reentry');
            if (begin(false).bootstrap || !begin(true).bootstrap) throw Error('opening');
            true;
        """)
        self.assertFalse(result.isError(), result.toString())
        self.assertTrue(result.toBool())

    def test_outside_observer_dismisses_during_bootstrap_and_after_native_clear(self):
        window = self.fixture('''
            property int dismissals: 0
            NativeFocusHandoff {
                id: handoff; objectName: "handoff"; focusFollowsPointer: true
                windows: [window]; targetWindow: window
                outsideSurfaces: [{window: window, namespace: "harmony-test", items: []}]
                onDismissed: { window.dismissals++; handoff.opened = false; }
            }
            function openKeyboard() { handoff.beginOpening(true, window); handoff.opened = true; }
            function nativeClear() { handoff.nativeGrab.cleared(); }
        ''')
        handoff = window.findChild(QObject, "handoff")
        observer = window.findChild(QObject, "outsidePressBroker")
        window.openKeyboard()
        self.assertFalse(handoff.property("active"))
        QMetaObject.invokeMethod(observer, "acceptRegistration")
        self.assertTrue(handoff.property("active"))
        QMetaObject.invokeMethod(observer, "dismissed")
        self.assertEqual(window.property("dismissals"), 1)
        self.assertFalse(handoff.property("opened"))
        window.openKeyboard()
        QMetaObject.invokeMethod(observer, "acceptRegistration")
        window.nativeClear()
        self.assertFalse(handoff.property("active"))
        self.assertTrue(handoff.property("opened"))
        QMetaObject.invokeMethod(observer, "dismissed")
        self.assertEqual(window.property("dismissals"), 2)
        self.assertFalse(handoff.property("opened"))

    def test_keyboard_bootstrap_grab_waits_for_outside_observer_registration(self):
        window = self.fixture('''
            property int dismissals: 0
            NativeFocusHandoff {
                id: handoff; objectName: "handoff"; focusFollowsPointer: true
                windows: [window]; targetWindow: window
                outsideSurfaces: [{window: window, namespace: "harmony-test", items: []}]
                onDismissed: { window.dismissals++; handoff.opened = false; }
            }
            function openKeyboard() { handoff.beginOpening(true, window); handoff.opened = true; }
            function mappingCallback() { handoff.requestFocus(window, false); }
            function nativeClear() { handoff.nativeGrab.cleared(); }
        ''')
        handoff = window.findChild(QObject, "handoff")
        observer = window.findChild(QObject, "outsidePressBroker")
        window.openKeyboard()
        self.assertFalse(handoff.property("active"))
        # Even an early frame callback cannot intercept input before the ack.
        window.mappingCallback()
        self.assertFalse(handoff.property("active"))
        QMetaObject.invokeMethod(observer, "acceptRegistration")
        self.assertTrue(handoff.property("active"))
        window.nativeClear()
        QMetaObject.invokeMethod(observer, "observedPress")
        QMetaObject.invokeMethod(observer, "dismissed")
        self.assertEqual(window.property("dismissals"), 1)
        self.assertFalse(handoff.property("opened"))

    def test_bootstrap_outside_press_cannot_cascade_after_a_menu_closes(self):
        window = self.fixture('''
            property int dismissals: 0
            property int innerDismissals: 0
            NativeFocusHandoff {
                id: handoff; objectName: "handoff"; focusFollowsPointer: true
                windows: [window]; targetWindow: window
                outsideSurfaces: [{window: window, namespace: "harmony-test", items: []}]
                onDismissed: { window.dismissals++; handoff.opened = false; }
            }
            function openKeyboard() { handoff.beginOpening(true, window); handoff.opened = true; }
            function menu() { handoff.outsideInnerLayers = [{dismiss: () => qtClosedMenu()}]; }
            function qtClosedMenu() { window.innerDismissals++; handoff.outsideInnerLayers = []; }
            function nativeClear() { handoff.nativeGrab.cleared(); }
        ''')
        observer = window.findChild(QObject, "outsidePressBroker")
        handoff = window.findChild(QObject, "handoff")
        for index, order in enumerate(("native-first", "qt-first", "observer-first", "escape-before-ack")):
            with self.subTest(order=order):
                window.openKeyboard()
                window.menu()
                if order != "escape-before-ack":
                    QMetaObject.invokeMethod(observer, "acceptRegistration")
                    self.assertTrue(handoff.property("active"))
                if order == "native-first":
                    window.nativeClear()
                elif order == "observer-first":
                    QMetaObject.invokeMethod(observer, "observedPress")
                window.qtClosedMenu()
                self.assertFalse(handoff.property("active"))
                if order == "escape-before-ack":
                    QMetaObject.invokeMethod(observer, "acceptRegistration")
                window.nativeClear()
                self.assertEqual(window.property("dismissals"), index)
                # A subsequent, separately observed outside press still closes
                # the parent. Menu credit must not persist across presses.
                QMetaObject.invokeMethod(observer, "acceptRegistration")
                QMetaObject.invokeMethod(observer, "observedPress")
                QMetaObject.invokeMethod(observer, "dismissed")
                self.assertEqual(window.property("dismissals"), index + 1)
        self.assertEqual(window.property("innerDismissals"), 4)

    def test_outside_window_motion_yields_without_closing_and_can_rearm(self):
        window = self.fixture("""
            NativeFocusHandoff { id: handoff; objectName: "handoff"; focusFollowsPointer: true; windows: [window]; targetWindow: window }
            function openKeyboard() { handoff.beginOpening(true, window); handoff.opened = true }
            function rearm() { handoff.requestFocus(window) }
            function mappingCallback() { handoff.requestFocus(window, false) }
        """)
        handoff = window.findChild(QObject, "handoff")
        window.openKeyboard()
        APP.processEvents()
        self.move(window, -500, 10)
        self.move(window, -501, 10)
        self.move(window, -502, 10)
        self.assertFalse(handoff.property("active"))
        self.assertTrue(handoff.property("opened"))
        window.mappingCallback()
        self.assertFalse(handoff.property("active"))
        self.move(window, 9, 9)
        self.move(window, 10, 10)
        self.assertFalse(handoff.property("active"))
        window.rearm()
        self.assertTrue(handoff.property("active"))
        handoff.setProperty("opened", False)
        self.assertFalse(handoff.property("active"))

    def test_keyboard_bootstrap_waits_for_mapping_and_survives_stationary_samples(self):
        window = self.fixture("""
            NativeFocusHandoff { id: handoff; objectName:"handoff"; focusFollowsPointer:true; ready:false; windows:[window]; targetWindow:window }
            function openKeyboard() { handoff.beginOpening(true,window); handoff.opened=true }
            function stationarySamples() { handoff.sample(Qt.point(-500,10)); handoff.sample(Qt.point(-500,10)) }
        """)
        handoff = window.findChild(QObject, "handoff")
        window.openKeyboard()
        self.assertFalse(handoff.property("active"))
        handoff.setProperty("ready", True)
        self.assertTrue(handoff.property("active"))
        window.stationarySamples()
        self.assertTrue(handoff.property("active"))

    def test_bootstrap_observers_are_destroyed_after_each_opening(self):
        window = self.fixture("""
            NativeFocusHandoff { id:handoff; focusFollowsPointer:true; windows:[window]; targetWindow:window }
            function start() { handoff.beginOpening(true,window); handoff.opened=true }
            function stop() { handoff.opened=false }
        """)
        for _ in range(3):
            window.start()
            APP.processEvents()
            handlers = [item for item in window.contentItem().children() if item.metaObject().className() == "QQuickPointHandler"]
            self.assertEqual(len(handlers), 1)
            window.stop()
            APP.processEvents()
            QCoreApplication.sendPostedEvents(None, QEvent.DeferredDelete)
            handlers = [item for item in window.contentItem().children() if item.metaObject().className() == "QQuickPointHandler"]
            self.assertEqual(handlers, [])

    def test_pointer_open_and_compositor_clear_keep_open_only_when_enabled(self):
        window = self.fixture("""
            property int dismissals: 0
            NativeFocusHandoff { id: handoff; objectName: "handoff"; windows: [window]; targetWindow: window; onDismissed: window.dismissals++ }
            function clearGrab() { handoff.nativeGrab.cleared() }
        """)
        handoff = window.findChild(QObject, "handoff")
        handoff.setProperty("opened", True)
        self.assertTrue(handoff.property("active"))
        window.clearGrab()
        self.assertEqual(window.property("dismissals"), 1)
        handoff.setProperty("focusFollowsPointer", True)
        self.assertFalse(handoff.property("active"))
        window.clearGrab()
        self.assertEqual(window.property("dismissals"), 1)
        self.assertTrue(handoff.property("opened"))

    def test_backmost_observer_preserves_control_hover_click_and_drag(self):
        window = self.fixture("""
            property int clicks: 0
            NativeFocusHandoff { id: handoff; objectName: "handoff"; focusFollowsPointer: true; windows: [window]; targetWindow: window }
            MouseArea { objectName: "area"; x:20; y:20; width:50; height:30; hoverEnabled:true; onClicked: window.clicks++ }
            Button { objectName: "button"; x:110; y:20; width:80; height:30; hoverEnabled:true; onClicked: window.clicks++ }
            function openKeyboard() { handoff.beginOpening(true, window); handoff.opened = true }
        """)
        window.openKeyboard()
        for name, x, prop in [("area", 30, "containsMouse"), ("button", 120, "hovered")]:
            self.move(window, x, 30)
            self.assertTrue(window.findChild(QObject, name).property(prop))
            QTest.mouseClick(window, Qt.LeftButton, Qt.NoModifier, QPoint(x, 30))
        self.assertEqual(window.property("clicks"), 2)
        self.move(window, 30, 30)
        QTest.mousePress(window, Qt.LeftButton, Qt.NoModifier, QPoint(30, 30))
        self.move(window, -500, 10)
        self.assertTrue(window.findChild(QObject, "area").property("pressed"))
        self.assertTrue(window.findChild(QObject, "handoff").property("active"))
        QTest.mouseRelease(window, Qt.LeftButton, Qt.NoModifier, QPoint(-500, 10))
        self.assertFalse(window.findChild(QObject, "area").property("pressed"))

    def test_pointer_focus_uses_real_motion_and_preserves_pressed_control(self):
        window = self.fixture("""
            PointerFocus { id: follow; objectName:"follow"; scope: window.contentItem; enabled:true }
            Button { objectName:"first"; x:20; y:20; width:70; height:30; hoverEnabled:true }
            Button { objectName:"second"; x:120; y:20; width:70; height:30; hoverEnabled:true }
        """)
        first = window.findChild(QObject, "first")
        second = window.findChild(QObject, "second")
        self.move(window, 9, 9)
        self.move(window, 10, 10)
        self.move(window, 30, 30)
        self.assertTrue(first.property("activeFocus"))
        self.move(window, 130, 30)
        self.assertTrue(second.property("activeFocus"))
        self.assertTrue(second.property("hovered"))
        QTest.mousePress(window, Qt.LeftButton, Qt.NoModifier, QPoint(130, 30))
        self.move(window, 30, 30)
        self.assertTrue(second.property("activeFocus"))
        QTest.mouseRelease(window, Qt.LeftButton, Qt.NoModifier, QPoint(30, 30))

    def test_real_frame_opt_in_focus_ignores_stationary_layout_and_disabled_targets(self):
        window = self.fixture("""
            PanelPopupFrame {
                objectName: "frame"; width:240; height:160; contentPadding:0; animationsEnabled:false
                popupHost: window.contentItem
                contentComponent: Component { Item {
                    implicitHeight:140
                    Button { objectName:"first"; x:20; y:20; width:70; height:30 }
                    Button { objectName:"second"; x:120; y:20; width:70; height:30 }
                } }
            }
        """)
        frame = window.findChild(QObject, "frame")
        first = window.findChild(QObject, "first")
        second = window.findChild(QObject, "second")
        self.move(window, 9, 9)
        self.move(window, 30, 30)
        self.assertFalse(first.property("activeFocus"))
        frame.setProperty("focusFollowsPointer", True)
        self.move(window, 10, 10)
        self.move(window, 31, 30)
        self.assertTrue(first.property("activeFocus"))
        # Move another eligible target under a stationary pointer. Synthetic
        # layout hover must not transfer focus away from the current target.
        second.setProperty("x", 20)
        APP.processEvents()
        self.assertTrue(first.property("activeFocus"))
        second.setProperty("enabled", False)
        self.move(window, 32, 30)
        self.assertFalse(second.property("activeFocus"))
        frame.setProperty("focusFollowsPointer", False)

    def test_real_frame_does_not_take_focus_from_overlay_dropdown_or_overflow(self):
        window = self.fixture("""
            PanelPopupFrame {
                id:frame; width:240; height:160; contentPadding:0; animationsEnabled:false
                focusFollowsPointer:true; popupHost:window.contentItem
                contentComponent: Component { Item {
                    implicitHeight:140
                    property Item dropdownSurface: dropdown.opened ? dropdown.contentItem : null
                    property Item overflowSurface: null
                    Button { objectName:"frameCommand"; x:20; y:20; width:70; height:30 }
                    Popup {
                        id:dropdown; objectName:"dropdown"; parent:Overlay.overlay
                        x:110; y:70; width:110; height:70; focus:true; closePolicy:Popup.CloseOnEscape
                        contentItem:Button { objectName:"menuCommand"; text:"Menu" }
                    }
                    function openDropdown() { dropdown.open(); dropdown.contentItem.forceActiveFocus(Qt.PopupFocusReason) }
                    function closeDropdown() { dropdown.close() }
                } }
            }
            function openDropdown() { frame.menu.openDropdown() }
            function closeDropdown() { frame.menu.closeDropdown() }
            function guardOverflow() { frame.menu.overflowSurface=frame.menu; frame.menu.forceActiveFocus() }
        """)
        self.move(window, 9, 9)
        self.move(window, 10, 10)
        window.openDropdown()
        APP.processEvents()
        menu = window.findChild(QObject, "menuCommand")
        self.assertTrue(menu.property("activeFocus"))
        self.move(window, 30, 30)
        self.assertTrue(menu.property("activeFocus"))
        window.closeDropdown()
        window.guardOverflow()
        APP.processEvents()
        self.move(window, 31, 30)
        self.assertFalse(window.findChild(QObject, "frameCommand").property("activeFocus"))

    def test_frame_focus_resolver_ignores_host_press_observer_and_rest_region(self):
        window = self.fixture("""
            PanelPopupFrame {
                id:frame; width:240; height:160; contentPadding:0; animationsEnabled:false
                focusFollowsPointer:true; popupHost:window.contentItem
                contentComponent:Component { Item {
                    implicitHeight:140
                    Button { objectName:"first"; x:20; y:20; width:70; height:30 }
                    Button { objectName:"second"; x:120; y:20; width:70; height:30 }
                } }
            }
            Item { anchors.fill:parent; z:1000; PointHandler { acceptedButtons:Qt.AllButtons } }
            Item { anchors.fill:parent; z:1001 }
        """)
        self.move(window, 9, 9)
        self.move(window, 10, 10)
        self.move(window, 30, 30)
        self.assertTrue(window.findChild(QObject, "first").property("activeFocus"))
        self.move(window, 130, 30)
        self.assertTrue(window.findChild(QObject, "second").property("activeFocus"))


if __name__ == "__main__":
    unittest.main()

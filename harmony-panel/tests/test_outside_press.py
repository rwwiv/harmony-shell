"""Physical-press classification and Qt/socket ordering, entirely offline."""

import os
from pathlib import Path
import subprocess
import tempfile
import unittest

os.environ["QT_QPA_PLATFORM"] = "offscreen"

from PySide6.QtCore import QObject, QUrl
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QJSEngine, QQmlComponent, QQmlEngine

PANEL = Path(__file__).parents[1]
APP = QGuiApplication.instance() or QGuiApplication([])


class OutsidePressLuaTests(unittest.TestCase):
    def run_lua(self, body):
        source = r'''
events, bindings, layers = {}, {}, {}
point = {x = 0, y = 0}
hl = {
  dispatch = function(callback) callback() end,
  dsp = {event = function(text) return function() events[#events + 1] = text end end},
  bind = function(key, callback, options) bindings[key] = {callback, options} end,
  get_layers = function() return layers end,
  get_cursor_pos = function() return point end,
}
local M = dofile(arg[1])
assert(events[1] == "harmony-outside-v1|reset")
function native(namespace, x, y, pid, monitor)
  return {namespace = namespace or "harmony-panel-popover", x = x or -1200,
    y = y or -200, w = 400, h = 800, mapped = true,
    pid = pid or 10, monitor = {name = monitor or "left", x = -1200, y = -200, scale = 1.5}}
end
function surface(namespace, side, boxes)
  return {namespace = namespace or "harmony-panel-popover", screen = "left",
    side = side or "only", rects = boxes or {{x = 20, y = 10, w = 200, h = 100}}}
end
function registration(id, role)
  return {id = id or "10-1-1", revision = 1, active = true, pid = 10,
    role = role or "panel", bars = true, surfaces = {surface()}, inner = {}}
end
function register(value)
  M.update(value)()
  assert(events[#events]:find("|ack|", 1, true))
end
function press(x, y)
  point = {x = x, y = y}
  local before = #events
  bindings["mouse:272"][1]()
  return #events - before
end
''' + body
        result = subprocess.run(
            ["lua", "-", str(PANEL / "hyprland/outside_press.lua")],
            input=source, text=True, capture_output=True, timeout=10,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_negative_origin_local_masks_gaps_and_no_dpr_multiplication(self):
        self.run_lua('''
layers = {native()}
register(registration())
assert(press(-1170, -180) == 0) -- actual input, no scale conversion
assert(press(-1000, -150) == 0) -- disabled controls/gaps still inside
assert(press(-1200, -200) == 1) -- transparent native host is outside
assert(events[#events]:match("|press|%d+|0$"))
assert(press(-500, 300) == 1) -- another monitor is outside
''')

    def test_external_monitor_native_global_origin_is_not_added_twice(self):
        self.run_lua('''
-- Captured native layout: DP-1 begins at x=1536; its popup begins at x=3766.
-- The input mask remains window-local, independently of monitor scale.
layers = {{namespace = "harmony-panel-popover", x = 3766, y = 42,
  w = 376, h = 1578, mapped = true, pid = 10,
  monitor = {name = "DP-1", x = 1536, y = 0, scale = 1.3333333}}}
local value = registration()
value.surfaces[1].screen = "DP-1"
register(value)
assert(press(3814, 90) == 0) -- local (48,48), inside the popup
assert(press(4200, 90) == 1) -- genuinely outside its input mask
layers[#layers + 1] = {namespace = "harmony-panel", x = 1536, y = 0,
  w = 2880, h = 38, mapped = true, pid = 10,
  monitor = {name = "DP-1", x = 1536, y = 0, scale = 1.3333333}}
assert(press(2000, 20) == 0) -- admitted bar, not another outside press
''')

    def test_inner_outside_closes_only_inner_and_inside_is_untouched(self):
        self.run_lua('''
layers = {native()}
local value = registration()
value.inner = {{surface = surface(), rect = {x = 250, y = 50, w = 100, h = 100}}}
register(value)
assert(press(-900, -100) == 0)
assert(press(-1170, -180) == 1)
assert(events[#events]:match("|press|%d+|1$"))
assert(press(-500, 300) == 1)
assert(events[#events]:match("|press|%d+|1$")) -- never cascades to root
''')

    def test_global_origins_and_fractional_scales_for_cards_menus_and_bars(self):
        for mx, my, lx, ly in ((0, 0, 100, 50), (1536, 0, 1800, 100),
                               (-1200, -200, -1100, -150), (0, 900, 100, 950)):
            for scale in (1, 1.25, 1.5, 2):
                with self.subTest(origin=(mx, my), scale=scale):
                    self.run_lua(f'''
layers = {{{{namespace = "harmony-panel-popover", x = {lx}, y = {ly},
  w = 400, h = 800, mapped = true, pid = 10,
  monitor = {{name = "left", x = {mx}, y = {my}, scale = {scale}}}}}}}
local value = registration()
register(value)
assert(press({lx + 30}, {ly + 20}) == 0)
assert(press({lx + 230}, {ly + 20}) == 1)
value.revision = 2
value.inner = {{{{surface = surface(), rect = {{x = 250, y = 50, w = 100, h = 100}}}}}}
register(value)
assert(press({lx + 280}, {ly + 70}) == 0)
assert(press({lx + 30}, {ly + 20}) == 1)
assert(events[#events]:match("|press|%d+|1$"))
value.revision = 3
value.inner = {{}}
register(value)
layers[2] = {{namespace = "harmony-panel", x = {mx}, y = {my},
  w = 1000, h = 800, mapped = true, pid = 10,
  monitor = {{name = "left", x = {mx}, y = {my}, scale = {scale}}}}}
assert(press({mx + 10}, {my + 10}) == 0)
assert(press({mx + 10}, {my + 50}) == 1)
''')

    def test_confirmation_footprint_and_monitor_identity_are_explicit(self):
        self.run_lua('''
local value = registration()
value.surfaces[1].rects = {{x = 20, y = 10, w = 200, h = 30},
  {x = 20, y = 10, w = 200, h = 180}}
layers = {native(), native(nil, 0, 0, 10, "other")}
register(value)
assert(press(-1170, -40) == 0) -- vacated confirmation region remains inside
assert(press(-1170, 0) == 1)
layers[1].x = nil
assert(press(-1170, 0) == 0) -- unknown coordinate space never dismisses
''')

    def test_bar_switching_and_cross_process_history_cover(self):
        self.run_lua('''
local value = registration("10-1-1", "history")
value.surfaces = {surface("harmony-notification-list")}
layers = {native("harmony-notification-list"), native("harmony-panel-popover", 0, 0, 20)}
register(value)
assert(press(800, 600) == 0) -- shell wins even before context IPC arrives
layers = {native("harmony-notification-list"), native("harmony-panel", 0, 0, 20)}
assert(press(10, 10) == 0) -- opener/repeated bell/module switch is explicit
assert(press(10, 100) == 1) -- below the explicit bar frame, not inside host bounds
assert(press(900, 600) == 1)
layers[2] = native("harmony-session", 0, 0, 20)
assert(press(900, 600) == 0)
layers[2] = native("qs-dmenu", 0, 0, 20)
assert(press(900, 600) == 0) -- launcher contract stays separate
''')

    def test_root_child_native_identity_and_unknown_layers_fail_open(self):
        self.run_lua('''
local value = registration()
value.surfaces = {surface(nil, "right"), surface(nil, "left")}
layers = {native(nil, -1200), native(nil, -1700)}
register(value)
assert(press(-1670, -180) == 0)
assert(press(-1170, -180) == 0)
assert(press(0, 0) == 1)
layers[2].x = layers[1].x -- ambiguous identity: never guess
assert(press(0, 0) == 0)
layers = {native()} -- cannot resolve both group members to one native surface
assert(press(0, 0) == 0)
layers = {}
assert(press(0, 0) == 0)
''')

    def test_crashed_owner_is_retired_and_old_identity_cannot_close_successor(self):
        self.run_lua('''
layers = {native()}
local value = registration()
register(value)
layers[1].pid = 11
assert(press(0, 0) == 0)
layers[1].pid = 10
assert(press(0, 0) == 0) -- a late mapping cannot resurrect a retired registration
M.update(value)()
assert(press(0, 0) == 0)
value.revision = 2
register(value)
assert(press(0, 0) == 1)
''')

    def test_real_child_placement_adapters_identify_left_and_right_native_children(self):
        engine = QJSEngine()
        result = engine.evaluate((PANEL / "PopupPlacement.js").read_text())
        self.assertFalse(result.isError(), result.toString())
        child_source = (PANEL / "ConnectivityPopover.qml").read_text()
        child_binding = child_source.split("readonly property string outsideSide:", 1)[1].splitlines()[0].strip()
        root_source = (PANEL / "PanelPopover.qml").read_text()
        root_binding = root_source.split("readonly property var outsideSurface:", 1)[1].split("readonly property var outsideInnerLayers:", 1)[0].strip()
        for root_left, expected in ((8, "right"), (800, "left")):
            with self.subTest(child_side=expected):
                root_right = 1200 - root_left - 376
                child_left = engine.evaluate(f"childLeft(1200, {root_left}, 376, 376, 12)").toNumber()
                result = engine.evaluate(f'''var Placement = {{childSide: childSide}};
                    var screen = {{width: 1200}};
                    var parentPopup = {{margins: {{right: {root_right}}}, width: 376}};
                    var margins = {{left: {child_left}}};
                    {child_binding}''')
                self.assertFalse(result.isError(), result.toString())
                side = result.toString()
                self.assertEqual(side, expected)
                result = engine.evaluate('var frame = {}; var root = {childPopup: {visible: true, outsideSide: "' + side + '"}}; ' + root_binding)
                self.assertFalse(result.isError(), result.toString())
                parent_side = result.property("side").toString()
                self.assertNotEqual(parent_side, side)
                self.run_lua(f'''
local value = registration()
value.surfaces = {{surface(nil, "{parent_side}"), surface(nil, "{side}")}}
layers = {{native(nil, {-1200 + root_left}), native(nil, {-1200 + child_left})}}
register(value)
assert(press({-1200 + root_left + 30}, -180) == 0)
assert(press({-1200 + child_left + 30}, -180) == 0)
assert(press(900, 600) == 1)
value.revision = 2
value.inner = {{{{surface = value.surfaces[2], rect = {{x = 20, y = 10, w = 200, h = 100}}}}}}
register(value)
assert(press({-1200 + child_left + 30}, -180) == 0)
assert(press({-1200 + root_left + 30}, -180) == 1)
assert(events[#events]:match("|press|%d+|1$"))
''')

    def test_revision_fences_reject_late_updates_unregister_and_validate(self):
        self.run_lua('''
layers = {native()}
local value = registration()
value.revision = 4
register(value)
M.update({id = value.id, revision = 3, active = false})()
assert(press(0, 0) == 1)
M.update({id = value.id, revision = 5, active = false})()
assert(press(0, 0) == 0)
M.update(value)() -- old queued registration cannot resurrect
assert(press(0, 0) == 0)
local invalid = registration("10-1-2")
invalid.surfaces[1].rects[1].w = 0/0
assert(not pcall(function() M.update(invalid)() end))
''')

    def test_only_non_consuming_press_bindings_leave_modifiers_and_inhibitors_alone(self):
        self.run_lua('''
local count = 0
for key, binding in pairs(bindings) do
  count = count + 1
  assert(key == "mouse:272" or key == "mouse:273" or key == "mouse:274")
  local flags = binding[2]
  assert(flags.non_consuming and flags.ignore_mods and flags.transparent)
  assert(not flags.release and not flags.click and not flags.mouse)
  assert(not flags.dont_inhibit and not flags.locked and not flags.allow_input_capture)
end
assert(count == 3)
''')


class OutsidePressBrokerTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory(prefix="outside-press-", dir="/tmp/opencode")
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)
        self.engine = QQmlEngine()
        self.errors = []
        self.engine.warnings.connect(lambda errors: self.errors.extend(error.toString() for error in errors))
        self.addCleanup(lambda: self.assertEqual(self.errors, []))
        self.addCleanup(self.engine.deleteLater)
        policy = (PANEL / "OutsidePressPolicy.js").read_text()
        (self.root / "OutsidePressPolicy.js").write_text(policy)
        source = (PANEL / "OutsidePressBroker.qml").read_text()
        source = source.replace("import Quickshell\n", "").replace("import Quickshell.Hyprland\n", "")
        source = source.replace("Scope {", "Item {").replace("Quickshell.processId", "1234").replace("Hyprland", "transport")
        source = source.replace("    id: root", '''    id: root
    property QtObject transport: QtObject {
        signal rawEvent(var event)
        property var commands: []
        function dispatch(value) { commands = commands.concat([value]); }
    }''')
        (self.root / "OutsidePressBroker.qml").write_text(source)
        self.component = QQmlComponent(self.engine)
        self.component.setData(b'''import QtQuick
import "."
Window {
    id: window; width: 400; height: 300
    property int dismissals: 0
    property int innerDismissals: 0
    Item { id: region; x: 20; y: 30; width: 100; height: 100 }
    Item { id: menu; x: 130; y: 30; width: 100; height: 100 }
    OutsidePressBroker {
        id: broker; objectName: "broker"
        surfaces: [{window: window, namespace: "harmony-test", items: [region]}]
        onDismissed: window.dismissals++
    }
    function open() { broker.opening++; broker.enabled = true; }
    function reopen() { broker.enabled = false; broker.opening++; broker.enabled = true; }
    function enableMenu() {
        broker.innerLayers = [{surface: broker.surfaces[0], item: menu,
            dismiss: () => { window.innerDismissals++; broker.innerLayers = []; }}];
    }
    function qtClosedMenu() { broker.innerLayers = []; }
    function moveRegion() { region.x += 20; }
    function disableRegion() { region.enabled = false; }
    function receiveEvent(kind, sequence, inner, revision) {
        broker.receive("harmony-outside-v1|" + broker.identifier + "|" + revision + "|" + kind + "|" + sequence + "|" + inner);
    }
    function reset() { broker.receive("harmony-outside-v1|reset"); }
    function commands() { return broker.transport.commands.length; }
}''', QUrl.fromLocalFile(str(self.root / "fixture.qml")))
        self.window = self.component.create()
        self.assertIsNotNone(self.window, "\n".join(error.toString() for error in self.component.errors()))
        self.addCleanup(self.window.deleteLater)
        self.addCleanup(self.window.close)
        APP.processEvents()
        self.broker = self.window.findChild(QObject, "broker")

    def revision(self):
        return self.broker.property("revision")

    def event(self, kind="press", sequence=1, inner=0, revision=None):
        self.window.receiveEvent(kind, sequence, inner, self.revision() if revision is None else revision)

    def arm(self):
        APP.processEvents()
        self.event("ack", 0)
        self.assertTrue(self.broker.property("armed"))

    def test_legacy_off_is_inert_and_ack_is_an_opening_barrier(self):
        self.assertEqual(self.window.commands(), 0)
        self.window.open()
        self.event()
        self.assertEqual(self.window.property("dismissals"), 0)
        self.arm()
        self.event()
        self.assertEqual(self.window.property("dismissals"), 1)
        self.event(sequence=2)
        self.assertEqual(self.window.property("dismissals"), 1)

    def test_menu_first_no_cascade_and_qt_close_before_socket_event(self):
        self.window.open()
        self.window.enableMenu()
        self.arm()
        old = self.revision()
        self.event(inner=1)
        self.assertEqual(self.window.property("innerDismissals"), 1)
        self.assertEqual(self.window.property("dismissals"), 0)
        self.event(sequence=2, revision=old)
        self.assertEqual(self.window.property("dismissals"), 0)
        self.window.enableMenu()
        self.arm()
        old = self.revision()
        self.window.qtClosedMenu()
        self.event(inner=1, revision=old)
        self.assertEqual(self.window.property("innerDismissals"), 1)
        self.assertEqual(self.window.property("dismissals"), 0)

    def test_close_reopen_and_reused_host_switch_reject_old_click_and_ack(self):
        self.window.open()
        self.arm()
        old = self.revision()
        self.window.reopen()
        self.event(revision=old)
        self.event("ack", 2, revision=old)
        self.assertFalse(self.broker.property("armed"))
        self.arm()
        old = self.revision()
        self.broker.setProperty("opening", self.broker.property("opening") + 1)
        self.event(revision=old)
        self.assertEqual(self.window.property("dismissals"), 0)

    def test_compositor_reload_rearms_and_malformed_or_replayed_events_are_ignored(self):
        self.window.open()
        self.arm()
        self.window.reset()
        self.assertFalse(self.broker.property("armed"))
        self.arm()
        self.event(sequence=0)
        self.broker.receive("harmony-outside-v1|bad|1|press|1|0")
        self.broker.receive("harmony-outside-v1|1234|NaN|press|1|0")
        self.assertEqual(self.window.property("dismissals"), 0)

    def test_geometry_changes_invalidate_immediately_but_disabled_controls_stay_inside(self):
        self.window.open()
        self.arm()
        revision = self.revision()
        self.window.disableRegion()
        self.assertEqual(self.revision(), revision)
        self.window.moveRegion()
        self.assertGreater(self.revision(), revision)
        self.assertFalse(self.broker.property("armed"))
        self.event(revision=revision)
        self.assertEqual(self.window.property("dismissals"), 0)


if __name__ == "__main__":
    unittest.main()

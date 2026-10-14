pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import QtTest
import ".."
import "../components"
import "../components/PanelStyle.js" as Style
import "../components/Squircle.js" as Squircle

TestCase {
    id: tests
    name: "TrayStrip"
    when: windowShown
    visible: true
    width: 640
    height: 720
    Component {
        id: itemFactory
        QtObject {
            property string id: "duplicate"
            property string title: "App"
            property string tooltipTitle: "App status"
            property string tooltipDescription: "Application details"
            property string icon: ""
            property int status: 1
            property bool onlyMenu: false
            property bool hasMenu: true
            property var menu: null
            property int activations: 0
            property bool throwsQMLException: false
            function activate() {
                if (throwsQMLException)
                    throw new Error("fixture QML exception");
                ++activations;
            }
        }
    }
    Component {
        id: entryFactory
        QtObject {
            property string text: "&Action"
            property bool enabled: true
            property bool isSeparator: false
            property int buttonType: 0
            property int checkState: Qt.Unchecked
            property string icon: ""
            property bool hasChildren: false
            property var children: []
            property bool throwsQMLException: false
            property int triggers: 0
            function triggered() {
                if (throwsQMLException)
                    throw new Error("fixture menu QML exception");
                ++triggers;
            }
        }
    }
    Component {
        id: sourceFactory
        Item {
            property var menu: null
            property int depth: 0
            property string heading: ""
            readonly property var entries: menu ? menu.children : []
        }
    }
    Component {
        id: hostFactory
        Item {
            id: host
            width: 376
            height: 700
            property alias frame: frame
            PanelPopupFrame {
                id: frame
                x: host.width - Style.popupShadowPadding - width
                y: Style.popupShadowPadding
                height: implicitHeight
                popupHost: host
                contentComponent: TrayStrip {
                    animationsEnabled: false
                    menuSourceComponent: sourceFactory
                }
            }
        }
    }
    SignalSpy { id: accepted; signalName: "activated" }
    SignalSpy { id: emptied; signalName: "emptied" }
    SignalSpy { id: requested; signalName: "trayMenuRequested" }
    function init() {
        failOnWarning(/.*/);
        mouseMove(tests, 630, 710);
    }
    function app(properties) {
        const item = createTemporaryObject(itemFactory, tests, properties || {});
        verify(item !== null);
        return item;
    }
    function entry(properties) {
        return createTemporaryObject(entryFactory, tests, properties || {});
    }
    function make(count) {
        const inventory = [];
        for (let i = 0; i < count; ++i)
            inventory.push(app({ title: "App " + i }));
        const host = createTemporaryObject(hostFactory, tests);
        verify(host !== null);
        const strip = host.frame.menu;
        strip.items = inventory;
        accepted.target = strip;
        emptied.target = strip;
        requested.target = strip;
        accepted.clear();
        emptied.clear();
        requested.clear();
        verify(waitForRendering(host));
        return { host: host, frame: host.frame, strip: strip, items: inventory };
    }
    function test_geometry_data() {
        return [
            { tag: "one", n: 1, w: 40, h: 40 },
            { tag: "seven", n: 7, w: 232, h: 40 },
            { tag: "eight", n: 8, w: 264, h: 40 },
            { tag: "nine", n: 9, w: 264, h: 72 },
            { tag: "twelve", n: 12, w: 264, h: 72 },
            { tag: "twenty", n: 20, w: 264, h: 104 }
        ];
    }
    function test_geometry(data) {
        const f = make(data.n);
        compare(f.frame.width, data.w);
        compare(f.frame.height, data.h);
        compare(f.strip.width, data.w);
        compare(f.strip.popupRadius, 16);
        compare(findChild(f.frame, "osdFramePath").pathElements[0].path, Squircle.path(0.5, 0.5, data.w - 1, data.h - 1, 15.5));
        compare(f.frame.x + f.frame.width, 368);
        for (let i = 0; i < data.n; ++i) {
            const cell = f.strip.cellAt(i);
            const center = cell.mapToItem(f.strip, cell.width / 2, cell.height / 2);
            compare(center.x, data.w - 20 - 32 * (i % 8));
            compare(center.y, 20 + 32 * Math.floor(i / 8));
            compare(cell.trayItem, f.items[i]);
            compare(cell.width, 32);
            compare(cell.height, 32);
        }
    }
    function test_rtl_arrival_duplicate_identity_and_surviving_focus() {
        const f = make(7);
        f.strip.keyboardMode = true;
        f.strip.focusCell(3);
        const cells = f.items.map((item, i) => f.strip.cellAt(i));
        const centers = cells.map(cell => cell.mapToItem(f.host, 16, 16));
        const newcomer = app();
        f.strip.items = f.items.concat([newcomer]);
        verify(waitForRendering(f.host));
        for (let i = 0; i < 7; ++i) {
            compare(f.strip.cellAt(i), cells[i]);
            compare(cells[i].mapToItem(f.host, 16, 16), centers[i]);
        }
        compare(f.strip.cellAt(7).trayItem, newcomer);
        verify(cells[3].activeFocus);
        f.strip.items = [f.items[0], f.items[2], f.items[3], f.items[4], f.items[5], f.items[6], newcomer];
        compare(f.strip.cellAt(2), cells[3]);
        verify(cells[3].activeFocus);
        compare(f.strip.visibleItems.length, 7);
    }
    function test_art_missing_box_tile_band_shadow_ring_and_attention() {
        const f = make(1);
        const cell = f.strip.cellAt(0);
        compare(cell.art.width, 16);
        compare(cell.art.height, 16);
        compare(cell.art.x, 8);
        compare(cell.art.y, 8);
        compare(cell.art.opacity, 1);
        compare(cell.art.layer.enabled, false);
        compare(cell.art.children.length, 1);
        const image = cell.art.children[0];
        compare(image.fillMode, Image.PreserveAspectFit);
        verify(image.smooth && image.mipmap);
        compare(image.sourceSize.width, 16);
        verify(cell.art.fallback && !image.visible);
        verify(cell.tile.visible);
        compare(cell.tile.x, 4);
        compare(cell.tile.y, 4);
        compare(cell.tile.width, 24);
        compare(cell.tile.faceTop, PopupStyle.osdSolid);
        compare(cell.tile.faceBottom, Qt.darker(PopupStyle.osdSolid, 1.25));
        compare(PopupStyle.osdSolid, "#1c1917");
        const tilePixels = grabImage(f.host);
        const tileOrigin = cell.tile.mapToItem(f.host, 0, 0);
        const tx = tileOrigin.x + 12;
        const ty = tileOrigin.y;
        compare(tilePixels.alpha(tx, ty + 12), 255);
        verify(tilePixels.red(tx, ty + 2) > tilePixels.red(tx, ty + 21), "the face really paints its vertical gradient");
        verify(tilePixels.red(tx, ty) > tilePixels.red(tx, ty + 2), "the top band really paints over the face");
        const face = findChild(cell, "trayTileFace");
        const band = findChild(cell, "trayTileBand");
        compare(face.fillGradient.stops[0].color, cell.tile.faceTop);
        compare(face.fillGradient.stops[1].color, cell.tile.faceBottom);
        compare(band.fillRule, ShapePath.OddEvenFill);
        compare(band.fillGradient.stops[0].color, Qt.tint(Qt.tint(cell.tile.faceTop, PopupStyle.osdEdge), Style.osdCmdFill));
        const shadow = findChild(cell, "trayTileShadow");
        compare(shadow.source, findChild(cell, "trayTileShape"));
        compare(shadow.source.children.length, 0);
        compare(shadow.opacity, 0.4);
        compare(shadow.blurMax, 2);
        compare(shadow.y, cell.tile.y - cell.tile.y + 1);
        const ring = findChild(cell, "trayTileRing");
        verify(!ring.visible);
        compare(findChild(cell, "trayTileRingPath").strokeWidth, 2);
        compare(cell.tile.ringPath, Squircle.path(-2, -2, 28, 28, 14));
        mouseMove(cell, 16, 16);
        compare(cell.tile.faceTop, Qt.tint(PopupStyle.osdSolid, PopupStyle.translucent(Style.osdCmdFill, 0.06)));
        compare(shadow.opacity, 0.4);
        mousePress(cell, 16, 16);
        compare(shadow.opacity, 0);
        compare(cell.tile.faceTop, Qt.tint(PopupStyle.osdSolid, Style.osdCmdFill));
        mouseRelease(cell, 16, 16);
        compare(shadow.opacity, 0.4);
        f.items[0].status = 2;
        verify(cell.dot.visible);
        compare(cell.dot.width, 5);
        compare(cell.dot.x + 2.5, 25);
        compare(cell.dot.y + 2.5, 7);
        verify(Math.hypot(1, 1) - cell.dot.width / 2 < 0, "attention disc overlaps the art box corner");
        verify(2 * Math.pow(9 / 12, 4) < 1, "attention centre stays inside the tile contour");
        const dotCenter = cell.dot.mapToItem(f.strip, 2.5, 2.5);
        compare(dotCenter.x, f.strip.width - 11);
        compare(dotCenter.y, 11);
        compare(findChild(cell, "trayCellAttentionHalo").color, PopupStyle.osdSolid);
        compare(cell.art.opacity, 1);
        f.items[0].icon = "data:image/svg+xml," + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="6"><rect width="24" height="6" fill="white"/></svg>');
        tryCompare(image, "status", Image.Ready);
        compare(image.paintedWidth, 16);
        compare(image.paintedHeight, 4);
        // No label or replacement glyph exists anywhere inside a cell.
        function noText(item) {
            verify(!(item instanceof Text));
            for (const child of item.children)
                noText(child);
        }
        noText(cell);
    }
    function test_only_stop_rtl_grid_keys_and_quiet_entry() {
        const f = make(12);
        f.strip.reset();
        verify(f.strip.cellAt(0).activeFocus);
        verify(!f.strip.cellAt(0).visualFocus);
        verify(!f.strip.cellAt(0).tooltip.visible);
        keyClick(Qt.Key_Left);
        compare(f.strip.focusGroup.currentIndex, 1);
        verify(f.strip.cellAt(1).visualFocus);
        verify(f.strip.cellAt(1).tooltip.visible);
        keyClick(Qt.Key_Down);
        compare(f.strip.focusGroup.currentIndex, 9);
        keyClick(Qt.Key_Down);
        compare(f.strip.focusGroup.currentIndex, 9);
        keyClick(Qt.Key_Up);
        compare(f.strip.focusGroup.currentIndex, 1);
        keyClick(Qt.Key_Home);
        compare(f.strip.focusGroup.currentIndex, 0);
        keyClick(Qt.Key_Right);
        compare(f.strip.focusGroup.currentIndex, 0);
        keyClick(Qt.Key_End);
        compare(f.strip.focusGroup.currentIndex, 11);
        keyClick(Qt.Key_Left);
        compare(f.strip.focusGroup.currentIndex, 11);
        keyClick(Qt.Key_Backtab);
        compare(f.strip.focusGroup.currentIndex, 10);
        keyClick(Qt.Key_Tab);
        compare(f.strip.focusGroup.currentIndex, 11);
        compare(f.items.reduce((n, item) => n + item.activations, 0), 0);
        compare(f.items.filter((item, i) => f.strip.cellAt(i).activeFocusOnTab).length, 1);
        f.strip.reset();
        verify(f.strip.cellAt(0).activeFocus);
        verify(f.strip.cellAt(0).visualFocus);
        verify(!f.strip.cellAt(0).tooltip.visible);
    }
    function test_tooltip_two_lines_warm_handoff_host_clamp_and_press_hide() {
        const f = make(2);
        const first = f.strip.cellAt(0);
        const second = f.strip.cellAt(1);
        f.strip.animationsEnabled = true;
        first.trayItem.tooltipTitle = "A long application name with enough words to occupy the entire tooltip width";
        mouseMove(first, 16, 16);
        wait(700);
        verify(!first.tooltip.visible);
        tryCompare(first.tooltip, "visible", true, 100);
        verify(first.tooltip.opacity < 1, "the first tooltip still has its hover entrance");
        tryCompare(first.tooltip, "opacity", 1, 200);
        verify(f.strip.warm);
        compare(first.tooltip.descriptionLabel.text, first.trayItem.tooltipDescription);
        compare(first.tooltip.descriptionLabel.color, PopupStyle.secondary);
        compare(first.tooltip.width, 280);
        verify(first.tooltip.width > f.strip.width);
        compare(first.tooltip.x + first.tooltip.width, 368);
        mouseMove(second, 16, 16);
        verify(second.tooltip.visible);
        compare(second.tooltip.opacity, 1);
        verify(!first.tooltip.visible);
        mousePress(second, 16, 16);
        verify(!second.tooltip.visible);
        mouseRelease(second, 16, 16);
        verify(!second.tooltip.visible);
        mouseMove(tests, 630, 710);
        verify(!f.strip.warm);
        mouseMove(first, 16, 16);
        verify(!first.tooltip.visible);
    }
    function test_activation_QMLException_immediate_failure_and_stale_guard() {
        const f = make(1);
        const cell = f.strip.cellAt(0);
        f.items[0].throwsQMLException = true;
        mouseMove(cell, 16, 16);
        ignoreWarning("Tray activation failed duplicate Error: fixture QML exception");
        mouseClick(cell, 16, 16);
        compare(accepted.count, 0);
        compare(cell.failure, "Activation failed");
        verify(cell.tooltip.visible);
        compare(cell.tooltip.opacity, 1);
        compare(cell.tooltip.failureLabel.text, "Activation failed");
        compare(cell.tooltip.failureLabel.color, PopupStyle.error);
        verify(cell.Accessible.description.endsWith("Activation failed"));
        mouseMove(tests, 630, 710);
        tryCompare(cell, "hovered", false);
        compare(cell.visualFocus, false);
        compare(cell.failure, "");
        verify(!cell.tooltip.visible);
        f.items[0].throwsQMLException = false;
        f.strip.activate(f.items[0]);
        compare(accepted.count, 1);
        compare(f.items[0].activations, 1);
        f.strip.items = [];
        f.strip.activate(f.items[0]);
        compare(accepted.count, 1);
        compare(f.items[0].activations, 1);
    }
    function test_menu_only_headerless_328_row_band_and_source_return() {
        const action = entry();
        const f = make(12);
        f.items[9].menu = entry({ children: [action] });
        f.items[9].onlyMenu = true;
        const cell = f.strip.cellAt(9);
        f.strip.keyboardMode = true;
        f.strip.focusCell(9);
        f.strip.activate(f.items[9], true);
        verify(f.strip.menuOpen);
        compare(accepted.count, 0);
        compare(requested.count, 1);
        const dropdown = findChild(f.strip, "trayStripDropdown");
        compare(dropdown.width, 328);
        const bounds = dropdown.background.mapToItem(f.host, 0, 0, dropdown.width, dropdown.height);
        compare(bounds.x + bounds.width, 368);
        compare(bounds.y, f.frame.y + f.frame.height + 4);
        compare(findChild(f.strip.menu, "trayMenuHeader"), null);
        compare(findChild(f.strip.menu, "trayMenuFrame").y, 0);
        for (let i = 0; i < 12; ++i)
            verify(!f.strip.cellAt(i).tooltip.visible);
        compare(findChild(cell, "trayTileShadow").opacity, 0);
        compare(cell.tile.faceTop, Qt.tint(PopupStyle.osdSolid, PopupStyle.translucent(Style.osdCmdFill, 0.06)));
        verify(f.strip.handleEscape());
        verify(!f.strip.menuOpen);
        verify(cell.activeFocus && cell.visualFocus);
        verify(!cell.tooltip.visible);
        compare(f.strip.menu.menuSource, null);
        compare(f.strip.selectedItem, null);
        verify(!f.strip.handleEscape());
        f.strip.openMenu(f.items[9], true);
        verify(f.strip.menu.menuSource !== null);
        f.strip.closed();
        verify(!f.strip.menuOpen);
        compare(f.strip.menu.menuSource, null);
        verify(!f.strip.warm);
    }
    function test_missing_menu_and_menu_action_QMLException() {
        const f = make(1);
        const cell = f.strip.cellAt(0);
        mouseMove(cell, 16, 16);
        ignoreWarning("Tray menu failed duplicate missing application menu");
        f.strip.openMenu(f.items[0]);
        compare(cell.failure, "No application menu available");
        verify(cell.tooltip.visible);
        verify(!f.strip.menuOpen);
        const action = entry({ throwsQMLException: true });
        f.items[0].menu = entry({ children: [action] });
        f.strip.openMenu(f.items[0]);
        verify(f.strip.menuOpen);
        ignoreWarning("Tray menu action failed duplicate &Action Error: fixture menu QML exception");
        f.strip.menu.choose(action);
        compare(f.strip.menu.errorText, "Application menu action failed: Action");
        verify(f.strip.menuOpen);
        compare(action.triggers, 0);
        action.throwsQMLException = false;
        f.strip.menu.choose(action);
        compare(action.triggers, 1);
        verify(!f.strip.menuOpen);
        compare(accepted.count, 0);
    }
    function test_freeze_departures_null_arrivals_wait_and_last_departure_empties_once() {
        const f = make(3);
        mouseMove(f.strip.cellAt(0), 16, 16);
        verify(f.strip.frozen);
        const survivor = f.strip.cellAt(2);
        const newcomer = app();
        f.strip.items = [f.items[0], f.items[2], newcomer];
        compare(f.strip.visibleItems.length, 3);
        compare(f.strip.cellAt(1).trayItem, null);
        verify(!f.strip.cellAt(1).enabled);
        verify(!f.strip.cellAt(1).tile.visible);
        compare(f.strip.cellAt(2), survivor);
        compare(f.strip.visibleItems.indexOf(newcomer), -1);
        f.items[1].destroy();
        wait(0);
        compare(f.strip.cellAt(1).trayItem, null);
        mouseMove(tests, 630, 710);
        verify(!f.strip.frozen);
        compare(f.strip.cellAt(1), survivor);
        compare(f.strip.cellAt(2).trayItem, newcomer);
        f.items[0].menu = entry({ children: [entry()] });
        f.strip.openMenu(f.items[0]);
        verify(f.strip.frozen);
        const late = app();
        f.strip.items = [f.items[0], f.items[2], newcomer, late];
        verify(f.strip.menuOpen);
        compare(f.strip.visibleItems.indexOf(late), -1);
        f.strip.items = [];
        verify(!f.strip.menuOpen);
        compare(f.strip.menu.menuSource, null);
        compare(f.strip.visibleItems.length, 0);
        compare(emptied.count, 1);
        f.items[0].destroy();
        wait(0);
        f.strip.items = [];
        compare(emptied.count, 1);
    }
    function test_eighty_apps_edge_fade_scroll_indicator_and_click_inside_ramp() {
        const f = make(80);
        compare(f.frame.height, 296);
        compare(f.strip.viewport.contentHeight, 328);
        compare(f.strip.edgeFade.fadeSize, 16);
        verify(f.strip.edgeFade.active);
        verify(!f.strip.edgeFade.fadeTop && f.strip.edgeFade.fadeBottom);
        compare(f.strip.scrollIndicator.parent, f.strip.viewport.parent);
        f.strip.viewport.contentY = 16;
        verify(f.strip.edgeFade.fadeTop && f.strip.edgeFade.fadeBottom);
        verify(f.strip.scrollIndicator.shown);
        f.strip.viewport.contentY = 32;
        verify(f.strip.edgeFade.fadeTop && !f.strip.edgeFade.fadeBottom);
        const cell = f.strip.cellAt(8);
        const point = cell.mapToItem(f.strip, 16, 8);
        verify(point.y > 0 && point.y < 16);
        mouseClick(f.strip, point.x, point.y);
        compare(f.items[8].activations, 1);
        compare(accepted.count, 1);
    }
    function test_destroy_menu_owner_releases_handles_on_inventory_departure() {
        const f = make(2);
        f.items[0].menu = entry({ children: [entry()] });
        f.strip.openMenu(f.items[0]);
        verify(f.strip.menuOpen);
        f.strip.items = [f.items[1]];
        f.items[0].destroy();
        wait(0);
        verify(!f.strip.menuOpen);
        compare(f.strip.selectedItem, null);
        compare(f.strip.menu.menuSource, null);
        compare(f.strip.visibleItems.length, 1);
        compare(f.strip.cellAt(0).trayItem, f.items[1]);
        mouseMove(f.strip.cellAt(0), 16, 16);
        verify(f.strip.frozen);
        f.strip.items = [];
        f.items[1].destroy();
        wait(0);
        compare(emptied.count, 1);
        compare(f.strip.visibleItems.length, 0);
    }
    function test_departed_menu_owner_returns_keyboard_focus_to_clamped_survivor() {
        const f = make(3);
        f.items[1].menu = entry({ children: [entry()] });
        f.strip.keyboardMode = true;
        f.strip.focusCell(1);
        f.strip.openMenu(f.items[1], true);
        verify(f.strip.menuOpen);
        f.strip.items = [f.items[0], f.items[2]];
        verify(!f.strip.menuOpen);
        compare(f.strip.focusGroup.currentIndex, 1);
        verify(f.strip.cellAt(1).activeFocus);
        verify(f.strip.cellAt(1).visualFocus);
        verify(!f.strip.cellAt(1).tooltip.visible);
        keyClick(Qt.Key_Right);
        compare(f.strip.focusGroup.currentIndex, 0);
    }
    function test_owner_inventory_tooltip_identity_in_registration_order() {
        const table = [
            { id: "1", title: "", tooltipTitle: "Kolide - Device Status: All Good", onlyMenu: true },
            { id: "1Password_status_icon_1", title: "", tooltipTitle: "1Password", onlyMenu: false },
            { id: "chrome_status_icon_1", title: "", tooltipTitle: "You have 5 notifications", onlyMenu: false },
            { id: "Claude_status_icon_1", title: "", tooltipTitle: "Claude", onlyMenu: false },
            { id: "Fleet Desktop", title: "Fleet Desktop", tooltipTitle: "Fleet Desktop", onlyMenu: true },
            { id: "OpenChamber_status_icon_1", title: "", tooltipTitle: "OpenChamber — 20 sessions · 1 awaiting approval, 1 unread", onlyMenu: false },
            { id: "tailscale", title: "Disconnected", tooltipTitle: "", onlyMenu: true }
        ];
        const f = make(0);
        const inventory = table.map(properties => app(properties));
        f.strip.items = inventory;
        verify(waitForRendering(f.host));
        compare(f.frame.width, 232);
        for (let i = 0; i < table.length; ++i) {
            const cell = f.strip.cellAt(i);
            const text = table[i].tooltipTitle || table[i].title;
            compare(cell.Accessible.name, text);
            compare(cell.tooltip.text, text);
            compare(cell.trayItem, inventory[i]);
            compare(cell.mapToItem(f.strip, 16, 16).x, 212 - i * 32);
        }
    }
    function test_keyboard_activation_once_per_key_and_menu_keys_never_activate() {
        const f = make(1);
        f.items[0].menu = entry({ children: [entry()] });
        f.strip.reset();
        keyClick(Qt.Key_Return);
        compare(f.items[0].activations, 1);
        compare(accepted.count, 1);
        keyClick(Qt.Key_Space);
        compare(f.items[0].activations, 2);
        compare(accepted.count, 2);
        keyClick(Qt.Key_Menu);
        verify(f.strip.menuOpen);
        compare(accepted.count, 2);
        keyClick(Qt.Key_Escape);
        verify(!f.strip.menuOpen);
        verify(f.strip.cellAt(0).activeFocus);
        keyClick(Qt.Key_F10, Qt.ShiftModifier);
        verify(f.strip.menuOpen);
        compare(accepted.count, 2);
        keyClick(Qt.Key_Escape);
        f.items[0].onlyMenu = true;
        keyClick(Qt.Key_Return);
        verify(f.strip.menuOpen);
        compare(accepted.count, 2);
        compare(f.items[0].activations, 2);
        f.strip.closed();
    }
    function test_tile_motion_optout_and_live_palette_are_immediate() {
        const f = make(1);
        const cell = f.strip.cellAt(0);
        f.strip.animationsEnabled = true;
        mouseMove(cell, 16, 16);
        wait(20);
        f.strip.animationsEnabled = false;
        compare(cell.tile.faceTop, Qt.tint(PopupStyle.osdSolid, PopupStyle.translucent(Style.osdCmdFill, 0.06)));
        const original = PopupStyle.palette;
        try {
            PopupStyle.palette = Object.assign({}, original, { surface: Object.assign({}, original.surface, { color: "#665544" }) });
            compare(cell.tile.faceTop, Qt.tint(PopupStyle.osdSolid, PopupStyle.translucent(Style.osdCmdFill, 0.06)));
        } finally {
            PopupStyle.palette = original;
        }
        mousePress(cell, 16, 16);
        compare(findChild(cell, "trayTileShadow").opacity, 0);
        mouseRelease(cell, 16, 16);
    }
}

import QtQuick
import QtTest
import ".."
import "../components/PanelStyle.js" as Style

TestCase {
    id: testCase
    name: "Controls"
    visible: true
    when: windowShown
    width: 400
    height: 400
    Component {
        id: buttonComponent
        ControlsButton {
            centerPitch: 38
        }
    }
    Component {
        id: menuComponent
        LegacyControlsMenu {
            connectivityEnabled: false
        }
    }
    SignalSpy {
        id: dndSpy
        signalName: "dndToggleRequested"
    }
    SignalSpy {
        id: idleSpy
        signalName: "idleToggleRequested"
    }
    function test_confirmed_rows_and_fake_clicks() {
        const menu = createTemporaryObject(menuComponent, testCase);
        const dnd = findChild(menu, "dndToggle");
        const idle = findChild(menu, "idleToggle");
        dndSpy.target = menu;
        idleSpy.target = menu;
        dndSpy.clear();
        idleSpy.clear();
        verify(!dnd.enabled && !idle.enabled);
        compare(dnd.statusText, "Unknown");
        menu.dndEnabled = false;
        menu.inhibited = true;
        verify(!dnd.inverted && idle.inverted);
        mouseClick(dnd);
        mouseClick(idle);
        compare(dndSpy.count, 1);
        compare(idleSpy.count, 1);
        compare(menu.dndEnabled, false);
        compare(menu.inhibited, true);
        menu.dndBusy = true;
        compare(dnd.statusText, "Off");
        verify(dnd.enabled && idle.enabled);
        mouseClick(dnd);
        compare(dndSpy.count, 2);
        menu.dndBusy = false;
        dnd.forceActiveFocus();
        keyClick(Qt.Key_Space);
        compare(dndSpy.count, 3);
        menu.dndError = "Action failed";
        verify(findChild(menu, "dndError").text.indexOf("Action failed") !== -1);
        menu.idleError = "Read failed";
        verify(findChild(menu, "idleError").visible);
        menu.inhibited = null;
        verify(!idle.enabled && !idle.inverted);
    }
    function test_indicator_and_fixed_bounds() {
        const button = createTemporaryObject(buttonComponent, testCase);
        const menu = createTemporaryObject(menuComponent, testCase);
        const tile = findChild(menu, "dndToggle");
        const height = menu.implicitHeight;
        for (const dnd of [true, false, null]) {
            for (const idle of [true, false, null]) {
                button.dndEnabled = menu.dndEnabled = dnd;
                button.inhibited = menu.inhibited = idle;
                compare(button.modesActive, dnd === true || idle === true);
                compare(findChild(button, "activeIndicator"), null);
                compare(findChild(menu, "activeIndicator"), null);
                compare(button.width, 38);
                compare(button.height, 28);
                compare(menu.implicitHeight, height);
                compare(tile.width, (menu.width - 8) / 2);
                compare(tile.height, tile.contentItem.implicitHeight + 2 * Style.compactSpacing);
                verify(button.hint.indexOf("Do not disturb") !== -1);
                verify(button.hint.indexOf("Keep awake") !== -1);
            }
        }
    }
    function test_live_symbol_drives_bar_and_header_without_geometry_or_actions() {
        const button = createTemporaryObject(buttonComponent, testCase);
        const menu = button.menuComponent.createObject(testCase, {
            connectivityEnabled: false
        });
        verify(menu);
        const slot = findChild(menu, "headerIconSlot");
        const header = findChild(slot, "harmonySymbolIcon");
        const bar = findChild(button, "harmonySymbolIcon");
        compare(findChild(slot, "glyphText"), null);
        compare(findChild(button, "glyphText"), null);
        dndSpy.target = menu;
        idleSpy.target = menu;
        dndSpy.clear();
        idleSpy.clear();
        const height = menu.implicitHeight;
        const bounds = button.layoutBounds;
        for (const symbol of ["mochiy", "dela", "mochiy"]) {
            button.harmonySymbol = symbol;
            compare(header.symbol, symbol);
            compare(bar.symbol, symbol);
            compare(header.outline, bar.outline);
            compare(button.width, 38);
            compare(button.height, 28);
            compare(button.layoutBounds, bounds);
            compare(menu.implicitHeight, height);
            compare(bar.inkBounds.height, 14);
            fuzzyCompare(bar.inkBounds.width, symbol === "dela" ? 17.8569536424 : 13.4792773645, 0.0001);
            compare(bar.mapToItem(button, bar.width / 2, bar.height / 2), Qt.point(19, 14));
            verify(bar.inkBounds.width <= 23);
            for (const icon of [header, bar]) {
                Qt.callLater(() => icon.Window.window.update());
                verify(waitForRendering(icon));
                verify(icon.curveRendererActive);
                verify(icon.inkBounds.x >= -0.001 && icon.inkBounds.y >= -0.001);
                verify(icon.inkBounds.x + icon.inkBounds.width <= icon.width + 0.001);
                verify(icon.inkBounds.y + icon.inkBounds.height <= icon.height + 0.001);
            }
            compare(dndSpy.count, 0);
            compare(idleSpy.count, 0);
        }
        compare(slot.width, 48);
        compare(slot.height, 48);
        menu.destroy();
    }
    function test_compact_geometry_data() {
        return [
            {
                tag: "unknown",
                value: null,
                busy: false
            },
            {
                tag: "off",
                value: false,
                busy: false
            },
            {
                tag: "on",
                value: true,
                busy: false
            },
            {
                tag: "changing-off",
                value: false,
                busy: true
            },
            {
                tag: "changing-on",
                value: true,
                busy: true
            }
        ];
    }
    function test_compact_geometry(data) {
        const menu = createTemporaryObject(menuComponent, testCase, {
            width: 304,
            dndEnabled: data.value,
            inhibited: data.value,
            dndBusy: data.busy,
            idleBusy: data.busy,
            animationsEnabled: false
        });
        wait(0);
        for (const name of ["dndToggle", "idleToggle"]) {
            const row = findChild(menu, name);
            const label = findChild(row, "toggleLabel");
            const status = findChild(row, "toggleStateWord");
            const icon = findChild(row, "toggleIcon");
            compare(row.width, 148);
            compare(row.height, row.contentItem.implicitHeight + 2 * Style.compactSpacing);
            verify(label.width >= label.implicitWidth, "Label fits: " + name);
            compare(status.text, data.value === null ? "Unknown" : data.value ? "On" : "Off");
            verify(status.y >= Math.max(icon.height, label.height) + Style.smallSpacing);
            verify(label.x >= icon.x + icon.width + 8);
            verify(label.x + label.width <= row.contentItem.width);
            for (const item of [icon, label]) {
                verify(item.y >= 0);
                verify(item.y + item.height <= row.contentItem.height);
            }
            compare(row.Accessible.checked, data.value === true);
            verify(row.Accessible.checkable);
            compare(row.enabled, data.value !== null);
            compare(row.foregroundColor.toString(), data.value === true ? "#1c1917" : "#d1d4d1");
        }
        const dnd = findChild(menu, "dndToggle");
        const idle = findChild(menu, "idleToggle");
        compare(dnd.y, idle.y);
        compare(idle.x, dnd.x + dnd.width + 8);
        verify(menu.implicitHeight < 160);
    }
    function test_tray_separator_spacing_and_empty_collapse() {
        const menu = createTemporaryObject(menuComponent, testCase);
        const separator = findChild(menu, "controlsTraySeparator");
        const tray = findChild(menu, "controlsTrayGrid");
        const idle = findChild(menu, "idleToggle");
        wait(0);
        const emptyHeight = menu.implicitHeight;
        verify(!separator.visible && !tray.visible);
        menu.trayItems = [
            {
                id: "fixture",
                title: "Fixture",
                icon: "",
                status: 0
            }
        ];
        tryCompare(separator, "visible", true);
        waitForRendering(menu);
        compare(separator.height, 1);
        compare(separator.x, 12);
        compare(separator.width, menu.width - 24);
        compare(separator.y - idle.mapToItem(menu.contentItem, 0, idle.height).y, 12);
        compare(tray.y - separator.y - separator.height, 12);
        compare(menu.implicitHeight, emptyHeight + 25 + tray.height);
        menu.trayItems = [];
        tryCompare(separator, "visible", false);
        tryCompare(menu, "implicitHeight", emptyHeight);
        verify(!tray.visible);
    }
    function test_keyboard_and_disabled_actions() {
        const menu = createTemporaryObject(menuComponent, testCase, {
            dndEnabled: false,
            inhibited: true
        });
        const dnd = findChild(menu, "dndToggle");
        const idle = findChild(menu, "idleToggle");
        dndSpy.target = menu;
        idleSpy.target = menu;
        dndSpy.clear();
        idleSpy.clear();
        dnd.forceActiveFocus(Qt.TabFocusReason);
        verify(dnd.visualFocus);
        keyClick(Qt.Key_Space);
        compare(dndSpy.count, 1);
        keyClick(Qt.Key_Tab);
        verify(idle.activeFocus);
        verify(idle.visualFocus);
        keyClick(Qt.Key_Space);
        compare(idleSpy.count, 1);
        menu.idleBusy = true;
        mouseClick(idle);
        compare(idleSpy.count, 2);
        compare(idle.inverted, true);
        menu.idleBusy = false;
        menu.inhibited = null;
        mouseClick(idle);
        compare(idleSpy.count, 2);
    }
    function test_readback_preserves_confirmed_state_without_actions() {
        const menu = createTemporaryObject(menuComponent, testCase, {
            dndEnabled: false,
            animationsEnabled: false
        });
        const row = findChild(menu, "dndToggle");
        menu.forceActiveFocus();
        dndSpy.target = menu;
        dndSpy.clear();
        for (const value of [false, true, false, true]) {
            menu.dndEnabled = value;
            compare(row.statusText, value ? "On" : "Off");
            verify(row.enabled);
            compare(dndSpy.count, 0);
            compare(row.inverted, value);
            compare(dndSpy.count, 0);
        }
    }
}

import QtQuick
import QtTest
import ".."
import "../components"
import "../components/PopupPalette.js" as Palette
import "../components/PanelStyle.js" as Style

TestCase {
    id: testCase
    name: "ControlsPanel"
    visible: true
    when: windowShown
    width: 420
    height: 420
    Component {
        id: tileFactory
        ConnectivityTile {
            width: 148
            height: 48
            text: "Bluetooth"
            modeEnabled: false
            cornerRadius: 4
        }
    }
    Component {
        id: menuFactory
        LegacyControlsMenu {
            animationsEnabled: false
        }
    }
    SignalSpy {
        id: toggleSpy
        signalName: "toggleRequested"
    }
    SignalSpy {
        id: detailsSpy
        signalName: "detailsRequested"
    }
    function cleanup() {
        PopupStyle.palette = Palette.defaults();
        mouseMove(testCase, 410, 410);
    }
    function equalPaint(tile) {
        compare(tile.mainButton.stateAmount, tile.detailsButton.stateAmount);
        compare(tile.mainButton.foregroundColor, tile.detailsButton.foregroundColor);
        compare(tile.mainButton.baseFill, tile.detailsButton.baseFill);
        verify(waitForPolish(tile));
        const image = grabImage(tile);
        // Empty pixels above artwork, on both sides of the shared seam.
        compare(image.pixel(8, 8), image.pixel(tile.width - 8, 8));
        compare(image.pixel(tile.mainButton.width - 2, 2), image.pixel(tile.mainButton.width + 2, 2));
    }
    function test_shared_readback_transition_palette_and_optout() {
        const tile = createTemporaryObject(tileFactory, testCase);
        verify(waitForRendering(tile));
        wait(0);
        equalPaint(tile);
        tile.modeEnabled = true;
        compare(tile.mainButton.stateAmount, 1);
        equalPaint(tile);
        const palette = Palette.defaults();
        palette.button.normal = "#24445c";
        palette.button.hover = "#42647c";
        PopupStyle.palette = palette;
        equalPaint(tile);
        tile.animationsEnabled = false;
        compare(tile.mainButton.stateAmount, 1);
        equalPaint(tile);
        tile.modeEnabled = false;
        compare(tile.mainButton.stateAmount, 0);
        equalPaint(tile);
    }
    function test_unknown_busy_navigation_and_independent_feedback() {
        const tile = createTemporaryObject(tileFactory, testCase, {
            animationsEnabled: false
        });
        toggleSpy.target = tile;
        detailsSpy.target = tile;
        toggleSpy.clear();
        detailsSpy.clear();
        for (const value of [null, false, true]) {
            tile.modeEnabled = value;
            tile.busy = true;
            verify(!tile.mainButton.enabled);
            verify(tile.detailsButton.enabled);
            verify(!tile.detailsButton.Accessible.checkable);
            compare(tile.detailsButton.Accessible.checked, false);
            equalPaint(tile);
            mouseClick(tile.detailsButton);
            compare(toggleSpy.count, 0);
            compare(tile.modeEnabled, value);
            mouseMove(testCase, 410, 410);
            tile.forceActiveFocus(Qt.MouseFocusReason);
        }
        compare(detailsSpy.count, 3);
        tile.detailsButton.forceActiveFocus(Qt.TabFocusReason);
        verify(tile.detailsButton.visualFocus);
        const mainBefore = grabImage(tile.mainButton);
        keyClick(Qt.Key_Space);
        compare(detailsSpy.count, 4);
        compare(toggleSpy.count, 0);
        verify(waitForRendering(tile));
        verify(mainBefore.equals(grabImage(tile.mainButton)));
        tile.forceActiveFocus(Qt.MouseFocusReason);
        mouseMove(tile.detailsButton, 20, 24);
        tryCompare(tile.detailsButton, "hovered", true);
        tryCompare(tile.detailsButton.pointerMotion, "hoverAmount", 1);
        verify(!tile.detailsButton.visualFocus);
        verify(waitForRendering(tile));
        const image = grabImage(tile);
        verify(image.pixel(8, 8) !== image.pixel(tile.width - 8, 8));
        tile.modeEnabled = false;
        tile.busy = false;
        mouseClick(tile.mainButton);
        compare(toggleSpy.count, 1);
        compare(tile.modeEnabled, false);
        compare(detailsSpy.count, 4);
    }
    function test_grid_labels_header_and_corner_rollback() {
        const menu = createTemporaryObject(menuFactory, testCase);
        const title = findChild(menu, "controlsTitle");
        compare(title.titleLabel.font.pixelSize, 18);
        compare(title.titleLabel.font.family, menu.font.family);
        compare(title.iconSize, 40);
        compare(menu.popupRadius, 8);
        for (const width of [304, 328]) {
            menu.width = width;
            wait(0);
            for (const name of ["bluetoothTile", "vpnTile", "dndToggle", "idleToggle"]) {
                const tile = findChild(menu, name);
                const main = tile.mainButton || tile;
                const label = findChild(main, "toggleLabel");
                compare(tile.width, (width - 8) / 2);
                compare(tile.height, tile.mainButton ? 48 : tile.contentItem.implicitHeight + 2 * Style.compactSpacing);
                verify(label.width >= label.implicitWidth, name + ": " + label.width + " < " + label.implicitWidth);
                compare(main.cornerRadius, 4);
                if (tile.detailsButton) {
                    compare(tile.detailsButton.width, 40);
                    compare(tile.detailsButton.x, main.width);
                }
            }
            verify(title.titleLabel.mapToItem(menu, title.titleLabel.width, 0).x <= width);
        }
        menu.cornerScale = 0;
        compare(menu.popupRadius, 0);
        compare(findChild(menu, "bluetoothTile").mainButton.cornerRadius, 0);
        compare(findChild(menu, "bluetoothTile").detailsButton.cornerRadius, 0);
        compare(findChild(menu, "idleToggle").cornerRadius, 0);
    }
    function test_symbol_header_paints_open_counter_and_recolors() {
        const menu = createTemporaryObject(menuFactory, testCase);
        const title = findChild(menu, "controlsTitle");
        const icon = title.loadedIcon;
        verify(waitForRendering(icon));
        compare(icon.implicitWidth, 40);
        compare(icon.implicitHeight, 40);
        const slot = findChild(menu, "headerIconSlot");
        const start = icon.mapToItem(slot, 0, 0);
        const end = icon.mapToItem(slot, 40, 40);
        compare(end.x - start.x, 40);
        compare(end.y - start.y, 40);
        const inkStart = icon.mapToItem(slot, icon.headerOpticalBounds.x, icon.headerOpticalBounds.y);
        const inkEnd = icon.mapToItem(slot, icon.headerOpticalBounds.x + icon.headerOpticalBounds.width, icon.headerOpticalBounds.y + icon.headerOpticalBounds.height);
        fuzzyCompare(inkStart.x, 0, 0.01);
        verify(inkStart.y >= 0 && inkEnd.x <= slot.width && inkEnd.y <= slot.height);
        for (const symbol of ["mochiy", "dela", "mochiy"]) {
            menu.harmonySymbol = symbol;
            for (const color of ["#ff0000", "#0000ff", "#1c1917"]) {
                icon.color = color;
                verify(waitForPolish(menu));
                verify(waitForRendering(icon));
                const image = grabImage(slot);
                const stem = icon.mapToItem(slot, icon.inkBounds.x + 28 * icon.inkScale, icon.inkBounds.y + 60 * icon.inkScale);
                const counter = icon.mapToItem(slot, icon.inkBounds.x + (symbol === "dela" ? 97 : 73) * icon.inkScale, icon.inkBounds.y + 50 * icon.inkScale);
                compare(image.pixel(Math.round(stem.x), Math.round(stem.y)), color);
                verify(image.pixel(Math.round(counter.x), Math.round(counter.y)) !== color);
                for (let x = 0; x < image.width; ++x) {
                    verify(image.pixel(x, 0) !== color);
                    verify(image.pixel(x, image.height - 1) !== color);
                }
            }
        }
    }
}

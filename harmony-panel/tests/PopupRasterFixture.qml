import QtQuick
import QtTest
// Registered by the isolated Python QQuickWindow raster runner.
// qmllint disable import missing-type unqualified unused-imports
import Raster
import "."
import "components"

TestCase {
    id: tests
    name: "PopupRaster"
    when: true

    Component {
        id: menuComponent
        Rectangle {
            id: menu
            implicitHeight: 120
            color: "white"
            property Item popupHost
            property int actions: 0
            readonly property alias dropdown: dropdown
            readonly property alias label: label
            function closeDropdown() {
                dropdown.close();
            }
            TextEdit {
                id: label
                text: "Raster text"
            }
            Item {
                id: trigger
                y: 110
                width: 160
                height: 20
            }
            FloatingDropdown {
                id: dropdown
                trigger: trigger
                host: menu.popupHost
                implicitHeight: 100
                contentItem: Rectangle {
                    objectName: "dropdownMarker"
                    color: "white"
                    MouseArea {
                        anchors.fill: parent
                        onClicked: menu.actions++
                    }
                }
            }
        }
    }
    FakePanelWindow {
        id: bar
        implicitWidth: 1000
        implicitHeight: 36
    }
    PanelPopover {
        id: popup
        panelWindow: bar
        placement: "top"
        contentComponent: menuComponent
        childPopup: child
    }
    ConnectivityPopover {
        id: child
        parentPopup: popup
    }

    function cleanup() {
        popup.cancelMapping();
        child.cancelMapping();
        popup.placement = "top";
    }
    function cleanupTestCase() {
        console.info("POPUP_RASTER_RESULTS", qtest_results.passCount, qtest_results.failCount, qtest_results.skipCount);
    }
    function alphaAtMenu(host) {
        const frame = host.mask.item;
        return PixelProbe.alpha(host, Math.round(frame.x + frame.width / 2), Math.round(frame.y + frame.height / 2));
    }
    function checkRaster(host, open) {
        open();
        tryCompare(host, "presentationOpacity", 1);
        wait(30);
        const full = alphaAtMenu(host);
        verify(full > 240, "Opaque menu raster: " + full);
        host.presentationOpacity = 0.5;
        wait(30);
        const half = alphaAtMenu(host);
        verify(half > 100 && half < 220, "Half-opacity menu raster: " + half);
        host.presentationOpacity = 0;
        wait(30);
        compare(alphaAtMenu(host), 0);
        console.info("POPUP_RASTER_ALPHA", host === popup ? "root" : "child", full, half, alphaAtMenu(host));
    }
    function test_root_raster_tracks_opacity() {
        checkRaster(popup, () => popup.open());
    }
    function test_child_raster_tracks_opacity() {
        checkRaster(child, () => child.open(menuComponent, null));
    }
    function test_paint_translation_data() {
        return [
            {
                tag: "root-top",
                child: false,
                placement: "top",
                offset: -2
            },
            {
                tag: "root-bottom",
                child: false,
                placement: "bottom",
                offset: 2
            },
            {
                tag: "child-top",
                child: true,
                placement: "top",
                offset: -2
            },
            {
                tag: "child-bottom",
                child: true,
                placement: "bottom",
                offset: 2
            }
        ];
    }
    function test_paint_translation(data) {
        popup.placement = data.placement;
        const host = data.child ? child : popup;
        if (data.child)
            child.open(menuComponent, null);
        else
            popup.open();
        tryCompare(host, "presentationOpacity", 1);
        wait(30);
        function checkEdge(item) {
            // The 1px outer edge is lower-alpha than the material. Sample
            // from its first interior row, keeping the exact travel assertion.
            const point = item.mapToItem(host.contentItem, item.width / 2, 1);
            host.presentationOpacity = 0.5;
            wait(30);
            compare(item.mapToItem(host.contentItem, item.width / 2, 1), point);
            let edge = null;
            for (let dy = -6; dy <= 6; dy++) {
                if (PixelProbe.alpha(host, Math.round(point.x), Math.round(point.y) + dy) > 120) {
                    edge = dy;
                    break;
                }
            }
            console.info("POPUP_RASTER_OFFSET", data.tag, item === host.mask.item ? "frame" : "overlay", edge, data.offset);
            compare(edge, data.offset, "Paint edge moves while source coordinates stay fixed");
            host.presentationOpacity = 1;
            wait(30);
        }
        // Probe the enclosing painted material, not the inset menu content:
        // that content's edge is already covered by the frame's own fill.
        checkEdge(host.mask.item);
        // A bottom popup's flipped dropdown overlaps the frame. Remove the
        // fixture's underlying fill so the overlay edge has an isolated raster.
        // Copy the value; QML value-type references otherwise follow the write
        // to transparent and leave later data rows with no enclosing material.
        const color = host.mask.item.color;
        const frameColor = Qt.rgba(color.r, color.g, color.b, color.a);
        host.mask.item.color = "transparent";
        host.menu.color = "transparent";
        host.menu.dropdown.open();
        wait(150);
        const placement = host.menu.dropdown.triggerPosition;
        checkEdge(host.menu.dropdown.background);
        compare(host.menu.dropdown.triggerPosition, placement);
        host.mask.item.color = frameColor;
        host.menu.color = "white";
    }
    function checkAnimatedRaster(host, open) {
        open();
        compare(host.presentationOpacity, 0);
        compare(alphaAtMenu(host), 0);
        let opening = [];
        for (let i = 0; i < 100; i++) {
            wait(15);
            opening.push(alphaAtMenu(host));
            if (host.presentationOpacity === 1)
                break;
        }
        verify(opening.some(value => value > 0 && value < 240), "Intermediate opening pixels: " + opening);
        compare(opening[opening.length - 1], 255);
        const geometry = [host.width, host.height, host.mask.item.x, host.mask.item.y];
        open();
        compare(host.presentationOpacity, 0);
        compare(alphaAtMenu(host), 0);
        let replacement = [];
        for (let i = 0; i < 100; i++) {
            wait(15);
            replacement.push(alphaAtMenu(host));
            if (host.presentationOpacity === 1)
                break;
        }
        verify(replacement.some(value => value > 0 && value < 240), "Intermediate replacement pixels: " + replacement);
        compare(replacement[replacement.length - 1], 255);
        compare([host.width, host.height, host.mask.item.x, host.mask.item.y], geometry);
        host.close(false);
        verify(!host.opened && host.visible);
        let closing = [];
        while (host.visible && closing.length < 150) {
            closing.push(alphaAtMenu(host));
            wait(10);
        }
        verify(closing.some(value => value > 0 && value < 240), "Intermediate closing pixels: " + closing);
        verify(!host.visible);
        console.info("POPUP_RASTER_ANIMATED", host === popup ? "root" : "child", JSON.stringify(opening), JSON.stringify(closing));
    }
    function test_root_open_close_raster() {
        checkAnimatedRaster(popup, () => popup.open());
    }
    function test_child_open_close_raster() {
        checkAnimatedRaster(child, () => child.open(menuComponent, null));
    }
    function checkOverlayRaster(host, surface) {
        const point = surface.mapToItem(host.contentItem, surface.width / 2, surface.height / 2);
        const alpha = () => PixelProbe.alpha(host, Math.round(point.x), Math.round(point.y));
        const full = alpha();
        verify(full > 0);
        host.presentationOpacity = 0.5;
        wait(30);
        const half = alpha();
        verify(half > 0 && half < full, "Overlay alpha decreases: " + full + ", " + half);
        host.presentationOpacity = 0;
        wait(30);
        compare(alpha(), 0);
        host.presentationOpacity = 1;
        wait(30);
    }
    function test_dropdown_and_text_context_overlay_raster() {
        popup.open();
        tryCompare(popup, "presentationOpacity", 1);
        popup.menu.dropdown.open();
        wait(150);
        checkOverlayRaster(popup, popup.menu.dropdown.background);
        popup.menu.dropdown.close();
        popup.mask.item.openTextContextMenu(popup.menu.label, Qt.point(0, 200));
        wait(30);
        checkOverlayRaster(popup, popup.mask.item.textMenuSurface);
    }
    function test_parent_overlay_press_closes_child_and_delivers_action() {
        popup.open();
        tryCompare(popup, "presentationOpacity", 1);
        popup.menu.dropdown.open();
        child.open(menuComponent, null);
        tryCompare(child, "presentationOpacity", 1);
        const target = popup.menu.dropdown.contentItem;
        const before = popup.menu.actions;
        mouseClick(target, target.width / 2, target.height / 2);
        compare(popup.menu.actions, before + 1);
        verify(!child.opened);
        verify(popup.opened);
    }
}

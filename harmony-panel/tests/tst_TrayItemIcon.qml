pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".."
import "../components/PanelStyle.js" as Style

TestCase {
    id: testCase
    name: "TrayItemIcon"
    visible: true
    when: windowShown
    width: 64
    height: 64

    Component {
        id: iconComponent
        TrayItemIcon {}
    }

    function icon(properties) {
        const item = createTemporaryObject(iconComponent, testCase, properties || {});
        verify(item !== null);
        return item;
    }

    function artwork(item) {
        // The existing tray fixture inspects the Image through this same child.
        const image = item.children[0];
        verify(image !== null);
        verify(isFinite(image.paintedWidth) && isFinite(image.paintedHeight));
        return image;
    }

    function nonSquareSource() {
        return "data:image/svg+xml," + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="6"><rect width="24" height="6" fill="white"/></svg>');
    }

    function test_art_box_token_is_the_bars_glyph_box() {
        compare(Style.trayArtSize, 16);
    }

    function test_image_source_size_is_the_logical_size() {
        const item = icon({
            width: 16,
            height: 16
        });
        const image = artwork(item);
        compare(image.sourceSize.width, 16);
        compare(image.sourceSize.height, 16);
        item.width = 20;
        item.height = 12;
        compare(image.sourceSize.width, 20);
        compare(image.sourceSize.height, 12);

        const request = new XMLHttpRequest();
        request.open("GET", Qt.resolvedUrl("../TrayItemIcon.qml"), false);
        request.send();
        verify(request.responseText.length > 0, "TrayItemIcon source must be readable");
        verify(request.responseText.indexOf("Screen.devicePixelRatio") === -1);
    }

    function test_image_quality_flags() {
        const image = artwork(icon());
        compare(image.fillMode, Image.PreserveAspectFit);
        compare(image.smooth, true);
        compare(image.mipmap, true);
    }

    function test_non_square_source_keeps_aspect_in_the_art_box() {
        const item = icon({
            width: 16,
            height: 16,
            source: nonSquareSource()
        });
        const image = artwork(item);
        tryCompare(image, "status", Image.Ready);
        verify(!item.fallback);
        verify(image.visible);
        verify(isFinite(image.paintedWidth) && isFinite(image.paintedHeight));
        compare(image.paintedWidth, 16);
        compare(image.paintedHeight, 4);
        compare(item.width, 16);
        compare(item.height, 16);
    }

    function test_implicit_size_stays_twelve_for_menu_icons() {
        const item = icon();
        compare(item.implicitWidth, 12);
        compare(item.implicitHeight, 12);
        compare(item.width, 12);
        compare(item.height, 12);
        compare(item.layoutBounds, Qt.rect(0, 0, 12, 12));
    }

    function test_missing_source_is_a_readable_fallback_state() {
        const item = icon();
        const image = artwork(item);
        const fallback = item.children[1];
        verify(item.fallback);
        compare(image.status, Image.Null);
        verify(!image.visible);
        verify(fallback.visible);
        compare(fallback.width, 12);
        compare(fallback.height, 12);
        verify(fallback.color.a > 0);

        item.source = nonSquareSource();
        tryCompare(item, "fallback", false);
        verify(!fallback.visible);
        item.source = "";
        tryCompare(item, "fallback", true);
        verify(!image.visible);
        verify(fallback.visible);
        compare(item.width, 12);
        compare(item.height, 12);
    }
}

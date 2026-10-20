import QtQuick
import QtTest
import ".." as Panel
import "../components/PanelStyle.js" as Style

TestCase {
    id: tests
    name: "NotificationBackdrop"
    when: windowShown
    visible: true
    width: 400
    height: 360
    Rectangle {
        anchors.fill: parent
        color: "white"
        z: -1
    }
    Component {
        id: factory
        Panel.NotificationHistoryBackdrop {
            width: 320
            height: 280
            tint: Qt.rgba(0.1, 0.1, 0.1, Style.notificationHistoryBackdropOpacity)
        }
    }
    function imageFor(backdrop) {
        verify(waitForRendering(backdrop));
        return grabImage(backdrop);
    }
    function alpha(image, backdrop, x, y) {
        // Infer coverage over white, not the opaque test framebuffer's alpha.
        return (1 - image.red(Math.floor(x * image.width / backdrop.width), Math.floor(y * image.height / backdrop.height)) / 255) / (1 - backdrop.tint.r);
    }
    function test_edges_and_corners_keep_uniform_tint_without_fade_or_rounding() {
        const backdrop = createTemporaryObject(factory, tests);
        const image = imageFor(backdrop);
        compare(backdrop.radius, 0);
        fuzzyCompare(backdrop.tint.a, Style.notificationHistoryBackdropOpacity, 0.001);
        for (const point of [[0, 0], [319, 0], [0, 279], [319, 279], [0, 140], [160, 0], [319, 140], [160, 279], [160, 140]])
            fuzzyCompare(alpha(image, backdrop, point[0], point[1]), 0.8, 0.02);
    }
    function test_small_geometry_keeps_tint_and_never_becomes_interactive() {
        const backdrop = createTemporaryObject(factory, tests, {
            width: 40,
            height: 30
        });
        const image = imageFor(backdrop);
        fuzzyCompare(alpha(image, backdrop, 39, 15), 0.8, 0.02);
        verify(!backdrop.enabled);
        verify(!backdrop.activeFocusOnTab);
    }
    function test_palette_change_updates_tint() {
        const backdrop = createTemporaryObject(factory, tests);
        imageFor(backdrop);
        backdrop.tint = Qt.rgba(0.1, 0.1, 0.1, 0.6);
        const image = imageFor(backdrop);
        fuzzyCompare(alpha(image, backdrop, 319, 140), 0.6, 0.02);
    }
}

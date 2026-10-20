import QtQuick
import QtTest
import ".." as Panel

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
            fadeLeft: 80
            fadeTop: 28
            fadeBottom: 48
            tint: Qt.rgba(0.1, 0.1, 0.1, 0.43)
        }
    }
    function imageFor(backdrop) {
        tryCompare(backdrop, "available", true);
        backdrop.requestPaint();
        verify(waitForRendering(backdrop));
        return grabImage(backdrop);
    }
    function alpha(image, backdrop, x, y) {
        // The test window is opaque. Infer coverage from the known tint over
        // white rather than asserting on its always-opaque framebuffer alpha.
        return (1 - image.red(Math.floor(x * image.width / backdrop.width), Math.floor(y * image.height / backdrop.height)) / 255) / (1 - backdrop.tint.r);
    }
    function test_three_edges_fade_but_right_edge_keeps_full_tint() {
        const backdrop = createTemporaryObject(factory, tests);
        const image = imageFor(backdrop);
        fuzzyCompare(alpha(image, backdrop, 319, 140), 0.43, 0.02);
        verify(alpha(image, backdrop, 1, 140) < 0.03);
        verify(alpha(image, backdrop, 200, 1) < 0.04);
        verify(alpha(image, backdrop, 200, 279) < 0.03);
        verify(alpha(image, backdrop, 20, 140) < alpha(image, backdrop, 60, 140));
    }
    function test_left_corners_have_rounded_contours_not_crossed_linear_fades() {
        const backdrop = createTemporaryObject(factory, tests);
        const image = imageFor(backdrop);
        verify(alpha(image, backdrop, 20, 7) < 0.01);
        verify(alpha(image, backdrop, 20, 268) < 0.01);
        verify(alpha(image, backdrop, 81, 7) > 0.07);
        verify(alpha(image, backdrop, 20, 29) > 0.07);
        verify(alpha(image, backdrop, 81, 268) > 0.07);
        verify(alpha(image, backdrop, 20, 230) > 0.07);
    }
    function test_small_geometry_keeps_tint_and_never_becomes_interactive() {
        const backdrop = createTemporaryObject(factory, tests, {
            width: 40,
            height: 30
        });
        const image = imageFor(backdrop);
        verify(alpha(image, backdrop, 39, 15) > 0.3);
        verify(!backdrop.enabled);
        verify(!backdrop.activeFocusOnTab);
    }
    function test_palette_change_repaints_cached_tint() {
        const backdrop = createTemporaryObject(factory, tests);
        imageFor(backdrop);
        backdrop.tint = Qt.rgba(0.1, 0.1, 0.1, 0.2);
        const image = imageFor(backdrop);
        fuzzyCompare(alpha(image, backdrop, 319, 140), 0.2, 0.02);
    }
}

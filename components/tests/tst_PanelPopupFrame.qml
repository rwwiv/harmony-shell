import QtQuick
import QtQuick.Shapes
import QtTest
import ".." as Shared
import "../Squircle.js" as Squircle

TestCase {
    id: tests
    name: "PanelPopupFrame"
    when: windowShown
    width: 500
    height: 500
    visible: true
    Component {
        id: ordinary
        Shared.PanelPopupFrame {
            height: implicitHeight
            contentComponent: Item {
                implicitWidth: 40
                implicitHeight: 40
            }
        }
    }
    Component {
        id: osd
        Shared.PanelPopupFrame {
            height: implicitHeight
            contentComponent: Item {
                property string frameVariant: "osd"
                implicitWidth: 232
                implicitHeight: 40
            }
        }
    }
    function init() {
        failOnWarning(/.*/);
    }
    function test_default_keeps_width_padding_radius_material_and_shadow() {
        const frame = createTemporaryObject(ordinary, tests);
        verify(waitForRendering(frame));
        compare(frame.width, 360);
        compare(frame.height, 72);
        compare(frame.contentPadding, 16);
        compare(frame.radius, 8 * Shared.PopupStyle.cornerScale);
        compare(frame.color, Shared.PopupStyle.popupSurface);
        compare(frame.border.width, 1);
        verify(findChild(frame, "popupShadow") !== null);
        compare(findChild(frame, "osdFrameShape"), null);
        compare(frame.loadedContent.x, 0);
    }
    function test_osd_content_sized_squircle_paints_only_shape() {
        const frame = createTemporaryObject(osd, tests);
        verify(waitForRendering(frame));
        compare(frame.variant, "osd");
        compare(frame.width, 232);
        compare(frame.height, 40);
        compare(frame.loadedContent.width, 232);
        compare(frame.contentPadding, 0);
        compare(frame.radius, 0);
        compare(frame.color.a, 0);
        compare(frame.border.width, 0);
        compare(findChild(frame, "surfaceShadowLoader").item, null);
        const shape = findChild(frame, "osdFrameShape");
        compare(shape.preferredRendererType, Shape.CurveRenderer);
        const path = findChild(frame, "osdFramePath");
        compare(path.fillColor, Shared.PopupStyle.osdSurface);
        compare(path.strokeColor, Shared.PopupStyle.osdEdge);
        compare(path.strokeWidth, 1);
        compare(path.pathElements[0].path, Squircle.path(0.5, 0.5, 231, 39, 15.5));
        frame.menu.implicitHeight = 104;
        compare(path.pathElements[0].path, Squircle.path(0.5, 0.5, 231, 103, 15.5));
    }
}

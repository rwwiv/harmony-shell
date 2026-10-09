import QtQuick
import QtTest
import ".."

Item {
    id: fixture
    width: 900
    height: 700

    Window {
        id: renderWindow
        width: 900
        height: 700
        visible: true
        color: "transparent"
    }

    Component {
        id: surfaceComponent
        PickerSurface {}
    }

    TestCase {
        name: "PickerSurface"
        when: windowShown
        property var surface

        function init() {
            surface = createTemporaryObject(surfaceComponent, renderWindow.contentItem, {
                availableWidth: 1920,
                availableHeight: 1080,
                request: {
                    options: ["One", "Two"],
                    inputOnly: false,
                    prompt: "Search…",
                    width: 644,
                    minHeight: 350,
                    maxHeight: 350,
                    palette: {
                        base: "#1C1917",
                        text: "#888F94",
                        border: "#B4BDC3",
                        "selected-text": "#E0E0E0"
                    }
                }
            });
            verify(surface !== null);
            surface.width = Qt.binding(() => surface.implicitWidth);
            surface.height = Qt.binding(() => surface.implicitHeight);
        }

        function test_shadow_padding_preserves_card_width_and_single_frame() {
            compare(surface.card.width, 644);
            compare(surface.card.border.width, 1);
            compare(findChild(surface, "searchContainer").border.width, 0);
            compare(surface.width, 692);
            compare(surface.card.x, 24);
            compare(surface.card.y, 24);
            compare(surface.height, surface.card.height + 48);
            const shadow = findChild(surface, "panelShadow");
            compare(shadow.offset.x, 0);
            compare(shadow.offset.y, 0);
            verify(shadow.blur + Math.abs(shadow.offset.y) <= surface.shadowPadding);
            verify(shadow.color.a < 0.5);
            verify(surface.card.color.a > 0.5);
        }

        function test_darker_surface_preserves_muted_transparency_data() {
            return [
                {
                    tag: "default",
                    color: "#1c1917"
                },
                {
                    tag: "custom",
                    color: "#335577"
                }
            ];
        }

        function test_darker_surface_preserves_muted_transparency(data) {
            surface.request = Object.assign({}, surface.request, {
                palette: Object.assign({}, surface.request.palette, {
                    base: data.color
                })
            });
            const base = surface.card.baseColor;
            compare(base, Qt.color(data.color));
            fuzzyCompare(surface.card.color.r, base.r, 0.005);
            fuzzyCompare(surface.card.color.g, base.g, 0.005);
            fuzzyCompare(surface.card.color.b, base.b, 0.005);
            fuzzyCompare(surface.card.color.a, 0.75, 0.005);
            compare(surface.card.border.width, 1);
        }

        function test_small_screen_clamps_panel_including_shadow() {
            surface.availableWidth = 600;
            surface.availableHeight = 400;
            compare(surface.width, 568);
            compare(surface.height, 368);
            verify(surface.card.width > 0);
            verify(surface.card.height > 0);
        }

        function test_shadow_can_be_disabled_without_changing_card_dimensions() {
            const cardHeight = surface.card.height;
            surface.shadowEnabled = false;
            compare(surface.width, 644);
            compare(surface.card.width, 644);
            compare(surface.card.height, cardHeight);
            compare(surface.shadowPadding, 0);
            verify(!findChild(surface, "panelShadow").visible);
        }

        function test_rendered_margin_is_transparent_and_shadow_below_blur_cutoff() {
            if (GraphicsInfo.api === GraphicsInfo.Software)
                skip("Shadow rendering requires the shader backend");
            verify(waitForRendering(surface));
            const image = grabImage(surface);
            const shadowAlpha = image.alpha(surface.shadowPadding - 2, Math.floor(surface.height / 2));
            verify(shadowAlpha > 0 && shadowAlpha < 128, "shadow alpha=" + shadowAlpha);
            compare(image.alpha(0, 0), 0);
        }
    }
}

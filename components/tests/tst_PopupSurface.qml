import QtQuick
import QtTest
import ".." as Shared

Rectangle {
    id: fixture
    width: 240
    height: 180
    color: "#202020"

    Shared.PopupSurface {
        id: surface
        x: 24
        y: 24
        width: 192
        height: 132
        Rectangle {
            x: 40
            y: 40
            width: 20
            height: 20
            color: "#e0e0e0"
        }
    }

    TestCase {
        name: "PopupSurface"
        when: windowShown

        function cleanup() {
            Shared.PopupStyle.roundedCorners = true;
        }

        function test_container_roundtrip_preserves_interior_paint() {
            fixture.color = "#e0e0e0";
            Shared.PopupStyle.roundedCorners = false;
            verify(waitForRendering(fixture));
            const square = grabImage(fixture);
            Shared.PopupStyle.roundedCorners = true;
            compare(surface.radius, 8);
            verify(waitForRendering(fixture));
            const rounded = grabImage(fixture);
            verify(!Qt.colorEqual(square.pixel(24, 24), rounded.pixel(24, 24)));
            compare(square.pixel(120, 100), rounded.pixel(120, 100));
            compare(square.pixel(70, 70), rounded.pixel(70, 70));
            for (const image of [square, rounded]) {
                const background = image.pixel(2, 90);
                const shadow = image.pixel(22, 90);
                verify(shadow.r < background.r);
                verify(background.r - shadow.r < 0.10);
            }
        }

        function test_surface_keeps_ink_opaque_and_shadow_faint_data() {
            return [
                {
                    tag: "dark wallpaper",
                    background: "#202020"
                },
                {
                    tag: "light wallpaper",
                    background: "#e0e0e0"
                }
            ];
        }

        function test_surface_keeps_ink_opaque_and_shadow_faint(data) {
            Shared.PopupStyle.roundedCorners = false;
            fixture.color = data.background;
            verify(waitForRendering(fixture));
            const image = grabImage(fixture);
            const background = image.pixel(2, 90);
            const shadow = image.pixel(22, 90);
            // Outside the frame, the shadow can darken but cannot become a halo.
            verify(shadow.r < background.r);
            verify(background.r - shadow.r < 0.10);
            compare(image.pixel(12, 90), background);
            compare(image.pixel(70, 70), "#e0e0e0");
            compare(surface.opacity, 1);
            fuzzyCompare(surface.color.a, 0.96, 0.005);
            fuzzyCompare(surface.border.color.a, 0.10, 0.005);
            compare(surface.border.width, 1);
            compare(surface.radius, 0);
            // A square edge exists at the corner; no transparent rounded cutout.
            verify(!Qt.colorEqual(image.pixel(24, 24), background));
            // Interior stays wallpaper-dependent rather than becoming opaque.
            const interior = image.pixel(120, 100);
            verify(interior.r > 0.10 && interior.r < 0.50);
        }
    }
}

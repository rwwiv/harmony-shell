import QtQuick
import QtQuick.Shapes
import QtTest
import ".."

Item {
    width: 80
    height: 80
    Component {
        id: iconFixture
        Rectangle {
            width: 64
            height: 64
            color: "black"
            property real artworkSize: 18
            SessionIcon {
                anchors.centerIn: parent
                color: "white"
                scale: parent.artworkSize / 18
            }
        }
    }
    TestCase {
        name: "SessionIcon"
        when: windowShown
        function test_curve_rendering_at_native_and_header_sizes_data() {
            return [
                {
                    tag: "native",
                    size: 18
                },
                {
                    tag: "header",
                    size: 40
                }
            ];
        }
        function test_curve_rendering_at_native_and_header_sizes(data) {
            if (GraphicsInfo.api === GraphicsInfo.Software)
                skip("Curve renderer requires the shader backend");
            const item = createTemporaryObject(iconFixture, parent, {
                artworkSize: data.size
            });
            verify(item !== null);
            compare(findChild(item, "sessionArtwork").preferredRendererType, Shape.CurveRenderer);
            verify(waitForRendering(item));
            const image = grabImage(item);
            let solid = 0;
            let softened = 0;
            for (let y = 0; y < 64; y++) {
                for (let x = 0; x < 64; x++) {
                    const value = image.red(x, y);
                    if (value > 240)
                        solid++;
                    else if (value > 10 && value < 230)
                        softened++;
                }
            }
            verify(solid > 10, "power symbol must remain visible");
            verify(softened > 10, "curved edges must have antialiasing coverage");
            compare(image.red(0, 0), 0);
            compare(image.red(63, 63), 0);
        }
    }
}

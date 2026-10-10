import QtQuick
import QtTest
import ".." as Shared

Item {
    id: fixture

    width: 100
    height: 100

    Component {
        id: markComponent

        Shared.PopupWaitingMark {
            width: 16
            height: 16
            color: "white"
        }
    }

    TestCase {
        name: "PopupWaitingMark"
        when: windowShown

        function test_static_centred_dots_data() {
            return [
                {
                    tag: "caret",
                    size: 2.4,
                    gap: 2.4
                },
                {
                    tag: "capture",
                    size: 3.3,
                    gap: 3.3
                },
                {
                    tag: "scaled",
                    size: 6.6,
                    gap: 6.6
                }
            ];
        }

        function test_static_centred_dots(data) {
            const mark = createTemporaryObject(markComponent, fixture, {
                dotSize: data.size,
                gap: data.gap
            });
            verify(mark !== null);
            verify(waitForRendering(mark));
            const row = mark.children[0];
            const dots = row.children.filter(child => child.objectName === "waitingDot");
            compare(dots.length, 3);
            const width = 3 * data.size + 2 * data.gap;
            fuzzyCompare(row.x, (16 - width) / 2, 0.001);
            fuzzyCompare(row.y, (16 - data.size) / 2, 0.001);
            for (let i = 0; i < dots.length; ++i) {
                compare(dots[i].width, data.size);
                compare(dots[i].height, data.size);
                compare(dots[i].radius, data.size / 2);
                fuzzyCompare(dots[i].x, i * (data.size + data.gap), 0.001);
                compare(dots[i].color, mark.color);
                compare(dots[i].opacity, 1);
                compare(dots[i].children.length, 0);
            }
            wait(300);
            for (const dot of dots)
                compare(dot.opacity, 1);
        }

        function test_default_geometry() {
            const mark = createTemporaryObject(markComponent, fixture);
            compare(mark.dotSize, 2.4);
            compare(mark.gap, 2.4);
        }
    }
}

pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".." as Shared

Item {
    id: fixture

    width: 300
    height: 300

    Component {
        id: factory

        Shared.PopupIconButton {
            x: 100
            y: 100
            name: "More actions"
            tooltipHost: fixture
            animationsEnabled: false
        }
    }
    TestCase {
        name: "PopupIconButton"
        when: windowShown

        function init() {
            fixture.forceActiveFocus();
            mouseMove(fixture, 290, 290);
            failOnWarning(/.*/);
        }

        function test_target_name_description_and_tooltip() {
            const button = createTemporaryObject(factory, fixture);
            verify(waitForRendering(button));
            compare(button.width, 32);
            compare(button.height, 32);
            compare(button.Accessible.name, "More actions");
            compare(button.Accessible.description, "");
            button.description = "Opens a dialog";
            compare(button.Accessible.description, "Opens a dialog");
            button.forceActiveFocus(Qt.TabFocusReason);
            verify(button.tooltip.visible);
            compare(button.tooltip.text, button.Accessible.name);
            button.tooltipSuppressed = true;
            verify(!button.tooltip.visible);
        }

        function test_ink_at_content_edges_data() {
            return [
                {
                    tag: "ellipsis",
                    kind: "ellipsis"
                },
                {
                    tag: "previous",
                    kind: "previous"
                },
                {
                    tag: "next",
                    kind: "next"
                }
            ];
        }

        function test_ink_at_content_edges(data) {
            const button = createTemporaryObject(factory, fixture, {
                kind: data.kind
            });
            verify(waitForRendering(button));
            const image = grabImage(button);
            let left = image.width;
            let right = -1;
            for (let x = 0; x < image.width; ++x) {
                for (let y = 0; y < image.height; ++y) {
                    const nextX = Math.min(x + 1, image.width - 1);
                    const nextY = Math.min(y + 1, image.height - 1);
                    const average = (image.red(x, y) + image.red(nextX, y) + image.red(x, nextY) + image.red(nextX, nextY)) / 4;
                    const difference = Math.abs(average - image.red(0, 0));
                    if (difference > 8) {
                        left = Math.min(left, x);
                        right = Math.max(right, x);
                    }
                }
            }
            verify(right >= 0);
            verify(Math.abs(left - button.inkInsetStart) <= 1, "left=" + left + " inset=" + button.inkInsetStart);
            verify(Math.abs(button.width - 1 - right - button.inkInsetEnd) <= 1, "right=" + right + " inset=" + button.inkInsetEnd);
            // Place the trailing target beyond the content edge by its inset.
            button.x = 200 - button.width + button.inkInsetEnd;
            verify(Math.abs(button.x + right + 1 - 200) <= 1);
            button.x = 40 - button.inkInsetStart;
            verify(Math.abs(button.x + left - 40) <= 1);
        }
    }
}

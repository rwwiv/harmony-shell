import QtQuick
import QtTest
import "../components"

Item {
    id: fixture
    width: 400
    height: 160

    Component {
        id: sliderComponent
        VolumeSlider {
            width: 200
            height: 32
        }
    }
    Component {
        id: switchComponent
        PopupSwitch {
            x: 240
            value: false
        }
    }

    TestCase {
        name: "VolumeSlider"
        when: windowShown
        property var slider
        SignalSpy {
            id: moved
            signalName: "moved"
        }

        function init() {
            failOnWarning(/Binding loop detected/);
            slider = createTemporaryObject(sliderComponent, fixture, {
                value: 0.65
            });
            verify(slider !== null);
            moved.target = slider;
            moved.clear();
        }

        function test_square_thumb_tracks_fill_endpoint() {
            compare(slider.background.height, 4);
            compare(slider.handle.width, 12);
            compare(slider.handle.height, 12);
            compare(slider.handle.radius, 0);
            for (const value of [0, 0.5, 1]) {
                slider.value = value;
                fuzzyCompare(slider.handle.x + slider.handle.width / 2, slider.background.x + value * slider.background.width, 0.01);
            }
            compare(moved.count, 0);
        }

        function test_style_switch_preserves_value_without_emitting_input() {
            slider.appearance = "filled";
            verify(slider.filled);
            verify(!slider.handle.visible);
            compare(slider.handle.width, 0);
            compare(slider.background.height, 12);
            compare(slider.value, 0.65);
            compare(slider.height, 32);
            compare(moved.count, 0);
            slider.appearance = "square";
            compare(slider.value, 0.65);
            compare(moved.count, 0);
        }

        function test_rounded_thumb_tracks_value_and_square_rollback() {
            slider.appearance = "rounded";
            slider.cornerScale = 1;
            compare(slider.background.height, 4);
            compare(slider.background.radius, 2);
            compare(slider.handle.width, 18);
            compare(slider.handle.height, 14);
            compare(slider.handle.radius, 7);
            for (const value of [0, 0.5, 1]) {
                slider.value = value;
                fuzzyCompare(slider.handle.x, slider.background.x + value * (slider.background.width - slider.handle.width), 0.01);
                verify(slider.handle.x >= slider.background.x);
                verify(slider.handle.x + slider.handle.width <= slider.background.x + slider.background.width);
            }
            slider.cornerScale = 0;
            compare(slider.handle.radius, 0);
            compare(slider.background.radius, 0);
            compare(moved.count, 0);
        }

        function test_rounded_focus_and_mute_preserve_light_thumb_without_writes() {
            slider.appearance = "rounded";
            slider.animationsEnabled = false;
            verify(waitForRendering(slider));
            mouseMove(fixture, 395, 155);
            slider.forceActiveFocus(Qt.TabFocusReason);
            const focus = findChild(slider, "sliderFocus");
            verify(focus.visible);
            compare(focus.color, PopupStyle.buttonColor(true, false, true, false, Math.max(0.8, PopupStyle.buttonFillOpacity)));
            for (const muted of [true, false]) {
                slider.muted = muted;
                compare(slider.handle.color, PopupStyle.foreground);
                compare(slider.value, 0.65);
                fuzzyCompare(slider.handle.x, slider.leftPadding + 0.65 * (slider.availableWidth - slider.handle.width), 0.01);
            }
            compare(moved.count, 0);
            mouseClick(slider, slider.width / 2, slider.height / 2);
            verify(!slider.visualFocus);
            verify(!focus.visible);
            slider.enabled = false;
            compare(slider.handle.opacity, 0.5);
        }

        function test_switch_and_slider_share_thumb_size_with_independent_corners_and_hit_targets() {
            slider.appearance = "rounded";
            const toggle = createTemporaryObject(switchComponent, fixture);
            const thumb = findChild(toggle, "switchThumb");
            const track = findChild(toggle, "switchTrack");
            compare(toggle.width, 44);
            compare(toggle.height, 44);
            compare(track.width, 32);
            compare(track.height, 18);
            compare(thumb.width, slider.handle.width);
            compare(thumb.height, slider.handle.height);
            compare(thumb.radius, 7);
            compare(slider.handle.radius, 7);
            for (const value of [false, true]) {
                toggle.value = value;
                compare(thumb.x, value ? track.width - thumb.width - 2 : 2);
                fuzzyCompare(thumb.y, 2, 0.01);
            }
            compare(moved.count, 0);
        }

        function test_mute_preserves_visual_volume_data() {
            const rows = [];
            for (const appearance of ["square", "filled", "rounded"]) {
                for (const mirrored of [false, true])
                    rows.push({
                        tag: appearance + "-" + mirrored,
                        appearance: appearance,
                        mirrored: mirrored
                    });
            }
            return rows;
        }

        function test_mute_preserves_visual_volume(data) {
            slider.appearance = data.appearance;
            slider.LayoutMirroring.enabled = data.mirrored;
            compare(slider.mirrored, data.mirrored);
            const fill = findChild(slider, "sliderFill");
            for (const muted of [true, false, true, false]) {
                slider.muted = muted;
                const position = 0.65;
                compare(slider.value, 0.65);
                fuzzyCompare(fill.width, position * slider.background.width, 0.01);
                fuzzyCompare(slider.handle.x, slider.leftPadding + (data.mirrored ? 1 - position : position) * (slider.availableWidth - slider.handle.width), 0.01);
                compare(moved.count, 0);
            }
        }

        function test_muted_input_changes_held_volume_data() {
            return test_pointer_and_keyboard_work_in_both_styles_data();
        }

        function test_muted_input_changes_held_volume(data) {
            slider.appearance = data.appearance;
            slider.muted = true;
            verify(waitForRendering(slider));
            slider.forceActiveFocus(Qt.TabFocusReason);
            keyClick(Qt.Key_Right);
            fuzzyCompare(slider.value, 0.66, 0.001);
            compare(moved.count, 1);
            const y = slider.height / 2;
            mouseDrag(slider, slider.handle.width / 2, y, slider.width * 0.75, 0);
            verify(slider.value > 0.7);
            verify(moved.count > 1);
            verify(slider.muted);
            fuzzyCompare(findChild(slider, "sliderFill").width, slider.position * slider.background.width, 0.01);
            fuzzyCompare(slider.handle.x, slider.leftPadding + slider.visualPosition * (slider.availableWidth - slider.handle.width), 0.01);
            const value = slider.value;
            const requests = moved.count;
            slider.muted = false;
            compare(slider.value, value);
            fuzzyCompare(findChild(slider, "sliderFill").width, slider.position * slider.background.width, 0.01);
            compare(moved.count, requests);
        }

        function test_pointer_and_keyboard_work_in_both_styles_data() {
            return [
                {
                    tag: "square",
                    appearance: "square"
                },
                {
                    tag: "filled",
                    appearance: "filled"
                },
                {
                    tag: "rounded",
                    appearance: "rounded"
                }
            ];
        }

        function test_pointer_and_keyboard_work_in_both_styles(data) {
            slider.appearance = data.appearance;
            verify(waitForRendering(slider));
            mouseClick(slider, slider.width / 2, slider.height / 2);
            fuzzyCompare(slider.value, 0.5, 0.01);
            verify(moved.count > 0);
            slider.forceActiveFocus();
            keyClick(Qt.Key_Right);
            fuzzyCompare(slider.value, 0.51, 0.01);
        }
    }
}

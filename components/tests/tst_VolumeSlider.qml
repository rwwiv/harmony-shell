import QtQuick
import QtTest
import ".." as Shared
import "../PopupPalette.js" as Palette
import "../PanelStyle.js" as Style

Item {
    id: fixture
    width: 400
    height: 160

    Component {
        id: sliderFactory
        Shared.VolumeSlider {
            width: 200
            height: 40
            appearance: "rounded"
            animationsEnabled: false
        }
    }
    SignalSpy {
        id: requests
        signalName: "moved"
    }

    TestCase {
        name: "SharedVolumeSlider"
        when: windowShown

        function cleanup() {
            Shared.PopupStyle.palette = Palette.defaults();
            Shared.PopupStyle.roundedCorners = true;
        }

        function test_endpoints_and_native_mapping_data() {
            return [
                {
                    tag: "ltr",
                    mirrored: false
                },
                {
                    tag: "rtl",
                    mirrored: true
                }
            ];
        }

        function test_endpoints_and_native_mapping(data) {
            const slider = createTemporaryObject(sliderFactory, fixture);
            slider.LayoutMirroring.enabled = data.mirrored;
            requests.target = slider;
            requests.clear();
            verify(waitForRendering(slider));
            const track = slider.background;
            compare(track.x, 9);
            compare(track.width, 182);
            for (const value of [0, 0.25, 0.5, 0.75, 1]) {
                slider.value = value;
                const visual = data.mirrored ? 1 - value : value;
                fuzzyCompare(slider.handle.x, track.x + visual * (track.width - slider.handle.width), 0.001);
                verify(slider.handle.x >= track.x);
                verify(slider.handle.x + slider.handle.width <= track.x + track.width);
                fuzzyCompare(findChild(slider, "sliderFill").width, value * track.width, 0.001);
            }
            compare(requests.count, 0, "Readback must not request writes");
            for (const visual of [0, 0.25, 0.5, 0.75, 1]) {
                const center = track.x + slider.handle.width / 2 + visual * (track.width - slider.handle.width);
                mouseClick(slider, center, slider.height / 2);
                fuzzyCompare(slider.value, data.mirrored ? 1 - visual : visual, 0.001);
            }
            verify(requests.count > 0);
            slider.value = 0.5;
            slider.forceActiveFocus(Qt.TabFocusReason);
            const count = requests.count;
            keyClick(Qt.Key_Right);
            fuzzyCompare(slider.value, data.mirrored ? 0.49 : 0.51, 0.001);
            compare(requests.count, count + 1);
            slider.value = 0.8;
            compare(requests.count, count + 1);
        }

        function test_accent_off_mute_and_style_rollback_preserve_value() {
            const slider = createTemporaryObject(sliderFactory, fixture, {
                value: 0.65
            });
            verify(waitForRendering(slider));
            mouseMove(fixture, 390, 150);
            requests.target = slider;
            requests.clear();
            compare(slider.fillColor, Shared.PopupStyle.foreground);
            const palette = JSON.parse(JSON.stringify(Palette.defaults()));
            palette.accent.enabled = false;
            Shared.PopupStyle.palette = palette;
            compare(slider.fillColor, Shared.PopupStyle.foreground);
            compare(slider.handle.color, Shared.PopupStyle.foreground);
            palette.accent.enabled = true;
            palette.accent.color = "#6099C0";
            Shared.PopupStyle.palette = JSON.parse(JSON.stringify(palette));
            compare(slider.fillColor, Shared.PopupStyle.foreground);
            slider.muted = true;
            compare(slider.fillColor, Shared.PopupStyle.disabledText);
            compare(slider.handle.color, Shared.PopupStyle.foreground);
            slider.enabled = false;
            slider.muted = false;
            compare(slider.fillColor, Shared.PopupStyle.disabledText);
            compare(slider.handle.color, Shared.PopupStyle.foreground);
            slider.enabled = true;
            for (const rounded of [false, true]) {
                Shared.PopupStyle.roundedCorners = rounded;
                compare(slider.handle.radius, 7);
                compare(slider.background.radius, 2);
            }
            slider.muted = false;
            slider.appearance = "square";
            compare(slider.leftPadding, 0);
            compare(slider.rightPadding, 0);
            compare(slider.handle.width, 12);
            compare(slider.handle.radius, 0);
            compare(slider.background.x, 6);
            compare(slider.background.width, 188);
            compare(slider.fillColor, slider.foreground);
            slider.appearance = "filled";
            compare(slider.leftPadding, 0);
            compare(slider.background.x, 0);
            compare(slider.background.width, 200);
            compare(slider.background.height, 12);
            verify(!slider.handle.visible);
            compare(slider.value, 0.65);
            compare(requests.count, 0);
        }

        function test_unknown_hides_fill_and_thumb_without_changing_value() {
            const slider = createTemporaryObject(sliderFactory, fixture, {
                value: 0.65
            });
            verify(waitForRendering(slider));
            const fill = findChild(slider, "sliderFill");
            requests.target = slider;
            requests.clear();
            slider.known = false;
            verify(!fill.visible);
            verify(!slider.handle.visible);
            verify(slider.background.visible);
            compare(slider.value, 0.65);
            slider.known = true;
            verify(fill.visible);
            verify(slider.handle.visible);
            compare(requests.count, 0);
        }

        function verifyBetween(actual, first, second) {
            for (const channel of ["r", "g", "b"]) {
                if (first[channel] === second[channel])
                    compare(actual[channel], first[channel]);
                else
                    verify(actual[channel] > Math.min(first[channel], second[channel]) && actual[channel] < Math.max(first[channel], second[channel]), channel + " must be strictly between inks: " + actual + " between " + first + " and " + second);
            }
        }

        function test_muted_ink_blends_only_when_requested_data() {
            return [
                {
                    tag: "own",
                    animate: true
                },
                {
                    tag: "external",
                    animate: false
                }
            ];
        }

        function test_muted_ink_blends_only_when_requested(data) {
            const slider = createTemporaryObject(sliderFactory, fixture, {
                animationsEnabled: true,
                animateMuted: data.animate,
                value: 0.5
            });
            // Audio's existing foreground input supplies its muted thumb ink;
            // other callers keep their current foreground and default jump.
            slider.foreground = Qt.binding(() => slider.muted ? Shared.PopupStyle.disabledText : Shared.PopupStyle.foreground);
            const fill = findChild(slider, "sliderFill");
            verify(waitForRendering(slider));
            const liveFill = Qt.rgba(fill.color.r, fill.color.g, fill.color.b, fill.color.a);
            const liveThumb = Qt.rgba(slider.handle.color.r, slider.handle.color.g, slider.handle.color.b, slider.handle.color.a);
            const muted = Shared.PopupStyle.disabledText;
            slider.muted = true;
            if (data.animate) {
                wait(Style.stateMotionDuration / 4);
                verifyBetween(fill.color, liveFill, muted);
                verifyBetween(slider.handle.color, liveThumb, muted);
            } else {
                compare(fill.color, muted);
                compare(slider.handle.color, muted);
            }
            tryCompare(fill, "color", muted);
            tryCompare(slider.handle, "color", muted);
            slider.muted = false;
            if (data.animate) {
                wait(Style.stateMotionDuration / 4);
                verifyBetween(fill.color, muted, liveFill);
                verifyBetween(slider.handle.color, muted, liveThumb);
            }
            tryCompare(fill, "color", liveFill);
            tryCompare(slider.handle, "color", liveThumb);
            compare(slider.value, 0.5);
        }

        function test_default_muted_motion_gate_and_opt_out() {
            const slider = createTemporaryObject(sliderFactory, fixture, {
                animationsEnabled: true
            });
            compare(slider.animateMuted, false);
            slider.muted = true;
            compare(findChild(slider, "sliderFill").color, Shared.PopupStyle.disabledText);
            compare(slider.handle.color, Shared.PopupStyle.foreground, "Default callers keep existing thumb ink");
            slider.muted = false;
            slider.animateMuted = true;
            slider.foreground = Qt.binding(() => slider.muted ? Shared.PopupStyle.disabledText : Shared.PopupStyle.foreground);
            verify(waitForRendering(slider));
            slider.muted = true;
            slider.animateMuted = false;
            wait(Style.stateMotionDuration / 4);
            slider.animationsEnabled = false;
            compare(findChild(slider, "sliderFill").color, Shared.PopupStyle.disabledText);
            compare(slider.handle.color, Shared.PopupStyle.disabledText);
        }
    }
}

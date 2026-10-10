import QtQuick
import QtTest
import ".." as Shared
import "../PopupPalette.js" as Palette

Item {
    id: fixture
    width: 200
    height: 160

    Component {
        id: switchComponent
        Shared.PopupSwitch {
            x: 40
            y: 40
            animationsEnabled: false
            Accessible.name: "Power"
        }
    }
    Component {
        id: spyComponent
        SignalSpy {}
    }
    Component {
        id: requestComponent
        Shared.PopupSwitch {
            x: 40
            y: 40
            value: false
            onClicked: {
                pending = true;
                value = !value;
            }
        }
    }

    TestCase {
        name: "PopupSwitch"
        when: windowShown

        function init() {
            failOnWarning(/TypeError|Binding loop/);
            fixture.forceActiveFocus();
            mouseMove(fixture, 190, 150);
        }

        function cleanup() {
            Shared.PopupStyle.roundedCorners = true;
            Shared.PopupStyle.palette = Palette.defaults();
        }

        function test_pending_accepts_pointer_space_and_return_data() {
            return [
                {
                    tag: "pointer",
                    key: 0
                },
                {
                    tag: "space",
                    key: Qt.Key_Space
                },
                {
                    tag: "return",
                    key: Qt.Key_Return
                }
            ];
        }

        function test_pending_accepts_pointer_space_and_return(data) {
            const control = createTemporaryObject(requestComponent, fixture, {
                pending: true,
                animationsEnabled: false
            });
            verify(waitForRendering(control));
            const spy = createTemporaryObject(spyComponent, fixture, {
                target: control,
                signalName: "clicked"
            });
            control.forceActiveFocus(Qt.TabFocusReason);
            for (const value of [true, false]) {
                if (data.key)
                    keyClick(data.key);
                else
                    mouseClick(control, 22, 22);
                compare(control.value, value);
                compare(control.Accessible.description, value ? "On" : "Off");
                compare(control.pointerMotion.interactive, true);
                compare(findChild(control, "switchThumb").x, value ? 12 : 2);
            }
            compare(spy.count, 2);
        }

        function test_own_press_travels_and_failure_returns() {
            const control = createTemporaryObject(requestComponent, fixture);
            verify(waitForRendering(control));
            const thumb = findChild(control, "switchThumb");
            const track = findChild(control, "switchTrack");
            const off = track.color.toString();
            mouseClick(control, 22, 22);
            compare(control.value, true);
            compare(thumb.x, 2);
            wait(35);
            verify(thumb.x > 2 && thumb.x < 12);
            verify(track.color.toString() !== off);
            verify(track.color !== Shared.PopupStyle.activeBackground);
            tryCompare(thumb, "x", 12);
            control.pending = false;
            control.value = false;
            compare(thumb.x, 12);
            wait(35);
            verify(thumb.x > 2 && thumb.x < 12);
            tryCompare(thumb, "x", 2);
            wait(30);
            control.value = true;
            compare(thumb.x, 12);
        }

        function test_second_pending_press_retargets_current_position() {
            const control = createTemporaryObject(requestComponent, fixture);
            verify(waitForRendering(control));
            const thumb = findChild(control, "switchThumb");
            mouseClick(control, 22, 22);
            wait(35);
            const middle = thumb.x;
            verify(middle > 2 && middle < 12);
            mouseClick(control, 22, 22);
            compare(control.value, false);
            fuzzyCompare(thumb.x, middle, 0.01);
            wait(25);
            verify(thumb.x < middle && thumb.x > 2);
            tryCompare(thumb, "x", 2);
        }

        function test_observation_unknown_disabled_and_reduced_motion_jump() {
            const control = createTemporaryObject(requestComponent, fixture);
            verify(waitForRendering(control));
            const thumb = findChild(control, "switchThumb");
            control.value = true;
            compare(thumb.x, 12);
            control.value = false;
            compare(thumb.x, 2);
            mouseClick(control, 22, 22);
            wait(25);
            control.animationsEnabled = false;
            compare(thumb.x, 12);
            control.value = false;
            compare(thumb.x, 2);
            control.animationsEnabled = true;
            mouseClick(control, 22, 22);
            wait(25);
            control.value = null;
            verify(!findChild(control, "switchTrack").visible);
            compare(thumb.x, 2);
            control.value = true;
            compare(thumb.x, 12);
            mouseClick(control, 22, 22);
            wait(25);
            control.enabled = false;
            compare(thumb.x, 2);
            control.value = true;
            compare(thumb.x, 12);
        }

        function test_confirmed_only_caller_clears_latch_before_readback() {
            const control = createTemporaryObject(switchComponent, fixture, {
                value: false,
                animationsEnabled: true
            });
            verify(waitForRendering(control));
            mouseClick(control, 22, 22);
            wait(40);
            control.value = true;
            compare(findChild(control, "switchThumb").x, 12);
        }

        function test_default_pills_and_accent_follow_observation_not_requests() {
            const control = createTemporaryObject(switchComponent, fixture, {
                value: false
            });
            verify(waitForRendering(control));
            const track = findChild(control, "switchTrack");
            const thumb = findChild(control, "switchThumb");
            const spy = createTemporaryObject(spyComponent, fixture, {
                target: control,
                signalName: "clicked"
            });
            for (const rounded of [false, true]) {
                Shared.PopupStyle.roundedCorners = rounded;
                compare(track.radius, 9);
                compare(thumb.radius, 7);
                compare(control.width, 44);
                compare(control.height, 44);
            }
            mouseClick(control, 22, 22);
            compare(spy.count, 1);
            compare(control.value, false);
            compare(track.color, Shared.PopupStyle.controlTrackColor(false, false, control.hovered));
            control.value = true;
            compare(track.color, Shared.PopupStyle.activeBackground);
            mouseMove(control, 22, 22);
            tryCompare(control, "hovered", true);
            compare(thumb.color, Shared.PopupStyle.quietHoverText);
            const palette = JSON.parse(JSON.stringify(Palette.defaults()));
            palette.accent.enabled = false;
            Shared.PopupStyle.palette = palette;
            compare(track.color, Shared.PopupStyle.controlTrackColor(true, false, control.hovered));
            compare(control.value, true);
            compare(spy.count, 1);
            palette.accent.enabled = true;
            palette.accent.color = "#6099C0";
            Shared.PopupStyle.palette = JSON.parse(JSON.stringify(palette));
            compare(track.color, Qt.color("#6099C0"));
            control.value = null;
            verify(!control.enabled);
            verify(!track.visible);
            mouseClick(control, 22, 22);
            compare(spy.count, 1);
        }

        function test_track_ink_meets_content_edge() {
            const control = createTemporaryObject(switchComponent, fixture, {
                value: true
            });
            verify(waitForRendering(control));
            const track = findChild(control, "switchTrack");
            compare(control.inkInsetEnd, 6);
            compare(control.inkInsetStart, 6);
            control.x = 100 - control.width + control.inkInsetEnd;
            const edge = track.mapToItem(fixture, track.width, track.height / 2);
            compare(edge.x, 100);
        }

        function test_feedback_preserves_observed_state_data() {
            return [
                {
                    tag: "off",
                    value: false,
                    rounded: true
                },
                {
                    tag: "on",
                    value: true,
                    rounded: true
                },
                {
                    tag: "square-off",
                    value: false,
                    rounded: false
                },
                {
                    tag: "square-on",
                    value: true,
                    rounded: false
                }
            ];
        }

        function test_feedback_preserves_observed_state(data) {
            Shared.PopupStyle.roundedCorners = data.rounded;
            const control = createTemporaryObject(switchComponent, fixture, {
                value: data.value,
                cornerScale: data.rounded ? 1 : 0
            });
            verify(waitForRendering(control));
            const track = findChild(control, "switchTrack");
            const thumb = findChild(control, "switchThumb");
            const spy = createTemporaryObject(spyComponent, fixture, {
                target: control,
                signalName: "clicked"
            });
            compare(control.width, 44);
            compare(control.height, 44);
            compare(track.width, 32);
            compare(track.height, 18);
            compare(control.background.width, 40);
            compare(control.background.height, 22.5);
            fuzzyCompare(control.background.width / control.background.height, 32 / 18, 0.001);
            compare(control.background.radius, data.rounded ? 11.25 : 0);
            compare(thumb.width, 18);
            compare(thumb.height, 14);
            compare(control.Accessible.checked, data.value);
            verify(control.Accessible.checkable);
            compare(control.Accessible.description, data.value ? "On" : "Off");
            const position = thumb.x;
            const restingTrack = track.color.toString();
            compare(control.background.color.a, 0);
            compare(thumb.color, Shared.PopupStyle.foreground);

            mouseMove(control, 22, 22);
            tryCompare(control, "hovered", true);
            compare(thumb.color, Shared.PopupStyle.quietHoverText);
            compare(control.background.color.a, 0);
            mousePress(control, 22, 22);
            compare(thumb.color, Shared.PopupStyle.quietPressedText);
            compare(control.background.color.a, 0);
            mouseRelease(control, 22, 22);
            compare(spy.count, 1);
            compare(control.value, data.value);
            compare(thumb.x, position);

            mouseMove(fixture, 190, 150);
            fixture.forceActiveFocus();
            control.forceActiveFocus(Qt.TabFocusReason);
            verify(control.visualFocus);
            fuzzyCompare(control.background.color.a, 0.03, 0.005);
            compare(thumb.color, Shared.PopupStyle.quietHoverText);
            verify(control.background.x > 0);
            verify(control.background.y > 0);
            const origin = track.mapToItem(control, 0, 0);
            compare(control.background.x + control.background.width / 2, origin.x + track.width / 2);
            compare(control.background.y + control.background.height / 2, origin.y + track.height / 2);
            compare(control.background.blurEnabled, false);
            compare(control.background.effectiveBlurMax, 2);
            verify(control.background.x <= origin.x);
            verify(control.background.x + control.background.width >= origin.x + track.width);
            compare(track.color.toString(), restingTrack);
            keyClick(Qt.Key_Return);
            keyClick(Qt.Key_Space);
            compare(spy.count, 3);
            compare(control.value, data.value);
            compare(thumb.x, position);

            mousePress(control, 22, 22);
            verify(!control.visualFocus);
            compare(control.background.color.a, 0);
            mouseMove(fixture, 190, 150);
            mouseRelease(fixture, 190, 150);
            compare(spy.count, 3);
            compare(thumb.x, position);
            fixture.forceActiveFocus();
            control.forceActiveFocus(Qt.TabFocusReason);
            verify(control.visualFocus);
            mousePress(control, 1, 1);
            verify(!control.visualFocus);
            compare(control.background.color.a, 0);
            mouseRelease(control, 1, 1);
            compare(spy.count, 4);
            compare(control.value, data.value);
            compare(thumb.x, position);
            control.value = !data.value;
            verify(thumb.x !== position);
            verify(track.color.toString() !== restingTrack);
            compare(spy.count, 4);
            control.cornerScale = 0;
            compare(track.radius, 0);
            compare(thumb.radius, 0);
            compare(track.width, 32);
            compare(track.height, 18);
        }

        function test_background_tracks_content_center_and_clamps_uniformly_data() {
            return [
                {
                    tag: "larger",
                    width: 96,
                    height: 64,
                    leftPadding: 6,
                    topPadding: 6,
                    paintWidth: 40
                },
                {
                    tag: "asymmetric-padding",
                    width: 96,
                    height: 64,
                    leftPadding: 20,
                    topPadding: 12,
                    paintWidth: 40
                },
                {
                    tag: "narrow",
                    width: 30,
                    height: 44,
                    leftPadding: 6,
                    topPadding: 6,
                    paintWidth: 30
                },
                {
                    tag: "short",
                    width: 44,
                    height: 18,
                    leftPadding: 6,
                    topPadding: 6,
                    paintWidth: 32
                }
            ];
        }

        function test_background_tracks_content_center_and_clamps_uniformly(data) {
            const control = createTemporaryObject(switchComponent, fixture, {
                value: true,
                width: data.width,
                height: data.height,
                leftPadding: data.leftPadding,
                topPadding: data.topPadding,
                cornerScale: 1
            });
            verify(waitForRendering(control));
            const track = findChild(control, "switchTrack");
            const center = track.mapToItem(control, track.width / 2, track.height / 2);
            const background = control.background;
            compare(background.width, data.paintWidth);
            fuzzyCompare(background.width / background.height, 32 / 18, 0.001);
            compare(background.x + background.width / 2, center.x);
            compare(background.y + background.height / 2, center.y);
            verify(background.x >= 0 && background.y >= 0);
            verify(background.x + background.width <= control.width);
            verify(background.y + background.height <= control.height);
            compare(background.radius, background.height / 2);
            compare(background.blurClearance, Math.min(background.x, background.y, control.width - background.x - background.width, control.height - background.y - background.height));
            compare(track.width, 32);
            compare(track.height, 18);
        }

        function test_unknown_and_disabled_do_not_dispatch_data() {
            return [
                {
                    tag: "unknown",
                    value: null
                },
                {
                    tag: "disabled-off",
                    value: false
                },
                {
                    tag: "disabled-on",
                    value: true
                }
            ];
        }

        function test_unknown_and_disabled_do_not_dispatch(data) {
            const control = createTemporaryObject(switchComponent, fixture, {
                value: data.value
            });
            verify(waitForRendering(control));
            const spy = createTemporaryObject(spyComponent, fixture, {
                target: control,
                signalName: "clicked"
            });
            if (data.value === null) {
                verify(!control.enabled);
                verify(!control.Accessible.checkable);
                compare(control.Accessible.description, "Unknown");
                verify(findChild(control, "switchUnknown").visible);
                verify(!findChild(control, "switchTrack").visible);
            } else {
                control.enabled = false;
            }
            mouseMove(control, 22, 22);
            mouseClick(control, 22, 22);
            keyClick(Qt.Key_Return);
            keyClick(Qt.Key_Space);
            compare(control.background.color.a, 0);
            compare(findChild(control, "switchThumb").color, Shared.PopupStyle.foreground);
            compare(control.value, data.value);
            compare(spy.count, 0);
        }
    }
}

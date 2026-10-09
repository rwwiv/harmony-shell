import QtQuick
import QtQuick.Controls.Basic
import QtTest
import ".."
import "../AudioIcons.js" as AudioIcons

Rectangle {
    id: fixture
    width: 64
    height: 64
    color: "black"

    Component {
        id: iconComponent
        GlyphIcon {
            x: 8
            y: 8
            width: 16
            height: 16
        }
    }
    Component {
        id: buttonComponent
        Button {
            width: 32
            height: 32
            contentItem: GlyphIcon {
                text: AudioIcons.glyph(false, false, 1)
            }
        }
    }

    TestCase {
        name: "GlyphIcon"
        when: windowShown
        SignalSpy {
            id: clicked
            signalName: "clicked"
        }

        function cleanup() {
            fixture.color = "black";
        }

        function brightestRed(image) {
            let maximum = 0;
            for (let y = 0; y < image.height; y++)
                for (let x = 0; x < image.width; x++)
                    maximum = Math.max(maximum, image.red(x, y));
            return maximum;
        }

        function test_audio_states_render_and_center_data() {
            return [
                {
                    tag: "low",
                    microphone: false,
                    muted: false,
                    volume: 0.1,
                    code: 0xf057f
                },
                {
                    tag: "medium",
                    microphone: false,
                    muted: false,
                    volume: 0.5,
                    code: 0xf0580
                },
                {
                    tag: "high",
                    microphone: false,
                    muted: false,
                    volume: 1,
                    code: 0xf057e
                },
                {
                    tag: "muted",
                    microphone: false,
                    muted: true,
                    volume: 1,
                    code: 0xf0581
                },
                {
                    tag: "overamplified",
                    microphone: false,
                    muted: false,
                    volume: 1.1,
                    code: 0xf075d
                },
                {
                    tag: "microphone",
                    microphone: true,
                    muted: false,
                    volume: 0.5,
                    code: 0xf036c
                },
                {
                    tag: "microphone muted",
                    microphone: true,
                    muted: true,
                    volume: 0.5,
                    code: 0xf036d
                }
            ];
        }

        function test_audio_states_render_and_center(data) {
            const text = AudioIcons.glyph(data.microphone, data.muted, data.volume);
            compare(text.codePointAt(0), data.code);
            const icon = createTemporaryObject(iconComponent, fixture, {
                text: text
            });
            verify(icon !== null);
            for (const size of [14, 16]) {
                icon.width = size;
                icon.height = size;
                verify(waitForRendering(icon));
                compare(findChild(icon, "glyphText").renderType, Text.NativeRendering);
                // Native text keeps pixel-snapped anchors, so optical centering
                // can differ from the ideal geometric center by half a pixel.
                fuzzyCompare(icon.paintedCenterX, size / 2, 0.5);
                const image = grabImage(fixture);
                verify(brightestRed(image) > 200);
                let left = image.width;
                let right = -1;
                for (let y = 0; y < image.height; y++) {
                    for (let x = 0; x < image.width; x++) {
                        if (image.red(x, y) > 32) {
                            left = Math.min(left, x);
                            right = Math.max(right, x);
                        }
                    }
                }
                fuzzyCompare((left + right + 1) / 2, icon.x + size / 2, 1);
            }
        }

        function test_baseline_stays_fixed_across_states() {
            const icon = createTemporaryObject(iconComponent, fixture, {
                text: AudioIcons.glyph(false, false, 0.1)
            });
            const baseline = icon.baselineY;
            for (const data of test_audio_states_render_and_center_data()) {
                icon.text = AudioIcons.glyph(data.microphone, data.muted, data.volume);
                fuzzyCompare(icon.baselineY, baseline, 0.01);
            }
        }

        function test_volume_states_keep_the_speaker_left_edge_fixed() {
            const icon = createTemporaryObject(iconComponent, fixture, {
                referenceText: AudioIcons.glyph(false, false, 1)
            });
            for (const size of [16, 18]) {
                icon.fontSize = size;
                let firstLeft = -1;
                for (const volume of [0.1, 0.5, 1]) {
                    icon.text = AudioIcons.glyph(false, false, volume);
                    verify(waitForRendering(icon));
                    const image = grabImage(fixture);
                    let left = image.width;
                    for (let y = 0; y < image.height; y++)
                        for (let x = 0; x < image.width; x++)
                            if (image.red(x, y) > 32)
                                left = Math.min(left, x);
                    if (firstLeft < 0)
                        firstLeft = left;
                    compare(left, firstLeft, "speaker left edge must not move as waves are added at " + size + "px; volume=" + volume);
                }
            }
        }

        function test_muted_inverse_is_solid_color_not_faded_svg() {
            fixture.color = "#e0e0e0";
            const icon = createTemporaryObject(iconComponent, fixture, {
                text: AudioIcons.glyph(true, true, 0.5),
                color: "#4a4a4a"
            });
            verify(waitForRendering(icon));
            const image = grabImage(fixture);
            let darkest = 255;
            for (let y = 0; y < image.height; y++)
                for (let x = 0; x < image.width; x++)
                    darkest = Math.min(darkest, image.red(x, y));
            fuzzyCompare(darkest, 74, 2);
        }

        function test_decorative_glyph_does_not_consume_button_clicks() {
            const button = createTemporaryObject(buttonComponent, fixture);
            clicked.target = button;
            clicked.clear();
            verify(waitForRendering(button));
            mouseClick(button, 16, 16);
            compare(clicked.count, 1);
        }
    }
}

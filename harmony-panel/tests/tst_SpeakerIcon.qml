import QtQuick
import QtTest
import ".."

Rectangle {
    id: fixture
    width: 64
    height: 64
    color: "black"

    Component {
        id: audioComponent
        AudioIcon {
            x: 20
            y: 20
        }
    }

    TestCase {
        name: "SpeakerIcon"
        when: windowShown

        function test_fixed_body_and_source_bars_data() {
            return [
                {
                    tag: "waybar",
                    profile: "waybar"
                },
                {
                    tag: "custom",
                    profile: "ripple"
                }
            ];
        }

        function test_fixed_body_and_source_bars(data) {
            if (GraphicsInfo.api === GraphicsInfo.Software)
                skip("Curve rendering is checked with the RHI backend");
            const icon = createTemporaryObject(audioComponent, fixture, {
                profile: data.profile
            });
            verify(waitForRendering(icon));
            const zero = grabImage(fixture);
            if (data.profile === "ripple") {
                verify(zero.red(icon.x + 10, icon.y + 5) > 32, "speaker extends upward");
                verify(zero.red(icon.x + 10, icon.y + 16) > 32, "speaker extends downward");
                verify(zero.red(icon.x + 11, icon.y + 11) > 100, "speaker has a wider cone");
                for (let y = 9; y < 13; y++)
                    for (let x = 6; x < 10; x++)
                        verify(zero.red(icon.x + x, icon.y + y) > 180, "speaker interior must be filled");
            }
            const width = icon.width;
            const height = icon.height;
            compare(width, data.profile === "ripple" ? 22 : 16);
            compare(height, width);
            compare(icon.resolvedFontFamily, data.profile === "ripple" ? "QML vector" : "JetBrainsMono Nerd Font");
            const glyph = findChild(icon, "audioGlyph");
            if (data.profile === "waybar") {
                compare(glyph.text.codePointAt(0), 0xf057f);
                compare(glyph.renderedSize, 19);
            }
            const center = icon.mapToItem(fixture, width / 2, height / 2);
            let audible = null;
            const stages = {};
            for (const volume of [0.0001, 0.1, 0.35, 0.3501, 0.5, 0.7, 0.7001, 1, 1.01, 1.5, 3]) {
                icon.volume = volume;
                wait(30);
                compare(icon.width, width);
                compare(icon.height, height);
                compare(icon.mapToItem(fixture, width / 2, height / 2), center);
                const image = grabImage(fixture);
                if (data.profile === "waybar")
                    compare(glyph.text.codePointAt(0), 0xf1120);
                const expectedBars = data.profile !== "ripple" ? 2 : volume <= 0.35 ? 1 : volume <= 0.7 ? 2 : 3;
                if (stages[expectedBars])
                    verify(image.equals(stages[expectedBars]), "artwork stays constant within each stage");
                else
                    stages[expectedBars] = image;
                audible = image;
                let bodyPixels = 0;
                let addedPixels = 0;
                for (let y = 0; y < image.height; y++) {
                    for (let x = 0; x < image.width; x++) {
                        // Include the whole body, ending before the bars begin.
                        if (x < icon.x + (data.profile === "ripple" ? 13 : 8)) {
                            // MD glyph outlines differ by up to two font units;
                            // allow only antialiasing noise, never a pixel shift.
                            fuzzyCompare(image.red(x, y), zero.red(x, y), data.profile === "waybar" ? 8 : 0, "speaker body must remain fixed");
                            if (zero.red(x, y) > 32)
                                bodyPixels++;
                        }
                        if (image.red(x, y) > zero.red(x, y))
                            addedPixels++;
                    }
                }
                verify(bodyPixels > 5, "body comparison must contain rendered ink");
                verify(addedPixels > 5, "positive volume must add source bars");
                {
                    let crossings = 0;
                    let inStroke = false;
                    const centerY = icon.y + (data.profile === "ripple" ? 11 : 8);
                    for (let x = icon.x + (data.profile === "ripple" ? 13 : 9); x < image.width; x++) {
                        const ink = image.red(x, centerY) > 32;
                        if (ink && !inStroke)
                            crossings++;
                        inStroke = ink;
                        compare(zero.red(x, centerY), 0, "zero volume has no bars");
                    }
                    compare(crossings, expectedBars, "render the expected number of source bars");
                }
            }
            icon.muted = true;
            verify(waitForRendering(icon));
            const muted = grabImage(fixture);
            verify(!muted.equals(zero));
            verify(!muted.equals(audible));
            if (data.profile === "waybar")
                compare(glyph.text.codePointAt(0), 0xf0581);
            if (data.profile === "ripple") {
                for (const x of [14, 17, 20]) {
                    verify(audible.red(icon.x + x, icon.y + 11) > 32);
                    compare(muted.red(icon.x + x, icon.y + 11), 0, "mute removes the bars");
                }
                // Straight, constant-width bars; the outer bar extends farther.
                for (let y = 9; y < 13; y++)
                    for (let x = 13; x < 22; x++)
                        compare(audible.pixel(icon.x + x, icon.y + y), audible.pixel(icon.x + x, icon.y + 11));
                for (const y of [8, 14]) {
                    compare(audible.red(icon.x + 14, icon.y + y), 0);
                    verify(audible.red(icon.x + 17, icon.y + y) > 32);
                }
                for (const y of [5, 16])
                    verify(audible.red(icon.x + 20, icon.y + y) > 32, "third bar spans 12px");
                for (const y of [4, 17])
                    compare(audible.red(icon.x + 20, icon.y + y), 0, "third bar stays inside its shorter bounds");
                verify(muted.red(icon.x + 17, icon.y + 17) > 32, "mute draws the slash");
                compare(audible.red(icon.x + 17, icon.y + 17), 0);
            }
            // Below the slash, the rear of the speaker must stay anchored.
            const bodyX = icon.x + 4;
            const bodyY = icon.y + (data.profile === "ripple" ? 13 : 11);
            verify(zero.red(bodyX, bodyY) > 32);
            fuzzyCompare(muted.red(bodyX, bodyY), zero.red(bodyX, bodyY), data.profile === "waybar" ? 8 : 0);
            for (const volume of [0, 0.0001, 1, 1.5, 3]) {
                icon.volume = volume;
                wait(30);
                compare(icon.width, width);
                compare(icon.height, height);
                compare(icon.mapToItem(fixture, width / 2, height / 2), center);
                verify(grabImage(fixture).equals(muted), "mute must override volume");
            }
            icon.muted = false;
            if (data.profile === "ripple") {
                const vector = findChild(icon, "speakerVector");
                vector.thirdWaveEnabled = false;
                icon.volume = 1;
                verify(waitForRendering(icon));
                const reverted = grabImage(fixture);
                compare(vector.waves, 2);
                verify(reverted.red(icon.x + 17, icon.y + 6) > 32, "revert restores the original taller second bar");
                compare(reverted.red(icon.x + 20, icon.y + 11), 0, "revert removes the third bar");
                vector.thirdWaveEnabled = true;
            }
            icon.volume = 0;
            verify(waitForRendering(icon));
            verify(grabImage(fixture).equals(zero));
        }
    }
}

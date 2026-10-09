import ".."
import QtQuick
import QtTest

Rectangle {
    id: fixture

    width: 128
    height: 128
    color: "transparent"

    Component {
        id: eye

        IdleIcon {
            animationsEnabled: false
        }
    }

    Component {
        id: bell

        DndIcon {
            animationsEnabled: false
        }
    }

    Component {
        id: shield

        VpnIcon {
            animationsEnabled: false
        }
    }

    Component {
        id: idleButton

        IdleButton {
            animationsEnabled: false
        }
    }

    Component {
        id: dndButton

        DndButton {
            animationsEnabled: false
        }
    }

    TestCase {
        function setState(icon, kind, value) {
            if (kind === "eye")
                icon.inhibited = value;
            else if (kind === "bell")
                icon.dndEnabled = value;
            else
                icon.vpnState = {
                    "connected": value === true,
                    "partial": value === null
                };
        }

        function test_raster_data() {
            const rows = [];
            for (const kind of ["eye", "bell", "shield"])
                for (const value of [true, false, null])
                    for (const scale of [1, 4])
                        rows.push({
                            "tag": kind + "-" + value + "-" + scale,
                            "kind": kind,
                            "value": value,
                            "scale": scale
                        });
            return rows;
        }

        function test_closed_eye_bounds_data() {
            return [
                {
                    "tag": "native",
                    "scale": 1
                },
                {
                    "tag": "4x",
                    "scale": 4
                }
            ];
        }

        function test_closed_eye_bounds(data) {
            if (GraphicsInfo.api === GraphicsInfo.Software)
                skip("Requires RHI curve rendering");
            fixture.color = "black";
            const icon = createTemporaryObject(eye, fixture, {
                "x": 24,
                "y": 24,
                "inhibited": false,
                "color": "white",
                "scale": data.scale,
                "transformOrigin": Item.TopLeft
            });
            compare(icon.inactiveStyle, "closed");
            for (const style of ["closed", "slashed"]) {
                icon.inactiveStyle = style;
                compare(icon.layoutBounds, Qt.rect(0, 0, 18, 18));
                verify(waitForRendering(icon));
                const image = grabImage(fixture);
                let ink = 0;
                for (let y = 0; y < image.height; y++)
                    for (let x = 0; x < image.width; x++) {
                        if (image.red(x, y) < 20)
                            continue;
                        ink++;
                        verify(x >= 24 && x < 24 + 18 * data.scale, "horizontal envelope");
                        verify(y >= 24 && y < 24 + 18 * data.scale, "vertical envelope");
                    }
                verify(ink > 15 * data.scale * data.scale, "disabled state visible");
            }
        }

        function test_raster(data) {
            if (GraphicsInfo.api === GraphicsInfo.Software)
                skip("Requires RHI curve rendering");

            fixture.color = "black";
            const icon = createTemporaryObject(data.kind === "eye" ? eye : data.kind === "bell" ? bell : shield, fixture, {
                "x": 24,
                "y": 24,
                "color": "white",
                "scale": data.scale,
                "transformOrigin": Item.TopLeft
            });
            if (data.kind === "eye")
                icon.inactiveStyle = "slashed";
            setState(icon, data.kind, data.value);
            verify(waitForRendering(icon));
            const image = grabImage(fixture);
            const alpha = (x, y) => image.red(Math.floor(24 + x * data.scale), Math.floor(24 + y * data.scale));
            const bounds = icon.layoutBounds;
            let ink = 0;
            for (let y = 0; y < image.height; y++) {
                for (let x = 0; x < image.width; x++) {
                    if (image.red(x, y) < 20)
                        continue;

                    ink++;
                    verify(x >= 24 + bounds.x * data.scale && x < 24 + (bounds.x + bounds.width) * data.scale, "horizontal envelope");
                    verify(y >= 24 + bounds.y * data.scale && y < 24 + (bounds.y + bounds.height) * data.scale, "vertical envelope");
                }
            }
            verify(ink > 15 * data.scale * data.scale, "state is visible");
            const slashed = data.kind !== "bell" && data.value === false;
            if (data.value !== null && !slashed) {
                if (data.kind === "eye") {
                    verify(alpha(4.5, 8.5) > 220, "almond has solid interior");
                    verify(alpha(9.5, 6.5) < 50, "iris is transparent");
                    verify(alpha(9, 9) > 150, "pupil is filled");
                } else if (data.kind === "bell") {
                    verify(alpha(4.5, 8.5) > 240, "crescent body is filled");
                    verify(alpha(8.5, 13.5) > 240, "lower crescent is filled");
                    verify(alpha(11.5, 6.5) < 20, "moon cutout is transparent");
                    verify(alpha(7.5, 7.5) < 30, "enlarged cutout keeps crescent slender");
                } else {
                    verify(alpha(4.5, 7.5) > 240, "shield rim is filled");
                    verify(alpha(10.5, 8.5) < 20, "shield interior is open");
                    verify(alpha(8.5, 8.5) < 20, "connected shield has no checkmark");
                }
            }
            if (slashed) {
                const offset = data.kind === "shield" ? 1 : 0;
                verify(alpha(8.5 + offset, 8.5) > 220, "slash stays continuous");
                // Pixels 2px from the diagonal fall between slash and silhouette.
                verify(alpha(8.5 + offset, 6.5) < 70, "upper clearance has real alpha");
                verify(alpha(6.5 + offset, 8.5) < 70, "lower clearance has real alpha");
            }
            // Re-composite the same art on dark, light, and inverse backgrounds.
            for (const background of ["#202020", "#eeeeee", "#e0e0e0", "#0000ff"]) {
                fixture.color = background;
                icon.color = background === "#202020" ? "#e0e0e0" : "#4a4a4a";
                verify(waitForRendering(icon));
                const composite = grabImage(fixture);
                if (slashed) {
                    const offset = data.kind === "shield" ? 1 : 0;
                    const x = Math.floor(24 + (8.5 + offset) * data.scale), y = Math.floor(24 + 6.5 * data.scale);
                    fuzzyCompare(composite.red(x, y), composite.red(0, 0), 45, "clearance exposes current background");
                    fuzzyCompare(composite.blue(x, y), composite.blue(0, 0), 45, "clearance retains background hue");
                } else if (data.value !== null) {
                    const point = data.kind === "eye" ? [9.5, 6.5] : data.kind === "bell" ? [11.5, 6.5] : [9.5, 8];
                    const x = Math.floor(24 + point[0] * data.scale), y = Math.floor(24 + point[1] * data.scale);
                    fuzzyCompare(composite.red(x, y), composite.red(0, 0), 65, "counter exposes current background");
                    fuzzyCompare(composite.blue(x, y), composite.blue(0, 0), 65, "counter retains background hue");
                }
            }
            icon.clip = true;
            verify(waitForRendering(icon));
            const clipped = grabImage(fixture);
            icon.clip = false;
            verify(waitForRendering(icon));
            verify(grabImage(fixture).equals(clipped), "native roots never clip artwork");
        }

        function test_crescent_balanced_rounded_horns_data() {
            return [
                {
                    tag: "native",
                    scale: 1
                },
                {
                    tag: "4x",
                    scale: 4
                }
            ];
        }

        function test_crescent_balanced_rounded_horns(data) {
            if (GraphicsInfo.api === GraphicsInfo.Software)
                skip("Requires RHI curve rendering");
            fixture.color = "black";
            const icon = createTemporaryObject(bell, fixture, {
                x: 24,
                y: 24,
                dndEnabled: false,
                color: "white",
                scale: data.scale,
                transformOrigin: Item.TopLeft
            });
            verify(waitForRendering(icon));
            const image = grabImage(fixture);
            const size = 18 * data.scale;
            const alpha = (x, y) => image.red(24 + x, 24 + y) / 255;
            let ink = 0, reflectionError = 0;
            let left = size, top = size, right = -1, bottom = -1;
            for (let y = 0; y < size; y++)
                for (let x = 0; x < size; x++) {
                    const coverage = alpha(x, y);
                    ink += coverage;
                    // Reflect about the upper-right opening axis, x+y=18.
                    // This compares the whole horns, not just their endpoints.
                    reflectionError += Math.abs(coverage - alpha(size - 1 - y, size - 1 - x));
                    if (coverage > 0.1) {
                        left = Math.min(left, x);
                        top = Math.min(top, y);
                        right = Math.max(right, x);
                        bottom = Math.max(bottom, y);
                    }
                }
            verify(reflectionError / ink < (data.scale === 1 ? 0.04 : 0.01), "equal-weight reflected horns, allowing native antialiasing");
            // Keep the approved thin version's approximately 75px² ink budget,
            // with 10% tolerance for the rounded ends and raster antialiasing.
            const area = ink / (data.scale * data.scale);
            verify(area > 68 && area < 83, "rounding preserves slender weight: " + area);
            compare(left, 2 * data.scale);
            compare(top, 2 * data.scale);
            compare(right + 1, 16 * data.scale);
            compare(bottom + 1, 16 * data.scale);
            if (data.scale === 4) {
                const capWidth = y => {
                    let pixels = 0;
                    for (let x = 0; x < size / 2; x++)
                        if (alpha(x, y) > 0.5)
                            pixels++;
                    return pixels;
                };
                const tip = capWidth(top);
                verify(tip >= 3, "first quarter-pixel cap row has finite width, not a needle tip");
                verify(capWidth(top + 1) > tip, "cap widens smoothly below its rounded end, not a flat cut");
                // Reflection above applies the same cap checks to the other horn.
            }
        }

        function test_active_tiles_keep_solid_dark_artwork() {
            for (const kind of ["eye", "bell"]) {
                const button = createTemporaryObject(kind === "eye" ? idleButton : dndButton, fixture);
                if (kind === "eye")
                    button.inhibited = true;
                else
                    button.dndEnabled = true;
                compare(button.inverted, true);
                compare(button.width, button.opticalBounds.width + 22);
                compare(button.loadedContent.color, "#4a4a4a");
                verify(waitForRendering(button));
                const image = grabImage(button);
                const p = button.loadedContent.mapToItem(button, 0, 0);
                verify(image.red(p.x + 4, p.y + 8) < 120, "filled foreground stays dark");
                verify(image.red(10, 1) > 200, "active background stays light");
                button.destroy();
            }
        }

        name: "SolidStatusIcons"
        when: windowShown
    }
}

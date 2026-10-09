import QtQuick
import QtTest
import ".."

Rectangle {
    id: fixture
    width: 200
    height: 160
    color: "black"

    Component {
        id: iconComponent
        BatteryIcon {
            x: 8
            y: 6
            width: 26
            height: 18
            color: "white"
        }
    }

    TestCase {
        name: "BatteryIcon"
        when: windowShown

        function inkBounds(image) {
            let left = image.width, right = -1, top = image.height, bottom = -1;
            for (let y = 0; y < image.height; y++)
                for (let x = 0; x < image.width; x++)
                    if (image.red(x, y) > 128) {
                        left = Math.min(left, x);
                        right = Math.max(right, x);
                        top = Math.min(top, y);
                        bottom = Math.max(bottom, y);
                    }
            return [left, top, right, bottom];
        }

        function test_hold_badge_and_halo_rendered_bounds_and_transparency() {
            const icon = createTemporaryObject(iconComponent, fixture, {
                x: 60,
                y: 60,
                scale: 4,
                transformOrigin: Item.TopLeft,
                available: true,
                holding: true,
                percentage: 50,
                fillColor: "#819b69"
            });
            const base = findChild(icon, "batteryOutline").parent;
            const plug = findChild(icon, "batteryPlug");
            const halo = findChild(icon, "batteryBadgeHalo");
            base.opacity = 0;
            verify(waitForRendering(icon));
            const badge = grabImage(fixture);
            compare(inkBounds(badge), [140, 78, 159, 113], "5×9px terminal badge shifted right within fixed canvas");
            compare(badge.pixel(145, 80), "#ffffff", "left upright prong");
            compare(badge.pixel(154, 80), "#ffffff", "right upright prong");
            compare(badge.pixel(150, 80), "#000000", "prongs separated");
            compare(badge.pixel(150, 96), "#ffffff", "solid compact body stays neutral");
            compare(badge.pixel(149, 111), "#ffffff", "short cable points down");
            plug.visible = false;
            halo.visible = true;
            verify(waitForRendering(icon));
            compare(inkBounds(grabImage(fixture)), [138, 76, 161, 115], "0.6px halo stays within 26px canvas");
            halo.visible = false;
            plug.visible = true;
            base.opacity = 1;
            try {
                for (const background of ["#000000", "#0000ff"]) {
                    fixture.color = background;
                    verify(waitForRendering(icon));
                    const hold = grabImage(fixture);
                    compare(hold.pixel(139, 94), background, "halo cuts actual transparency through original border");
                    compare(hold.pixel(144, 106), background, "plug replaces terminal, including below its body outside halo");
                    compare(hold.pixel(88, 92), "#819b69", "level remains visible");
                    compare(hold.pixel(116, 92), background, "unfilled capacity remains empty");
                    compare(hold.pixel(150, 96), "#ffffff", "badge has neutral foreground");
                    icon.holding = false;
                    plug.visible = false;
                    verify(waitForRendering(icon));
                    const normal = grabImage(fixture);
                    compare(normal.pixel(139, 94), "#ffffff");
                    compare(normal.pixel(144, 106), "#ffffff", "normal terminal restored");
                    for (let y = 60; y < 132; y++)
                        for (let x = 60; x < 164; x++)
                            if (x < 137 || x > 162 || y < 75 || y > 116)
                                compare(hold.pixel(x, y), normal.pixel(x, y), "base unchanged outside badge halo");
                    icon.holding = true;
                    plug.visible = true;
                }
            } finally {
                fixture.color = "black";
            }
        }

        function test_unknown_curve_antialiasing_at_bar_and_header_scales() {
            const icon = createTemporaryObject(iconComponent, fixture, {
                x: 60,
                y: 60,
                transformOrigin: Item.TopLeft
            });
            findChild(icon, "batteryOutline").parent.opacity = 0;
            for (const scale of [1, 40 / 26]) {
                icon.scale = scale;
                verify(waitForRendering(icon));
                const image = grabImage(fixture);
                let partialCoverage = 0;
                let ink = 0;
                for (let y = 60; y < 60 + 18 * scale; y++)
                    for (let x = 60; x < 60 + 26 * scale; x++) {
                        const coverage = image.red(x, y);
                        if (coverage > 8 && coverage < 247)
                            partialCoverage++;
                        if (coverage > 128)
                            ink++;
                    }
                verify(ink > 0, "unknown mark remains visible");
                verify(partialCoverage > 4, "curved mark has antialiased edges at scale " + scale);
            }
        }

        function test_power_states_data() {
            const rows = [];
            for (const profile of ["ripple", "waybar"])
                for (const available of [false, true])
                    for (const holding of [false, true])
                        for (const charging of [false, true])
                            for (const percentage of [0, 50, 100])
                                rows.push({
                                    tag: [profile, available, holding, charging, percentage].join("-"),
                                    iconProfile: profile,
                                    available: available,
                                    holding: holding,
                                    charging: charging,
                                    percentage: percentage
                                });
            return rows;
        }

        function test_power_states(data) {
            const icon = createTemporaryObject(iconComponent, fixture, {
                iconProfile: data.iconProfile,
                available: data.available,
                holding: data.holding,
                charging: data.charging,
                percentage: data.percentage
            });
            const plug = data.available && data.holding && !data.charging;
            const customBattery = data.iconProfile === "ripple";
            compare(findChild(icon, "batteryPlug").visible, customBattery && plug);
            compare(findChild(icon, "batteryGlyph").visible, data.iconProfile === "waybar");
            compare(findChild(icon, "batteryOutline").visible, customBattery);
            compare(findChild(icon, "batteryCharging").visible, customBattery && data.available && data.charging);
            compare(findChild(icon, "batteryFill").visible, customBattery && data.available);
            compare(findChild(icon, "batteryUnknown").visible, customBattery && !data.available);
            compare(findChild(icon, "batteryFill").width, 12 * data.percentage / 100);
            compare(icon.width, 26);
            compare(icon.height, 18);
            if (!data.available)
                compare(findChild(icon, "batteryGlyph").text, "?");
            verify(waitForRendering(icon));
        }

        function test_profiles_and_unknown() {
            const icon = createTemporaryObject(iconComponent, fixture);
            const glyph = findChild(icon, "batteryGlyph");
            compare(glyph.text, "?");
            compare(glyph.fontFamily, "JetBrainsMono Nerd Font");
            icon.available = true;
            icon.percentage = 50;
            compare(glyph.text, "󱊢");
            icon.iconProfile = "other";
            verify(glyph.visible);
            icon.holding = true;
            compare(glyph.text, "󱐥");
            icon.charging = true;
            compare(glyph.text, "󱊥");
            icon.iconProfile = "ripple";
            verify(icon.ripple);
            verify(!glyph.visible);
            icon.available = false;
            verify(!glyph.visible);
            verify(findChild(icon, "batteryUnknown").visible);
            verify(!findChild(icon, "batteryFill").visible);
        }

        function test_continuous_fill_rendering() {
            const icon = createTemporaryObject(iconComponent, fixture, {
                available: true,
                iconProfile: "ripple",
                percentage: 0
            });
            verify(waitForRendering(icon));
            const empty = grabImage(fixture);
            icon.percentage = 50;
            verify(waitForRendering(icon));
            const half = grabImage(fixture);
            icon.percentage = 100;
            verify(waitForRendering(icon));
            const full = grabImage(fixture);
            verify(half.red(14, 14) > empty.red(14, 14));
            compare(half.red(23, 14), empty.red(23, 14));
            verify(full.red(23, 14) > half.red(23, 14));
            compare(full.pixel(10, 10), empty.pixel(10, 10), "outline stays fixed");
            icon.percentage = 37;
            compare(findChild(icon, "batteryFill").width, 12 * 0.37);
            icon.charging = true;
            verify(findChild(icon, "batteryFill").visible);
            verify(waitForRendering(icon));
            const bolt = grabImage(fixture);
            verify(!bolt.equals(full));
            verify(!bolt.equals(empty));
            icon.charging = false;
            icon.holding = true;
            for (const percentage of [0, 50, 100]) {
                icon.percentage = percentage;
                verify(waitForRendering(icon));
                const hold = grabImage(fixture);
                compare(hold.pixel(14, 14), percentage > 0 ? "#ffffff" : "#000000");
                compare(hold.pixel(23, 14), percentage === 100 ? "#ffffff" : "#000000");
            }
        }

        function test_custom_fill_leaves_outline_and_bolt_neutral() {
            const icon = createTemporaryObject(iconComponent, fixture, {
                x: 60,
                y: 60,
                scale: 4,
                transformOrigin: Item.TopLeft,
                available: true,
                charging: true,
                percentage: 100,
                fillColor: "#819b69"
            });
            verify(waitForRendering(icon));
            const image = grabImage(fixture);
            compare(image.pixel(88, 92), "#819b69");
            compare(image.pixel(116, 92), "#819b69");
            compare(image.pixel(136, 84), "#ffffff");
            compare(image.pixel(146, 94), "#ffffff");
            compare(image.pixel(137, 94), "#000000");
        }

        function test_charging_terminal_bolt_overlaps_unchanged_outline_and_keeps_level() {
            const icon = createTemporaryObject(iconComponent, fixture, {
                x: 60,
                y: 60,
                scale: 4,
                transformOrigin: Item.TopLeft,
                available: true,
                charging: true,
                percentage: 50
            });
            try {
                for (const background of ["#000000", "#0000ff"]) {
                    fixture.color = background;
                    verify(waitForRendering(icon));
                    const image = grabImage(fixture);
                    compare(image.pixel(137, 94), background, "halo cuts true transparency through body border");
                    compare(image.pixel(136, 84), "#ffffff", "right body outline remains outside overlay");
                    compare(image.pixel(88, 92), "#ffffff", "charging retains level fill");
                    compare(image.pixel(116, 92), background, "unfilled capacity remains transparent");
                    compare(image.pixel(146, 94), "#ffffff", "bolt overlays terminal");
                    const outline = findChild(icon, "batteryOutline");
                    outline.parent.opacity = 0;
                    verify(waitForRendering(icon));
                    const boltOnly = grabImage(fixture);
                    compare(boltOnly.pixel(139, 98), "#ffffff", "only bolt shoulder overlaps body edge");
                    outline.parent.opacity = 1;
                    icon.charging = false;
                    verify(waitForRendering(icon));
                    const normal = grabImage(fixture);
                    compare(normal.pixel(137, 94), "#ffffff", "halo sample lies on original body border");
                    for (const point of [[70, 74], [136, 74], [137, 78], [136, 84], [70, 116]])
                        compare(image.pixel(point[0], point[1]), normal.pixel(point[0], point[1]), "normal outline and rounded corners preserved outside overlay");
                    icon.charging = true;
                    function boltWidth(y) {
                        let pixels = 0;
                        for (let x = 132; x < 164; x++)
                            if (boltOnly.red(x, 60 + y * 4) > 128)
                                pixels++;
                        return pixels;
                    }
                    verify(boltWidth(9.5) >= 20, "compact broad shoulder spans at least 5 logical pixels");
                    verify(boltWidth(9.5) > boltWidth(5.5), "middle wider than upper tip");
                    verify(boltWidth(9.5) > boltWidth(12.5), "middle wider than lower tip");
                    let left = 200, right = -1, top = 160, bottom = -1;
                    for (let y = 60; y < 132; y++)
                        for (let x = 60; x < 164; x++)
                            if (boltOnly.red(x, y) > 128) {
                                left = Math.min(left, x);
                                right = Math.max(right, x);
                                top = Math.min(top, y);
                                bottom = Math.max(bottom, y);
                            }
                    fuzzyCompare(left, 134, 1, "shoulder overlaps body by only 1.5px");
                    fuzzyCompare(right, 163, 1, "bolt stays in fixed 26px envelope");
                    fuzzyCompare(top, 79, 1, "top tip inset from body top");
                    fuzzyCompare(bottom, 112, 1, "bottom tip inset from body bottom");
                    verify(findChild(icon, "batteryCharging").visible);
                    verify(findChild(icon, "batteryFill").visible);
                    icon.percentage = 100;
                    verify(waitForRendering(icon));
                    const full = grabImage(fixture);
                    compare(full.pixel(116, 92), "#ffffff", "charging fill tracks percentage");
                    compare(full.pixel(137, 94), background, "full charge preserves transparent halo through border");
                    icon.percentage = 50;
                }
            } finally {
                fixture.color = "black";
            }
        }
    }
}

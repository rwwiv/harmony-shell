import QtQuick
import QtTest
import ".."
import "../AudioIcons.js" as AudioIcons

Rectangle {
    id: fixture
    width: 64
    height: 64
    color: "black"
    Component {
        id: audioComponent
        AudioIcon {
            x: 8
            y: 8
            microphone: true
            profile: "ripple"
        }
    }
    Component {
        id: customComponent
        CustomIcon {}
    }
    Component {
        id: sessionRowComponent
        SessionActionRow {
            actionId: "session.shutdown"
            text: "Shut down"
        }
    }
    Component {
        id: utilityComponent
        UtilityIcon {
            x: 8
            y: 8
        }
    }

    TestCase {
        name: "CustomIcon"
        when: windowShown

        function test_bell_uses_revision_paths_and_absolute_stroke_at_each_size() {
            const icon = createTemporaryObject(customComponent, fixture, {kind: "bell", x: 8, y: 8});
            const shape = findChild(icon, "customIconShape");
            const stroke = findChild(icon, "customIconStroke");
            compare(icon.box, 24);
            compare(stroke.pathElements[0].path, "M10.268 21a2 2 0 0 0 3.464 0 M3.262 15.326A1 1 0 0 0 4 17h16a1 1 0 0 0 .74-1.673C19.41 13.956 18 12.499 18 8A6 6 0 0 0 6 8c0 4.499-1.411 5.956-2.738 7.326");
            for (const size of [16, 24, 32]) {
                icon.width = icon.height = size;
                fuzzyCompare(shape.scale, size / 24, 0.000001);
                fuzzyCompare(stroke.strokeWidth * shape.scale, 1.5, 0.000001);
                verify(waitForRendering(icon));
                const image = grabImage(icon);
                verify(brightest(image) > 180, "bell draws real outline ink at " + size);
                let left = size, right = -1, top = size, bottom = -1;
                for (let y = 0; y < size; ++y)
                    for (let x = 0; x < size; ++x)
                        if (image.red(x, y) > 32) {
                            left = Math.min(left, x); right = Math.max(right, x);
                            top = Math.min(top, y); bottom = Math.max(bottom, y);
                        }
                verify(left >= Math.floor(3 * size / 24 - 0.75));
                verify(right <= Math.ceil(21 * size / 24 + 0.75));
                verify(top >= Math.floor(2 * size / 24 - 0.75));
                verify(bottom <= Math.ceil(22 * size / 24 + 0.75));
                verify(right - left > size / 2 && bottom - top > size / 2);
            }
        }

        function test_shared_stroke_box_and_paths_data() {
            return ["microphone", "unknown", "up", "down", "left", "right", "check", "search", "power", "lock", "sleep", "logout", "restart"].map(kind => ({tag: kind, kind: kind}));
        }

        function test_shared_stroke_box_and_paths(data) {
            const icon = createTemporaryObject(customComponent, fixture, {kind: data.kind});
            const expectedBox = data.kind === "unknown" ? 18 : 16;
            const expectedWeight = ["microphone", "unknown"].includes(data.kind) ? 1.25 : 1.5;
            const shape = findChild(icon, "customIconShape");
            const path = findChild(icon, "customIconStroke");
            compare(icon.strokeWidth, expectedWeight);
            compare(path.strokeWidth, expectedWeight);
            compare(path.fillColor, Qt.color("transparent"));
            verify(path.pathElements[0].path.length > 0);
            compare(icon.box, expectedBox);
            compare(shape.width, expectedBox);
            compare(shape.height, expectedBox);
            fuzzyCompare(shape.scale, 16 / expectedBox, 0.00001);
            icon.width = 32;
            icon.height = 24;
            fuzzyCompare(shape.scale, 24 / expectedBox, 0.00001);
            icon.strokeWidth = 2;
            compare(path.strokeWidth, 2);
            verify(waitForRendering(icon));
            verify(brightest(grabImage(icon)) > 180, data.kind + " draws native Shape ink");
        }

        function test_shutdown_uses_shared_power_at_its_existing_weight() {
            const icon = createTemporaryObject(customComponent, fixture, {kind: "power"});
            const row = createTemporaryObject(sessionRowComponent, fixture);
            const power = findChild(row, "sessionPowerGlyph");
            verify(power.visible);
            compare(power.kind, "power");
            compare(power.strokeWidth, 1.25);
            const path = findChild(power, "customIconStroke");
            compare(path.pathElements[0].path, "M8 1 V8 M4 3 A6 6 0 1 0 12 3");
            compare(path.pathElements[0].path, findChild(icon, "customIconStroke").pathElements[0].path);
            for (const action of ["session.lock", "session.suspend", "session.logout", "session.restart"]) {
                row.actionId = action;
                verify(power.visible, action + " uses the same CustomIcon instance");
                compare(power.kind, action === "session.suspend" ? "sleep" : action.slice(8));
                const stroke = findChild(power, "customIconStroke");
                compare(stroke.strokeWidth, 1.25);
                compare(stroke.fillColor, Qt.color("transparent"));
                verify(stroke.pathElements[0].path.length > 0);
            }
        }

        function brightest(image) {
            let value = 0;
            for (let y = 0; y < image.height; y++)
                for (let x = 0; x < image.width; x++)
                    value = Math.max(value, image.red(x, y));
            return value;
        }

        function test_microphone_mute_has_visible_vector_slash() {
            const icon = createTemporaryObject(audioComponent, fixture, {
                fontFamily: ""
            });
            verify(waitForRendering(icon));
            const open = grabImage(icon);
            verify(brightest(open) > 180);
            // Artwork translated down 1px to center its 15px ink box.
            verify(open.red(8, 2) > 100, "capsule retains its top extent");
            verify(open.red(5, 6) > 50 && open.red(10, 6) > 50, "5px capsule stays symmetric");
            verify(open.red(8, 10) > 100, "taller capsule extends down toward the support");
            // The capsule center must be solid, not merely an outlined rim.
            for (let y = 5; y < 8; y++)
                verify(open.red(8, y) > 180);
            icon.muted = true;
            verify(waitForRendering(icon));
            const muted = grabImage(icon);
            verify(muted.red(7, 7) < open.red(7, 7), "mute clears space beside the slash");
            let added = 0;
            for (let y = 0; y < muted.height; y++)
                for (let x = 0; x < muted.width; x++)
                    if (muted.red(x, y) > open.red(x, y) + 50)
                        added++;
            verify(added > 8);
            verify(!findChild(icon, "audioGlyph").visible);
            icon.profile = "waybar";
            verify(findChild(icon, "audioGlyph").visible);
            verify(!findChild(icon, "microphoneVector").visible);
            compare(findChild(icon, "audioGlyph").text, AudioIcons.glyph(true, true, 0, "waybar"));
        }

        function test_head_and_mount_keep_clearance_on_both_sides() {
            const icon = createTemporaryObject(audioComponent, fixture, {
                width: 48,
                height: 48
            });
            verify(waitForRendering(icon));
            const image = grabImage(fixture);
            // Sample enlarged artwork so the subpixel gap is measurable.
            verify(image.red(20, 35) > 100, "left mount is present");
            verify(image.red(43, 35) > 100, "right mount is present");
            compare(image.red(23, 33), 0, "left clearance is transparent");
            compare(image.red(40, 33), 0, "right clearance is transparent");
            verify(image.red(26, 30) > 180, "head remains filled");
        }

        function test_utility_custom_shapes_render_without_fonts_data() {
            return [
                {
                    tag: "up",
                    kind: "up"
                },
                {
                    tag: "down",
                    kind: "down"
                },
                {
                    tag: "check",
                    kind: "check"
                }
            ];
        }

        function test_utility_custom_shapes_render_without_fonts(data) {
            const icon = createTemporaryObject(utilityComponent, fixture, {
                profile: "ripple",
                kind: data.kind,
                fontFamily: "",
                text: ""
            });
            verify(waitForRendering(icon));
            verify(brightest(grabImage(icon)) > 180);
            verify(!findChild(icon, "utilityGlyph").visible);
            compare(icon.resolvedFontFamily, "QML vector");
            icon.color = "#4a4a4a";
            verify(waitForRendering(icon));
            const brightness = brightest(grabImage(icon));
            verify(brightness > 50 && brightness <= 74);
        }

        function test_native_utilities_keep_profile_glyphs() {
            const icon = createTemporaryObject(utilityComponent, fixture);
            for (const profile of AudioIcons.availableProfiles.filter(p => p !== "ripple")) {
                icon.profile = profile;
                for (const kind of ["up", "down", "check"]) {
                    icon.kind = kind;
                    const glyph = findChild(icon, "utilityGlyph");
                    verify(glyph.visible);
                    verify(!findChild(icon, "utilityVector").visible);
                    compare(glyph.text, AudioIcons.utility(kind, profile));
                    compare(glyph.fontFamily, AudioIcons.fontFamily(profile));
                    compare(glyph.fontAxes, AudioIcons.axes(profile));
                }
            }
        }
    }
}

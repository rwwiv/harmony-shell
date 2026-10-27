import QtQuick
import QtQuick.Shapes
import QtTest
import ".."
import "../assets/icons" as Icons
import "../assets/icons/HeavyArtwork.js" as Artwork

Rectangle {
    id: stage
    width: 240
    height: 240
    color: "#172943"

    Component { id: network; NetworkIcon {} }
    Component { id: bluetooth; BluetoothIcon {} }
    Component { id: vpn; VpnIcon {} }
    Component { id: battery; BatteryIcon { width: 26; height: 18 } }
    Component { id: audio; AudioButtonView { animationsEnabled: false; shadowEnabled: false } }
    Component { id: dnd; DndIcon {} }
    Component { id: idle; IdleIcon {} }

    TestCase {
        name: "LevelGlyphs"
        when: windowShown

        function cleanup() {
            Icons.IconStyle.heavy = false;
        }

        function descendants(item) {
            let result = [];
            for (const child of item.children || [])
                result = result.concat([child], descendants(child));
            return result;
        }

        function unknowns(item) {
            return descendants(item).filter(child => child.kind === "unknown" && findChild(child, "customIconShape"));
        }

        function test_unknown_uses_actual_shared_path_data() {
            return [
                {tag: "network", factory: network},
                {tag: "bluetooth", factory: bluetooth},
                {tag: "vpn", factory: vpn},
                {tag: "speaker", factory: audio, props: {available: false}},
                {tag: "microphone", factory: audio, props: {available: false, microphone: true}},
                {tag: "battery", factory: battery},
                {tag: "dnd", factory: dnd},
                {tag: "idle", factory: idle}
            ];
        }

        function test_unknown_uses_actual_shared_path(data) {
            const icon = createTemporaryObject(data.factory, stage, data.props || {});
            verify(icon);
            tryCompare(unknowns(icon)[0], "visible", true);
            const shared = unknowns(icon);
            compare(shared.length, 1);
            const mark = shared[0];
            compare(mark.width, 18);
            compare(mark.height, 18);
            compare(mark.strokeWidth, 1.25);
            const stroke = findChild(mark, "customIconStroke");
            compare(stroke.pathElements[0].path, "M 6.5,5 C 6.5,1.5 12,1.5 12,5 C 12,7 9,7 9,10 M 9,13.5 L 9,14");
            compare(stroke.fillColor.a, 0);
            const center = mark.mapToItem(icon, 9, 9);
            if (data.tag === "battery") {
                compare(mark.scale, 0.72);
                compare(center, Qt.point(11, 9));
                fuzzyCompare(mark.mapToItem(icon, 18, 9).x - center.x, 6.48, 0.0001);
            } else {
                compare(mark.scale, 1);
                const slot = icon.loadedContent || icon;
                compare(mark.mapToItem(slot, 9, 9), Qt.point(slot.width / 2, slot.height / 2));
            }
            verify(!descendants(icon).some(child => child.visible && child.text === "?"), "no visible font question mark in ripple");
            verify(waitForRendering(icon));
            const painted = grabImage(stage);
            mark.opacity = 0;
            verify(waitForRendering(icon));
            verify(!grabImage(stage).equals(painted), "the shared unknown path contributes actual visible ink");
            mark.opacity = 1;
            if (data.tag !== "dnd" && data.tag !== "idle") {
                icon.iconProfile = "waybar";
                compare(mark.visible, false);
                verify(descendants(icon).some(child => child.visible && child.text === "?"), "font unknown stays font");
            }
            Icons.IconStyle.heavy = true;
            compare(mark.visible, false);
            verify(descendants(icon).some(child => child.objectName === "heavyIcon" && child.visible), "heavy keeps its own family");
        }

        function test_audio_error_stays_text_and_switch_unknown_stays_value() {
            const icon = createTemporaryObject(audio, stage, {available: false, actionError: "Failed"});
            verify(waitForRendering(icon));
            compare(unknowns(icon)[0].visible, false);
            verify(descendants(icon).some(child => child.visible && child.text === "!"));
            const control = Qt.createQmlObject('import QtQuick; import "../components"; PopupSwitch { value: null }', stage);
            verify(descendants(control).some(child => child.visible && child.text === "?"));
            control.destroy();
        }

        function test_heavy_contours_use_inset_outline_without_dim() {
            for (let n = 0; n <= 3; n++) {
                const contours = Artwork.contours("wifi-" + n);
                compare(contours.length, 3);
                for (let i = 0; i < 3; i++) {
                    compare(!!contours[i].outline, n < 3 - i);
                    compare(contours[i].dim, undefined);
                    compare(contours[i].d, n < 3 - i ? Artwork.wifiOutline[i] : Artwork.wifi[i]);
                }
            }
            compare(Artwork.contours("ethernet-disconnected")[0].dim, true);
        }

        function test_all_counts_render_hollow_in_same_ink_data() {
            const rows = [];
            for (const heavy of [false, true])
                for (const ground of ["#172943", "#865336", "#626d52"])
                    rows.push({tag: heavy + "/" + ground, heavy: heavy, ground: ground});
            return rows;
        }

        function test_all_counts_render_hollow_in_same_ink(data) {
            Icons.IconStyle.heavy = data.heavy;
            stage.color = data.ground;
            const icon = createTemporaryObject(network, stage, {x: 24, y: 32, scale: 8, transformOrigin: Item.TopLeft});
            const images = [];
            for (let n = 0; n <= 3; n++) {
                icon.networkState = {available: true, kind: "wifi", connected: n > 0, signal: [0, 10, 50, 90][n]};
                compare(icon.waves, n);
                verify(waitForRendering(icon));
                const image = grabImage(stage);
                for (const previous of images)
                    verify(!image.equals(previous), "each band count has distinct rendered paint");
                images.push(image);
                const heavyIcon = findChild(icon, "heavyIcon");
                const shapes = descendants(data.heavy ? heavyIcon : icon).filter(child => child instanceof Shape && child.visible);
                let paths = [];
                for (const shape of shapes)
                    for (const child of shape.data)
                        if (child instanceof ShapePath)
                            paths.push(child);
                for (const shape of shapes)
                    compare(shape.opacity, 1);
                compare(paths.length, 3);
                for (let i = 0; i < 3; i++) {
                    const unlit = n < 3 - i;
                    compare(paths[i].strokeWidth, unlit ? 0.75 : 0);
                    compare(paths[i].fillColor.a, unlit ? 0 : 1);
                    if (unlit) {
                        compare(paths[i].strokeColor, icon.color);
                        compare(paths[i].strokeColor.a, 1);
                        if (data.heavy) {
                            compare(paths[i].joinStyle, ShapePath.MiterJoin);
                            compare(paths[i].miterLimit, 4);
                        }
                    }
                    // 8x fixture makes even the hairline counter wider than 3px.
                    const point = data.heavy ? heavyIcon.mapToItem(stage, 11, [5.1, 9.6, 14.5][i]) : icon.mapToItem(stage, 10, [3.25, 7.25, 12][i]);
                    const delta = Math.abs(image.red(Math.floor(point.x), Math.floor(point.y)) - image.red(2, 2));
                    verify(unlit ? delta < 3 : delta > 30, "counter exposes this render's ground iff unlit: " + i + "/" + n + " delta=" + delta);
                }
            }
            // The empty ripple's ink stays within the full ripple's silhouette.
            // Ignore only low-coverage antialiasing on the shared contour edge.
            for (let y = 0; y < images[0].height; y++)
                for (let x = 0; x < images[0].width; x++)
                    if (images[0].red(x, y) - images[0].red(2, 2) > 25)
                        verify(images[3].red(x, y) - images[3].red(2, 2) > 15, "outline stays inside filled silhouette at " + x + "," + y);
        }
    }
}

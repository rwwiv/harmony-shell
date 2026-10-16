import QtQuick
import QtTest
import ".."
import "../components" as Shared
import "../components/PopupPalette.js" as Palette

Rectangle {
    id: fixture
    width: 400
    height: 400
    color: "#283647"

    Component {
        id: badgeFactory
        BarAttentionDot {
            x: 40
            y: 100
            width: 32
            height: 32
            inkBox: Qt.rect(8, 8, 16, 16)
            transformOrigin: Item.TopLeft
            Rectangle {
                objectName: "fixtureGlyph"
                anchors.fill: parent
                color: "white"
            }
        }
    }

    TestCase {
        name: "BarAttentionDot"
        when: windowShown

        function init() {
            failOnWarning(/.*/);
        }
        function cleanup() {
            Shared.PopupStyle.palette = Palette.defaults();
        }
        function test_default_content_mask_geometry_and_palette() {
            const badge = createTemporaryObject(badgeFactory, fixture);
            verify(badge);
            const ink = findChild(badge, "attentionInk");
            const halo = findChild(badge, "attentionHalo");
            const dot = findChild(badge, "attentionDot");
            compare(findChild(badge, "fixtureGlyph").parent, ink);
            verify(!badge.active && !ink.layer.enabled && !halo.layer.enabled && !dot.visible);
            compare(ink.layer.textureSize, Qt.size(badge.width * 4, badge.height * 4));
            compare(halo.layer.textureSize, ink.layer.textureSize);
            const mask = halo.children[0];
            compare(mask.width, 6.2);
            compare(mask.height, 6.2);
            compare(mask.radius, 3.1);
            compare(mask.color, Qt.color("white"));
            verify(!halo.visible);
            badge.active = true;
            verify(ink.layer.enabled && halo.layer.enabled && dot.visible);
            const effect = createTemporaryObject(ink.layer.effect, fixture);
            verify(effect);
            verify(!effect.autoPaddingEnabled && effect.maskEnabled && effect.maskInverted);
            compare(effect.maskThresholdMin, 0.5);
            compare(effect.maskSpreadAtMin, 1);
            compare(effect.maskSource, halo);
            compare(dot.width, 5);
            compare(dot.height, 5);
            compare(dot.radius, 2.5);
            compare(dot.x + dot.width / 2, 24);
            compare(dot.y + dot.height / 2, 8);
            compare(mask.x + mask.width / 2, 24);
            compare(mask.y + mask.height / 2, 8);
            compare(dot.color, Shared.PopupStyle.attention);
            const palette = JSON.parse(JSON.stringify(Palette.defaults()));
            palette.attention.color = "#6099C0";
            Shared.PopupStyle.palette = palette;
            compare(dot.color, Qt.color("#6099C0"));
            compare(badge.width, 32);
            compare(badge.height, 32);
            verify(!badge.clip);
            badge.inkBox = Qt.rect(2, 4, 12, 14);
            compare(dot.x + dot.width / 2, 14);
            compare(dot.y + dot.height / 2, 4);
            badge.active = false;
            verify(!ink.layer.enabled && !halo.layer.enabled && !dot.visible);
        }
        function average(image, x, y, channel) {
            let sum = 0;
            for (let dy = 0; dy < 2; ++dy)
                for (let dx = 0; dx < 2; ++dx)
                    sum += image[channel](x + dx, y + dy);
            return sum / 4;
        }
        function test_halo_subtracts_alpha_and_inactive_restores_ink() {
            const badge = createTemporaryObject(badgeFactory, fixture, {
                scale: 10
            });
            const dot = findChild(badge, "attentionDot");
            for (const backdrop of ["#283647", "#f1b893"]) {
                fixture.color = backdrop;
                badge.active = false;
                wait(40);
                const plain = grabImage(fixture);
                badge.active = true;
                wait(40);
                const marked = grabImage(fixture);
                const center = dot.mapToItem(fixture, 2.5, 2.5);
                // Enlarging makes the 0.6px alpha hole measurable, not a painted patch.
                for (const channel of ["red", "green", "blue"]) {
                    const hole = average(marked, center.x - 29, center.y, channel);
                    const background = average(marked, 4, 4, channel);
                    verify(Math.abs(hole - background) < 12, channel + " halo exposes the current backdrop");
                    verify(average(plain, center.x - 29, center.y, channel) > hole + 3);
                }
                compare(marked.pixel(center.x, center.y), String(Shared.PopupStyle.attention));
                compare(marked.pixel(80, 300), plain.pixel(80, 300), "outside the halo the glyph remains opaque");
                badge.active = false;
                wait(40);
                verify(grabImage(fixture).equals(plain), "clearing restores the original unlayered ink");
            }
        }
    }
}

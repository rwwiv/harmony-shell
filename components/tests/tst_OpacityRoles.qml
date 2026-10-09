pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".." as Shared
import "../PopupPalette.js" as Palette
import "../PanelStyle.js" as Style

TestCase {
    id: tests
    name: "OpacityRoles"
    when: windowShown
    visible: true
    width: 400
    height: 320

    Component {
        id: paintFactory
        Item {
            width: 300
            height: 180
            property alias surface: surface
            property alias command: command
            property alias label: label
            property alias icon: icon
            Rectangle {
                anchors.fill: parent
                color: "black"
            }
            Shared.PopupSurface {
                id: surface
                anchors.fill: parent
            }
            Text {
                id: label
                x: 16
                y: 16
                text: "Readable content"
                font.pixelSize: 18
                color: Shared.PopupStyle.foreground
            }
            Rectangle {
                id: icon
                x: 260
                y: 20
                width: 16
                height: 16
                color: Shared.PopupStyle.foreground
            }
            Shared.PopupCommand {
                id: command
                x: 16
                y: 60
                width: 260
                text: "Command"
                animationsEnabled: false
            }
        }
    }
    Component {
        id: choiceFactory
        Item {
            width: 240
            height: 40
            property alias popup: popup
            Shared.ChoiceDropdown {
                id: popup
                trigger: parent
                host: tests
                list: Shared.PopupChoiceList {
                    model: ["First", "Second"]
                    delegate: Shared.PopupChoiceRow {
                        required property string modelData
                        width: 240
                        text: modelData
                    }
                }
            }
        }
    }
    function cleanup() {
        Shared.PopupStyle.palette = Palette.defaults();
    }
    function test_default_popup_choice_background_and_content() {
        compare(Style.popupSurfaceOpacity, 0.96);
        fuzzyCompare(Style.popupSurface.a, 0.96, 1 / 255);
        compare(Palette.defaults().surface.opacity, 0.96);
        compare(Palette.defaults().list.opacity, 0.60);
        compare(Palette.defaults().button.opacity, 1);
        const paint = createTemporaryObject(paintFactory, tests);
        fuzzyCompare(paint.surface.color.a, 0.96, 1 / 255);
        const trigger = createTemporaryObject(choiceFactory, tests);
        trigger.popup.animationsEnabled = false;
        trigger.popup.open();
        tryCompare(trigger.popup, "opened", true);
        fuzzyCompare(trigger.popup.inputSurface.color.a, 0.96, 1 / 255);
        compare(trigger.popup.opacity, 1);
        compare(trigger.popup.list.opacity, 1);
        tryVerify(() => trigger.popup.list.itemAtIndex(0) !== null);
        compare(trigger.popup.list.itemAtIndex(0).label.color.a, 1);
        trigger.popup.close();
    }
    function test_surface_alpha_never_dims_settled_content_data() {
        return [0, 0.60, 0.90, 0.96, 1].map(alpha => ({
                    tag: String(alpha),
                    alpha: alpha
                }));
    }
    function test_surface_alpha_never_dims_settled_content(data) {
        const palette = JSON.parse(JSON.stringify(Palette.defaults()));
        palette.surface.opacity = data.alpha;
        palette.list.opacity = 0;
        palette.button.opacity = 0.4;
        Shared.PopupStyle.palette = palette;
        const paint = createTemporaryObject(paintFactory, tests);
        verify(waitForRendering(paint));
        compare(paint.opacity, 1);
        compare(paint.surface.opacity, 1);
        fuzzyCompare(paint.surface.color.a, data.alpha, 1 / 255);
        compare(paint.command.opacity, 1);
        compare(paint.command.contentItem.opacity, 1);
        compare(paint.command.label.opacity, 1);
        compare(paint.command.label.color.a, 1);
        fuzzyCompare(paint.command.background.color.a, 0.4, 1 / 255);
        compare(paint.label.color.a, 1);
        compare(paint.icon.color.a, 1);
        compare(Shared.PopupStyle.listFill.a, 0);
        compare(Shared.PopupStyle.sessionSurface.a, 1);
        fuzzyCompare(Shared.PopupStyle.osdSurface.a, 0.75, 1 / 255);
        const raster = grabImage(paint);
        fuzzyCompare(raster.pixel(150, 150), Qt.tint("black", paint.surface.color), 1 / 255);
        fuzzyCompare(raster.pixel(268, 28), Shared.PopupStyle.foreground, 1 / 255);
        let maxGlyphRed = 0;
        for (let y = 18; y < 40; ++y)
            for (let x = 16; x < 180; ++x)
                maxGlyphRed = Math.max(maxGlyphRed, raster.pixel(x, y).r);
        fuzzyCompare(maxGlyphRed, Shared.PopupStyle.foreground.r, 1 / 255, "Glyph interiors retain full foreground; antialiased edges blend normally");
    }
    function test_choice_reveal_has_no_compounded_content_fade_data() {
        return [
            {
                tag: "down",
                y: 0
            },
            {
                tag: "up",
                y: 260
            }
        ];
    }
    function test_choice_reveal_has_no_compounded_content_fade(data) {
        const trigger = createTemporaryObject(choiceFactory, tests, {
            y: data.y
        });
        trigger.popup.open();
        tryVerify(() => trigger.popup.revealAmount > 0 && trigger.popup.revealAmount < 1);
        compare(trigger.popup.opacity, 1, "Directional clipping supplies motion without fading content again");
        const row = trigger.popup.list.itemAtIndex(0);
        verify(row);
        compare(row.opacity, 1);
        compare(row.label.opacity, 1);
        compare(row.label.color.a, 1);
        tryCompare(trigger.popup, "revealAmount", 1);
        compare(trigger.popup.opacity, 1);
        trigger.popup.close();
        trigger.popup.open();
        tryVerify(() => trigger.popup.revealAmount > 0 && trigger.popup.revealAmount < 1);
        trigger.popup.animationsEnabled = false;
        compare(trigger.popup.revealAmount, 1);
        compare(trigger.popup.opacity, 1);
        trigger.popup.close();
    }
}

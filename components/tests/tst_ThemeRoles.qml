import QtQuick
import QtTest
import ".." as Shared
import "../PopupPalette.js" as Palette

TestCase {
    id: fixture
    name: "ThemeRoles"
    when: windowShown
    visible: true
    width: 500
    height: 240

    Component {
        id: detailFactory
        Shared.PopupDetailCommand {
            text: "Details"
            animationsEnabled: false
        }
    }
    Component {
        id: ordinaryFactory
        Shared.PopupCommand {
            width: 200
            text: "Ordinary"
            animationsEnabled: false
        }
    }
    Component {
        id: sliderFactory
        Shared.VolumeSlider {
            width: 200
            height: 40
            appearance: "rounded"
            value: 0.65
        }
    }
    SignalSpy {
        id: clicks
        signalName: "clicked"
    }
    function cleanup() {
        Shared.PopupStyle.palette = Palette.defaults();
        Shared.PopupStyle.roundedCorners = true;
    }
    function test_modes_have_neutral_inverse_without_accent() {
        compare(Shared.PopupStyle.accentEnabled, true);
        compare(Shared.PopupStyle.activeBackground, Qt.color("#B77E64"));
        const neutral = JSON.parse(JSON.stringify(Palette.defaults()));
        neutral.accent.enabled = false;
        Shared.PopupStyle.palette = neutral;
        compare(Shared.PopupStyle.accentEnabled, false);
        compare(Shared.PopupStyle.activeBackground, Qt.color("#D1D4D1"));
        fuzzyCompare(Shared.PopupStyle.activeForeground, Qt.color("#1C1917"), 1 / 255);
        verify(!Qt.colorEqual(Shared.PopupStyle.modeBackground(true), Shared.PopupStyle.modeBackground(false)));
        const palette = JSON.parse(JSON.stringify(Palette.defaults()));
        palette.accent.enabled = true;
        palette.accent.color = "#6099C0";
        palette.accent.foreground = "#1C1917";
        Shared.PopupStyle.palette = palette;
        compare(Shared.PopupStyle.modeBackground(true), Qt.color("#6099C0"));
        compare(Shared.PopupStyle.modeForeground(true), Qt.color("#1C1917"));
    }
    function test_live_text_and_focus_palette_keeps_controls() {
        const command = createTemporaryObject(ordinaryFactory, fixture);
        verify(waitForRendering(command));
        command.flat = true;
        command.forceActiveFocus(Qt.TabFocusReason);
        const geometry = Qt.size(command.width, command.height);
        const palette = JSON.parse(JSON.stringify(Palette.defaults()));
        palette.text.foreground = "#6099C0";
        palette.text.secondary = "#66A5AD";
        palette.text.disabled = "#403833";
        palette.text.error = "#E8838F";
        Shared.PopupStyle.palette = palette;
        compare(command.textColor, Shared.PopupStyle.quietHoverText);
        compare(command.background.color, Shared.PopupStyle.translucent("#6099C0", 0.03));
        compare(Shared.PopupStyle.secondary, Qt.color("#66A5AD"));
        compare(Shared.PopupStyle.error, Qt.color("#E8838F"));
        command.enabled = false;
        compare(command.label.color, Qt.color("#403833"));
        compare(Qt.size(command.width, command.height), geometry);
    }
    function test_detail_target_paint_font_fit_and_activation() {
        const detail = createTemporaryObject(detailFactory, fixture);
        const next = createTemporaryObject(detailFactory, fixture, {
            text: "Pair device"
        });
        verify(waitForRendering(detail));
        next.x = detail.width + 4;
        compare(detail.height, 32);
        compare(detail.background.height, 28);
        compare(detail.background.y, 2);
        compare(detail.background.radius, 14);
        compare(detail.font.pixelSize, 14);
        compare(detail.leftPadding, 10);
        compare(detail.width, detail.label.implicitWidth + 20);
        verify(detail.label.height <= detail.background.height);
        verify(detail.background.x + detail.background.width <= next.x + next.background.x);
        detail.forceActiveFocus(Qt.TabFocusReason);
        clicks.target = detail;
        clicks.clear();
        keyClick(Qt.Key_Return);
        keyClick(Qt.Key_Space);
        compare(clicks.count, 2);
        mousePress(detail, detail.width / 2, detail.height / 2);
        verify(detail.down);
        mouseRelease(detail, detail.width / 2, detail.height / 2);
        compare(clicks.count, 3);
        Shared.PopupStyle.roundedCorners = false;
        compare(detail.background.radius, 0);
        compare(detail.height, 32);
        compare(detail.background.height, 28);
        const ordinary = createTemporaryObject(ordinaryFactory, fixture, {
            y: 80
        });
        compare(ordinary.height, 40);
        compare(ordinary.background.height, 40);
        Shared.PopupStyle.roundedCorners = true;
        compare(ordinary.background.radius, 4);
    }
    function test_rounded_slider_thumb_independent_of_containers() {
        const slider = createTemporaryObject(sliderFactory, fixture);
        verify(waitForRendering(slider));
        for (const rounded of [false, true]) {
            Shared.PopupStyle.roundedCorners = rounded;
            compare(slider.handle.width, 18);
            compare(slider.handle.height, 14);
            compare(slider.handle.radius, 7);
            compare(slider.background.radius, 2);
            verify(slider.handle.x >= 0);
            verify(slider.handle.x + slider.handle.width <= slider.width);
            compare(slider.value, 0.65);
        }
    }
}

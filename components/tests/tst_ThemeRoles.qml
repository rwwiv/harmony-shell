import QtQuick
import QtTest
import ".." as Shared
import "../PopupPalette.js" as Palette
import "../PanelStyle.js" as Style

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
    function test_priority_attention_and_neutral_focus_roles() {
        compare(Shared.PopupStyle.priorityFill, Qt.color("#5F5953"));
        compare(Shared.PopupStyle.priorityHover, Qt.color("#69635C"));
        compare(Shared.PopupStyle.priorityPressed, Qt.color("#746D66"));
        compare(Shared.PopupStyle.attention, Qt.color("#F07083"));
        compare(Shared.PopupStyle.error, Qt.color("#DE6E7C"));
        compare(Style.focusRingColor, Qt.rgba(238 / 255, 241 / 255, 238 / 255, 0.78));
        compare(Style.focusRingWidth, 2);
        compare(Style.focusRingOffset, 2);
        const palette = JSON.parse(JSON.stringify(Palette.defaults()));
        palette.attention.color = "#6099C0";
        palette.button.priority = "#667788";
        palette.button.priorityHover = "#778899";
        palette.button.priorityPressed = "#8899AA";
        Shared.PopupStyle.palette = palette;
        compare(Shared.PopupStyle.attention, Qt.color("#6099C0"));
        compare(Shared.PopupStyle.priorityFill, Qt.color("#667788"));
        compare(Shared.PopupStyle.priorityHover, Qt.color("#778899"));
        compare(Shared.PopupStyle.priorityPressed, Qt.color("#8899AA"));
        compare(Style.focusRingColor, Qt.rgba(238 / 255, 241 / 255, 238 / 255, 0.78));
    }
    function test_text_and_spacing_jobs_match_shared_contract() {
        compare(Style.identitySize, 18);
        compare(Style.identitySize, Style.popupCompactHeaderTextSize);
        compare(Style.contentSize, 15);
        compare(Style.contentSize, Style.primarySize);
        compare(Style.quietSize, 13);
        compare(Style.quietSize, Style.secondarySize);
        compare(Style.groupHeadingSize, 13);
        compare(Style.groupHeadingWeight, 600);
        compare(Style.groupHeadingWeight, Font.DemiBold);
        compare(Style.contentWeight, 400);
        compare(Style.quietWeight, 400);
        compare(Style.contentWeight, Font.Normal);
        compare(Style.quietWeight, Font.Normal);
        compare(Style.spaceAttached, 4);
        compare(Style.spaceRelated, 8);
        compare(Style.spaceGroup, 16);
        compare(Style.spaceDivided, 16);
    }
    function test_heading_content_and_quiet_differ_by_two_signals() {
        const roles = [
            {
                size: Style.groupHeadingSize,
                weight: Style.groupHeadingWeight,
                ink: Shared.PopupStyle.foreground
            },
            {
                size: Style.contentSize,
                weight: Style.contentWeight,
                ink: Shared.PopupStyle.foreground
            },
            {
                size: Style.quietSize,
                weight: Style.quietWeight,
                ink: Shared.PopupStyle.secondary
            }
        ];
        for (let i = 0; i < roles.length; i++) {
            for (let j = i + 1; j < roles.length; j++) {
                const differences = Number(roles[i].size !== roles[j].size) + Number(roles[i].weight !== roles[j].weight) + Number(!Qt.colorEqual(roles[i].ink, roles[j].ink));
                verify(differences >= 2, "Text roles " + i + " and " + j + " need two signals");
            }
        }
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
        compare(detail.font.pixelSize, 13);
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

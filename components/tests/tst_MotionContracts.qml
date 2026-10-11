pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".." as Shared
import "../PopupPalette.js" as Palette
import "../ColorMix.js" as Colors
import "../PanelStyle.js" as Style

TestCase {
    id: testCase
    name: "MotionContracts"
    when: windowShown
    visible: true
    width: 500
    height: 400
    Component {
        id: rowFactory
        Shared.PopupActionRow {
            width: 200
            text: "Choice"
            selectionIndicator: true
        }
    }
    Component {
        id: sliderFactory
        Shared.VolumeSlider {
            width: 200
            height: 40
            value: 0.3
        }
    }
    Component {
        id: entranceFactory
        Shared.SurfaceEntrance {}
    }
    Component {
        id: dropdownFactory
        Shared.FloatingDropdown {
            trigger: triggerButton
            host: testCase
            contentItem: Item {
                implicitHeight: 100
            }
        }
    }
    Shared.PopupActionRow {
        id: triggerButton
        y: 220
        width: 200
        text: "Open"
    }
    function init() {
        mouseMove(testCase, 490, 390);
    }
    function cleanup() {
        Shared.PopupStyle.palette = Palette.defaults();
    }

    function test_motion_roles_keep_fast_feedback_and_native_entrances() {
        compare(Style.contentMotionDuration, 120);
        compare(Style.disclosureMotionDuration, 180);
        compare(Style.popupMotionDuration, 100);
        compare(Style.stateMotionDuration, 120);
        compare(Style.hoverMotionDuration, 80);
        compare(Style.pressMotionDuration, 40);
        compare(Style.settleMotionDuration, 180);
    }

    function test_presence_and_hold_timings_are_independent_of_motion() {
        compare(Style.pendingDelay, 200);
        compare(Style.tooltipDelay, 750);
        compare(Style.scrollIndicatorHold, 450);
        compare(Style.scrollEdgeFadeSize, 16);
    }

    function test_pointer_palette_updates_during_motion_and_live_disable_settles() {
        const row = createTemporaryObject(rowFactory, testCase);
        verify(waitForRendering(row));
        mouseMove(row, 20, 15);
        tryVerify(() => row.pointerMotion.hoverAmount > 0 && row.pointerMotion.hoverAmount < 1);
        const amount = row.pointerMotion.hoverAmount;
        const palette = Palette.defaults();
        const replacement = JSON.parse(JSON.stringify(palette));
        replacement.button.normal = "#102030";
        replacement.button.hover = "#8090a0";
        replacement.accent.enabled = false;
        Shared.PopupStyle.palette = replacement;
        compare(row.pointerMotion.hoverAmount, amount);
        compare(row.background.color, Colors.mix("#102030", "#8090a0", amount));
        row.animationsEnabled = false;
        compare(row.pointerMotion.hoverAmount, 1);
        compare(row.background.color, Qt.color("#8090a0"));
        mousePress(row, 20, 15);
        compare(row.background.color, Shared.PopupStyle.buttonPressed);
        mouseRelease(row, 20, 15);
    }
    function test_selection_keeps_label_and_semantics_immediate_and_reverses() {
        const row = createTemporaryObject(rowFactory, testCase);
        verify(waitForRendering(row));
        const mark = findChild(row, "selectionMark");
        const width = row.width;
        const labelX = row.label.x;
        row.selectionMarked = true;
        verify(row.selectionMarked);
        tryVerify(() => mark.opacity > 0 && mark.opacity < 1);
        row.selectionMarked = false;
        row.animationsEnabled = false;
        compare(mark.opacity, 0);
        row.selectionMarked = true;
        compare(mark.opacity, 1);
        compare(row.width, width);
        compare(row.label.x, labelX);
        compare(row.text, "Choice");
    }
    function test_slider_pointer_fades_but_value_focus_disabled_are_immediate() {
        const slider = createTemporaryObject(sliderFactory, testCase);
        verify(waitForRendering(slider));
        const resting = slider.fillColor;
        mouseMove(slider, 20, 20);
        verify(slider.hovered);
        verify(slider.fillColor !== Qt.lighter(slider.foreground, 1.08));
        slider.value = 0.8;
        compare(slider.position, 0.8);
        slider.forceActiveFocus(Qt.TabFocusReason);
        compare(slider.fillColor, Shared.PopupStyle.foreground);
        slider.enabled = false;
        compare(slider.fillColor, Shared.PopupStyle.disabledText);
        slider.animationsEnabled = false;
        slider.enabled = true;
        testCase.forceActiveFocus();
        mouseMove(testCase, 490, 390);
        compare(slider.fillColor, resting);
    }
    function test_dropdown_mid_enter_optout_and_close_are_synchronous() {
        const dropdown = createTemporaryObject(dropdownFactory, testCase);
        dropdown.open();
        tryVerify(() => dropdown.opacity > 0 && dropdown.opacity < 1);
        dropdown.animationsEnabled = false;
        compare(dropdown.opacity, 1);
        dropdown.close();
        verify(!dropdown.visible);
        dropdown.animationsEnabled = true;
        dropdown.open();
        dropdown.close();
        verify(!dropdown.visible);
        wait(150);
        verify(!dropdown.visible);
    }
    function test_action_surface_waits_for_mapping_and_cancels_without_retention() {
        const entrance = createTemporaryObject(entranceFactory, testCase);
        entrance.opened = true;
        compare(entrance.amount, 0);
        verify(entrance.pending);
        wait(150);
        compare(entrance.amount, 0);
        entrance.frameSubmitted();
        tryVerify(() => entrance.amount > 0 && entrance.amount < 1);
        entrance.animationsEnabled = false;
        compare(entrance.amount, 1);
        entrance.opened = false;
        compare(entrance.amount, 0);
        entrance.animationsEnabled = true;
        entrance.opened = true;
        entrance.opened = false;
        entrance.frameSubmitted();
        wait(150);
        compare(entrance.amount, 0);
        verify(!entrance.pending);
    }
}

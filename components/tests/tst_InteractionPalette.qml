pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".." as Shared
import "../PopupPalette.js" as Palette

TestCase {
    id: fixture
    name: "InteractionPalette"
    visible: true
    when: windowShown
    width: 500
    height: 480

    Component {
        id: commandFactory
        Shared.PopupCommand {
            width: 220
            text: "Choose network"
            secondaryText: "Available networks"
            animationsEnabled: false
        }
    }
    Component {
        id: rowFactory
        Shared.PopupChoiceRow {
            width: 220
            text: "Observed selection"
            animationsEnabled: false
        }
    }
    Component {
        id: circularRowFactory
        Shared.PopupActionRow {
            width: 40
            height: 32
            text: "⋮"
            compact: true
            circularHover: true
            animationsEnabled: false
        }
    }
    Component {
        id: overflowFactory
        Shared.PopupOverflow {
            popupHost: fixture
            animationsEnabled: false
        }
    }
    SignalSpy {
        id: clicks
        signalName: "clicked"
    }
    function init() {
        failOnWarning(/.*/);
        fixture.forceActiveFocus();
        mouseMove(fixture, 490, 470);
    }
    function cleanup() {
        Shared.PopupStyle.palette = Palette.defaults();
        Shared.PopupStyle.roundedCorners = true;
    }
    function freshPalette() {
        return JSON.parse(JSON.stringify(Palette.defaults()));
    }
    function luminance(color) {
        const c = Qt.color(color);
        const linear = value => value <= 0.04045 ? value / 12.92 : Math.pow((value + 0.055) / 1.055, 2.4);
        return 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b);
    }
    function contrast(ink, fill) {
        const a = luminance(ink);
        const b = luminance(fill);
        return (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05);
    }
    function test_priority_is_distinct_from_on_with_accent_enabled_or_disabled() {
        for (const enabled of [true, false]) {
            const palette = freshPalette();
            palette.accent.enabled = enabled;
            Shared.PopupStyle.palette = palette;
            for (const fill of [Shared.PopupStyle.priorityFill, Shared.PopupStyle.priorityHover, Shared.PopupStyle.priorityPressed]) {
                verify(!Qt.colorEqual(fill, Shared.PopupStyle.activeBackground));
                verify(luminance(fill) > luminance(Shared.PopupStyle.buttonFill));
            }
        }
    }
    function test_default_interaction_brightens_with_accent_on_or_off() {
        for (const enabled of [true, false]) {
            const palette = freshPalette();
            palette.accent.enabled = enabled;
            Shared.PopupStyle.palette = palette;
            compare(Shared.PopupStyle.buttonFill, Qt.color("#34312E"));
            compare(Shared.PopupStyle.hoverFill, Qt.color("#3E3B37"));
            compare(Shared.PopupStyle.selectedFill, Qt.color("#413D39"));
            compare(Shared.PopupStyle.buttonPressed, Qt.color("#48443F"));
            verify(luminance(Shared.PopupStyle.buttonFill) < luminance(Shared.PopupStyle.hoverFill));
            verify(luminance(Shared.PopupStyle.hoverFill) <= luminance(Shared.PopupStyle.selectedFill));
            verify(luminance(Shared.PopupStyle.selectedFill) < luminance(Shared.PopupStyle.buttonPressed));
        }
    }
    function test_defaults_and_live_neutral_overrides_ignore_accent_tints() {
        compare(Shared.PopupStyle.foreground, Qt.color("#D1D4D1"));
        compare(Shared.PopupStyle.secondary, Qt.color("#B0B4AE"));
        compare(Shared.PopupStyle.buttonFill, Qt.color("#34312E"));
        compare(Shared.PopupStyle.hoverFill, Qt.color("#3E3B37"));
        compare(Shared.PopupStyle.selectedFill, Qt.color("#413D39"));
        const custom = freshPalette();
        custom.accent.color = "#6099C0";
        custom.button.normal = "#252C31";
        custom.button.hover = "#393F43";
        custom.button.focus = "#41474B";
        Shared.PopupStyle.palette = custom;
        compare(Shared.PopupStyle.hoverFill, Qt.color(custom.button.hover));
        compare(Shared.PopupStyle.selectedFill, Qt.color(custom.button.focus));
        compare(Shared.PopupStyle.buttonFocus, Qt.color(custom.button.focus));
        compare(Shared.PopupStyle.activeBackground, Qt.color(custom.accent.color));
        custom.accent.enabled = false;
        Shared.PopupStyle.palette = JSON.parse(JSON.stringify(custom));
        compare(Shared.PopupStyle.hoverFill, Qt.color("#393F43"));
        compare(Shared.PopupStyle.selectedFill, Qt.color("#41474B"));
        compare(Shared.PopupStyle.buttonHover, Qt.color("#393F43"));
        compare(Shared.PopupStyle.buttonFocus, Qt.color("#41474B"));
    }
    function test_enabled_text_contrast_data() {
        return [
            {
                tag: "default",
                custom: false,
                accent: true
            },
            {
                tag: "custom-accent",
                custom: true,
                accent: true
            },
            {
                tag: "accent-off",
                custom: false,
                accent: false
            },
            {
                tag: "custom-neutral",
                custom: true,
                accent: false
            }
        ];
    }
    function test_enabled_text_contrast(data) {
        const theme = freshPalette();
        theme.accent.enabled = data.accent;
        if (data.custom) {
            theme.accent.color = "#6099C0";
            theme.button.normal = "#252C31";
            theme.button.hover = "#393F43";
            theme.button.focus = "#41474B";
            theme.text.foreground = "#E0E4E0";
            theme.text.secondary = "#BBC1B7";
        }
        Shared.PopupStyle.palette = theme;
        const fills = {
            normal: Shared.PopupStyle.buttonFill,
            hover: Shared.PopupStyle.hoverFill,
            selected: Shared.PopupStyle.selectedFill,
            focus: Shared.PopupStyle.buttonFocus,
            pressed: Shared.PopupStyle.buttonPressed,
            quietFocus: Qt.tint(theme.surface.color, Shared.PopupStyle.quietFocus)
        };
        for (const state of Object.keys(fills)) {
            for (const ink of [Shared.PopupStyle.foreground, Shared.PopupStyle.secondary])
                verify(contrast(ink, fills[state]) >= 4.5, state + " text contrast " + contrast(ink, fills[state]));
        }
        verify(contrast(Shared.PopupStyle.activeForeground, Shared.PopupStyle.activeBackground) >= 4.5);
        // Compact nested rows have only primary text, with their established lift.
        for (const state of [[false, false, false], [false, false, true], [false, true, false], [true, false, false]]) {
            const fill = Shared.PopupStyle.buttonColor(true, state[0], state[1], state[2], 1, true);
            verify(contrast(Shared.PopupStyle.foreground, fill) >= 4.5, "nested command contrast " + contrast(Shared.PopupStyle.foreground, fill));
        }
    }
    function test_command_hover_and_focus_do_not_dispatch_or_change_geometry_data() {
        return [
            {
                tag: "filled",
                flat: false
            },
            {
                tag: "quiet",
                flat: true
            }
        ];
    }
    function test_command_hover_and_focus_do_not_dispatch_or_change_geometry(data) {
        const command = createTemporaryObject(commandFactory, fixture, {
            flat: data.flat
        });
        verify(waitForRendering(command));
        clicks.target = command;
        clicks.clear();
        const bounds = Qt.size(command.width, command.height);
        mouseMove(command);
        compare(command.background.color, data.flat ? Shared.PopupStyle.hoverFill : Shared.PopupStyle.buttonHover);
        compare(command.background.border.width, 0);
        command.forceActiveFocus(Qt.TabFocusReason);
        const ring = findChild(command, "popupFocusRing");
        verify(ring.visible);
        compare(ring.border.width, 2);
        compare(ring.border.color.a, 0.78);
        compare(command.background.border.width, 0);
        verify(!command.checked);
        compare(clicks.count, 0);
        compare(Qt.size(command.width, command.height), bounds);
        keyClick(Qt.Key_Return);
        compare(clicks.count, 1);
    }
    function test_choice_observed_selection_and_right_check_are_independent_of_navigation() {
        const row = createTemporaryObject(rowFactory, fixture);
        verify(waitForRendering(row));
        clicks.target = row;
        clicks.clear();
        const mark = findChild(row, "selectionMark");
        mouseMove(row);
        compare(row.background.color, Shared.PopupStyle.hoverFill);
        compare(mark.opacity, 0);
        row.keyboardHighlighted = true;
        const ring = findChild(row, "popupFocusRing");
        verify(ring.visible);
        compare(ring.inset, true);
        compare(row.background.border.width, 0);
        verify(!row.selectionMarked && !row.Accessible.checked);
        row.selectionMarked = true;
        compare(row.background.color, Shared.PopupStyle.selectedFill);
        verify(ring.visible);
        compare(mark.opacity, 1);
        compare(mark.x + mark.width, row.contentItem.width);
        verify(mark.x >= row.label.x + row.label.width);
        verify(row.Accessible.checked);
        const bounds = Qt.size(row.width, row.height);
        const custom = freshPalette();
        custom.accent.color = "#6099C0";
        custom.button.normal = "#252C31";
        Shared.PopupStyle.palette = custom;
        compare(row.background.color, Shared.PopupStyle.selectedFill);
        verify(ring.visible);
        compare(mark.opacity, 1);
        compare(Qt.size(row.width, row.height), bounds);
        compare(clicks.count, 0);
        row.keyboardHighlighted = false;
        verify(!ring.visible);
        compare(row.background.border.width, 0);
        compare(row.background.color, Shared.PopupStyle.selectedFill);
        mouseClick(row);
        compare(clicks.count, 1);
        verify(row.selectionMarked, "request never changes observed selection");
        row.selectionMarked = false;
        compare(mark.opacity, 0);
        verify(!row.Accessible.checked);
    }
    function test_circular_hover_keeps_square_target_and_never_dispatches_data() {
        return [
            {
                tag: "device-row",
                factory: circularRowFactory
            },
            {
                tag: "panel-overflow",
                factory: overflowFactory
            }
        ];
    }
    function test_circular_hover_keeps_square_target_and_never_dispatches(data) {
        const command = createTemporaryObject(data.factory, fixture);
        verify(waitForRendering(command));
        clicks.target = command;
        clicks.clear();
        const bounds = Qt.size(command.width, command.height);
        for (const rounded of [true, false]) {
            Shared.PopupStyle.roundedCorners = rounded;
            mouseMove(command);
            compare(command.background.color, Shared.PopupStyle.hoverFill);
            compare(command.background.width, Math.min(command.width, command.height));
            compare(command.background.height, command.background.width);
            compare(command.background.radius, command.background.width / 2);
            compare(command.background.x, (command.width - command.background.width) / 2);
            compare(command.background.y, (command.height - command.background.height) / 2);
            compare(Qt.size(command.width, command.height), bounds);
            compare(clicks.count, 0);
        }
        command.enabled = false;
        compare(command.background.color.a, 0);
        mouseClick(command);
        compare(clicks.count, 0);
    }
}

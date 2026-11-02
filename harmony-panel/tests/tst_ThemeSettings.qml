import QtQuick
import QtQuick.Window
import QtTest
import "../Settings.js" as Settings
import ".." as Panel
import "../components" as Shared
import "../components/PanelStyle.js" as Style

TestCase {
    id: suite
    name: "ThemeSettings"
    when: windowShown
    visible: true
    width: 400
    height: 600
    function test_captive_portal_check_defaults_off_and_strictly_validates() {
        compare(Settings.defaults().network.captivePortalCheck, false);
        compare(Settings.parse("{}").snapshot.network.captivePortalCheck, false);
        for (const enabled of [false, true]) {
            const parsed = Settings.parse(JSON.stringify({network: {captivePortalCheck: enabled}}));
            compare(parsed.error || "", "");
            compare(parsed.snapshot.network.captivePortalCheck, enabled);
            compare(Settings.parse(JSON.stringify(parsed.snapshot)).snapshot.network.captivePortalCheck, enabled);
            verify(Object.isFrozen(parsed.snapshot.network));
        }
        for (const invalid of [null, 0, "false", [], {}])
            compare(Settings.parse(JSON.stringify({network: {captivePortalCheck: invalid}})).error,
                "$.network.captivePortalCheck: expected boolean");
        compare(Settings.parse('{"network":{"unknown":true}}').error,
            "$.network: unknown key (allowed: captivePortalCheck)");
        for (const invalid of [null, false, [], 0, "true"])
            compare(Settings.parse(JSON.stringify({network: invalid})).error, "$.network: expected object");
    }
    function test_calendar_month_comparison_defaults_together_and_validates_boolean() {
        compare(Settings.defaults().appearance.calendarMonthFadeTogether, true);
        compare(Settings.parse("{}").snapshot.appearance.calendarMonthFadeTogether, true);
        for (const enabled of [false, true]) {
            const parsed = Settings.parse(JSON.stringify({
                appearance: {
                    calendarMonthFadeTogether: enabled
                }
            }));
            compare(parsed.error || "", "");
            compare(parsed.snapshot.appearance.calendarMonthFadeTogether, enabled);
            compare(Settings.parse(JSON.stringify(parsed.snapshot)).snapshot.appearance.calendarMonthFadeTogether, enabled);
        }
        for (const invalid of [null, 0, "false", [],
            {}
        ])
            compare(Settings.parse(JSON.stringify({
                appearance: {
                    calendarMonthFadeTogether: invalid
                }
            })).error, "$.appearance.calendarMonthFadeTogether: expected boolean");
    }
    function test_notification_grouping_defaults_on_and_false_restores_flat_list() {
        compare(Settings.defaults().appearance.notificationGrouping, true);
        compare(Settings.parse("{}").snapshot.appearance.notificationGrouping, true);
        for (const enabled of [false, true]) {
            const parsed = Settings.parse(JSON.stringify({
                appearance: {
                    notificationGrouping: enabled
                }
            }));
            verify(!parsed.error);
            compare(parsed.snapshot.appearance.notificationGrouping, enabled);
            compare(Settings.parse(JSON.stringify(parsed.snapshot)).snapshot.appearance.notificationGrouping, enabled);
        }
        for (const invalid of [null, 0, "false", [],
            {}
        ])
            compare(Settings.parse(JSON.stringify({
                appearance: {
                    notificationGrouping: invalid
                }
            })).error, "$.appearance.notificationGrouping: expected boolean");
    }
    function test_pointer_focus_defaults_to_legacy_and_validates_live_flag() {
        compare(Settings.defaults().interaction.focusFollowsPointer, false);
        compare(Settings.parse("{}").snapshot.interaction.focusFollowsPointer, false);
        compare(Settings.parse('{"interaction":{"focusFollowsPointer":true}}').snapshot.interaction.focusFollowsPointer, true);
        compare(Settings.parse('{"interaction":{"focusFollowsPointer":false}}').snapshot.interaction.focusFollowsPointer, false);
        for (const value of [null, 1, "true", [],
            {}
        ]) {
            const result = Settings.parse(JSON.stringify({
                interaction: {
                    focusFollowsPointer: value
                }
            }));
            compare(result.error, "$.interaction.focusFollowsPointer: expected boolean");
        }
        verify(Settings.parse('{"interaction":{"unknown":true}}').error.length > 0);
        verify(Settings.parse('{"interaction":null}').error.length > 0);
    }
    Component {
        id: nativeContractFixture
        Item {
            id: fixture
            width: 400
            height: 600
            property bool rounded: true
            property alias command: command
            property alias osd: osd
            property alias battery: battery
            property alias network: network
            Binding {
                target: Shared.PopupStyle
                property: "roundedCorners"
                value: fixture.rounded
            }
            Shared.PopupCommand {
                id: command
                visible: false
            }
            Panel.OsdView {
                id: osd
                visible: false
            }
            Panel.BatteryMenu {
                id: battery
                y: 80
                profiles: ["balanced"]
                popupHost: fixture
                animationsEnabled: false
            }
            Panel.NetworkMenu {
                id: network
                y: 300
                popupHost: fixture
                animationsEnabled: false
            }
        }
    }
    function test_rounding_changes_commands_but_osd_keeps_its_pill() {
        const fixture = createTemporaryObject(nativeContractFixture, suite);
        const osdHeight = fixture.osd.height;
        for (const rounded of [true, false, true]) {
            fixture.rounded = rounded;
            compare(fixture.command.background.radius, rounded ? Style.popupInnerRadius * Style.popupCornerScale : 0);
            compare(fixture.osd.radius, osdHeight / 2);
            compare(fixture.osd.height, osdHeight);
        }
    }
    function test_popup_reset_closes_profile_choices_and_restores_network_overview() {
        const fixture = createTemporaryObject(nativeContractFixture, suite);
        fixture.battery.profilesExpanded = true;
        verify(fixture.battery.profilesExpanded);
        fixture.battery.reset();
        verify(!fixture.battery.profilesExpanded);
        fixture.network.actions.page = "nearby";
        fixture.network.actions.pickerMode = true;
        fixture.network.reset();
        compare(fixture.network.actions.page, "overview");
        compare(fixture.network.actions.pickerMode, false);
    }
    Component {
        id: hiddenProfileFixture
        Window {
            width: 400
            height: 600
            visible: false
            readonly property var battery: frame.menu
            Shared.PanelPopupFrame {
                id: frame
                width: 360
                height: 600
                animationsEnabled: false
                contentComponent: Component {
                    Panel.BatteryMenu {
                        profiles: ["balanced"]
                        animationsEnabled: false
                    }
                }
            }
        }
    }
    function test_profile_reset_in_unmapped_window() {
        const fixture = createTemporaryObject(hiddenProfileFixture, suite);
        fixture.battery.profilesExpanded = true;
        verify(fixture.battery.profilesExpanded);
        fixture.battery.reset();
        verify(!fixture.battery.profilesExpanded);
    }
    function test_partial_button_palette_retains_priority_roles() {
        const original = Settings.defaults().appearance.popup.button;
        const palette = JSON.parse(JSON.stringify(original));
        Object.assign(palette, {
            normal: "#506070",
            hover: "#607080",
            focus: "#708090",
            pressed: "#8090a0",
            disabled: "#405060",
            opacity: 0.8
        });
        const partial = Settings.parse(JSON.stringify({
            appearance: {
                popup: {
                    button: {
                        normal: "#506070",
                        hover: "#607080",
                        focus: "#708090",
                        pressed: "#8090a0",
                        disabled: "#405060",
                        opacity: 0.8
                    }
                }
            }
        }));
        compare(partial.error, undefined);
        compare(partial.snapshot.appearance.popup.button, palette);
        compare(partial.snapshot.appearance.popup.button.priority, original.priority);
        compare(partial.snapshot.appearance.popup.button.priorityHover, original.priorityHover);
        compare(partial.snapshot.appearance.popup.button.priorityPressed, original.priorityPressed);
    }
    function test_launcher_button_defaults_off_and_accepts_only_booleans() {
        compare(Settings.defaults().panel.launcherButton, false);
        compare(Settings.parse("{}").snapshot.panel.launcherButton, false);
        for (const value of [false, true]) {
            const result = Settings.parse(JSON.stringify({
                panel: {
                    launcherButton: value
                }
            }));
            compare(result.error, undefined);
            compare(result.snapshot.panel.launcherButton, value);
        }
        for (const value of ["true", 0, 1, null, [],
            {}
        ]) {
            const result = Settings.parse(JSON.stringify({
                panel: {
                    launcherButton: value
                }
            }));
            compare(result.error, "$.panel.launcherButton: expected boolean");
            compare(result.snapshot, undefined);
        }
        compare(Settings.parse('{"panel":{"unknown":true}}').error, "$.panel: unknown key (allowed: edgeInset, studyLayout, launcherButton)");
    }
    function test_tray_glyph_defaults_round_trips_and_rejects_whole_document() {
        compare(Settings.defaults().appearance.trayGlyph, "layers");
        compare(Settings.parse("{}").snapshot.appearance.trayGlyph, "layers");
        for (const glyph of ["layers", "circle"]) {
            const result = Settings.parse(JSON.stringify({
                appearance: {
                    trayGlyph: glyph
                }
            }));
            compare(result.error, undefined);
            compare(result.snapshot.appearance.trayGlyph, glyph);
            verify(Object.isFrozen(result.snapshot.appearance));
            compare(Settings.parse(JSON.stringify(result.snapshot)).snapshot.appearance.trayGlyph, glyph);
        }
        for (const glyph of ["", "Layers", "ring", false, 1, null, [],
            {}
        ]) {
            const result = Settings.parse(JSON.stringify({
                panel: {
                    edgeInset: 42
                },
                appearance: {
                    trayGlyph: glyph
                }
            }));
            compare(result.error, "$.appearance.trayGlyph: expected layers or circle");
            compare(result.snapshot, undefined);
        }
    }
    function test_tray_backing_defaults_round_trips_and_rejects_whole_document() {
        compare(Settings.defaults().appearance.trayBacking, "tile");
        verify(Object.isFrozen(Settings.defaults().appearance));
        for (const text of ["{}", '{"appearance":{}}']) {
            const result = Settings.parse(text);
            compare(result.error, undefined);
            compare(result.snapshot.appearance.trayBacking, "tile");
            verify(Object.isFrozen(result.snapshot.appearance));
        }
        for (const backing of ["tile", "well"]) {
            const result = Settings.parse(JSON.stringify({
                appearance: {
                    trayBacking: backing
                }
            }));
            compare(result.error, undefined);
            compare(result.snapshot.appearance.trayBacking, backing);
            verify(Object.isFrozen(result.snapshot));
            verify(Object.isFrozen(result.snapshot.appearance));
            compare(Settings.parse(JSON.stringify(result.snapshot)).snapshot.appearance.trayBacking, backing);
        }
        const lastValid = Settings.parse('{"appearance":{"trayBacking":"well"}}').snapshot;
        for (const value of ["circle", "Tile", "", 1, null, true, [],
            {}
        ]) {
            const invalid = Settings.parse(JSON.stringify({
                panel: {
                    edgeInset: 42
                },
                appearance: {
                    trayBacking: value
                }
            }));
            compare(invalid.error, "$.appearance.trayBacking: expected tile or well", JSON.stringify(value));
            compare(invalid.snapshot, undefined);
            compare(lastValid.appearance.trayBacking, "well");
            verify(Object.isFrozen(lastValid.appearance));
        }
        verify(Settings.parse('{"appearance":{"unrelated":true}}').error.includes("unknown key"));
    }
    function test_attention_override_round_trips_and_invalid_color_rejects() {
        compare(Settings.defaults().appearance.popup.attention.color, "#F07083");
        const input = {
            appearance: {
                popup: {
                    attention: {
                        color: "#6099C0"
                    }
                }
            }
        };
        const valid = Settings.parse(JSON.stringify(input));
        compare(valid.error, undefined);
        compare(valid.snapshot.appearance.popup.attention.color, "#6099C0");
        verify(Object.isFrozen(valid.snapshot.appearance.popup.attention));
        for (const value of ["red", "#fff", 0, false, null]) {
            input.appearance.popup.attention.color = value;
            const invalid = Settings.parse(JSON.stringify(input));
            compare(invalid.error, "$.appearance.popup.attention.color: expected #RRGGBB color");
            compare(invalid.snapshot, undefined);
        }
    }
    function test_notification_dismiss_animation_defaults_round_trips_and_rejects_invalid() {
        compare(Settings.defaults().appearance.notificationDismissAnimation, "slide");
        compare(Settings.parse("{}").snapshot.appearance.notificationDismissAnimation, "slide");
        for (const mode of ["slide", "fade"]) {
            const result = Settings.parse(JSON.stringify({
                appearance: {
                    notificationDismissAnimation: mode
                }
            }));
            compare(result.error, undefined);
            compare(result.snapshot.appearance.notificationDismissAnimation, mode);
            verify(Object.isFrozen(result.snapshot.appearance));
            compare(Settings.parse(JSON.stringify(result.snapshot)).snapshot.appearance.notificationDismissAnimation, mode);
        }
        for (const value of ["none", "Slide", "", true, null, 1, [],
            {}
        ]) {
            const invalid = Settings.parse(JSON.stringify({
                appearance: {
                    notificationDismissAnimation: value
                }
            }));
            compare(invalid.error, "$.appearance.notificationDismissAnimation: expected slide or fade");
            compare(invalid.snapshot, undefined);
        }
    }
    function test_defaults_partial_and_immutable() {
        const defaults = Settings.parse("{}").snapshot.appearance.popup;
        compare(defaults.surface.opacity, 0.96);
        compare(defaults.list.opacity, 0.60);
        compare(defaults.button.opacity, 1);
        compare(defaults.text.foreground, "#D1D4D1");
        compare(defaults.text.secondary, "#B0B4AE");
        compare(defaults.button.normal, "#34312E");
        compare(defaults.accent.enabled, true);
        const result = Settings.parse(JSON.stringify({
            appearance: {
                popup: {
                    text: {
                        error: "#E8838F"
                    },
                    accent: {
                        enabled: false,
                        color: "#6099C0"
                    },
                    button: {
                        opacity: 0.5
                    }
                }
            }
        }));
        compare(result.error, undefined);
        compare(result.snapshot.appearance.popup.text.foreground, defaults.text.foreground);
        compare(result.snapshot.appearance.popup.text.error, "#E8838F");
        compare(result.snapshot.appearance.popup.accent.enabled, false);
        compare(result.snapshot.appearance.popup.accent.color, "#6099C0");
        compare(result.snapshot.appearance.popup.accent.foreground, "#1C1917");
        compare(result.snapshot.appearance.popup.button.opacity, 0.5);
        verify(Object.isFrozen(result.snapshot.appearance.popup.text));
        verify(Object.isFrozen(result.snapshot.appearance.popup.accent));
    }
    function test_invalid_accent_boolean_rejects_entire_update() {
        for (const value of ["false", 0, 1, null, [],
            {}
        ]) {
            const result = Settings.parse(JSON.stringify({
                appearance: {
                    popup: {
                        accent: {
                            enabled: value
                        }
                    }
                }
            }));
            compare(result.error, "$.appearance.popup.accent.enabled: expected boolean");
            compare(result.snapshot, undefined);
        }
    }
    function test_neutral_roles_remain_explicit_and_derived_roles_are_not_schema() {
        const result = Settings.parse(JSON.stringify({
            appearance: {
                popup: {
                    button: {
                        normal: "#252C31",
                        hover: "#393F43",
                        focus: "#41474B"
                    },
                    accent: {
                        enabled: false,
                        color: "#6099C0"
                    }
                }
            }
        }));
        compare(result.error, undefined);
        compare(result.snapshot.appearance.popup.button.normal, "#252C31");
        compare(result.snapshot.appearance.popup.button.hover, "#393F43");
        compare(result.snapshot.appearance.popup.button.focus, "#41474B");
        for (const name of ["hoverFill", "selectedFill"]) {
            const input = {
                appearance: {
                    popup: {}
                }
            };
            input.appearance.popup[name] = "#41352E";
            const invalid = Settings.parse(JSON.stringify(input));
            verify(invalid.error.includes("unknown key"));
            compare(invalid.snapshot, undefined);
        }
    }
    function test_study_layout_defaults_true_and_accepts_only_booleans() {
        compare(Settings.defaults().panel.studyLayout, true);
        for (const text of ["{}", "{\"panel\": {}}", "{\"panel\": {\"edgeInset\": 24}}"]) {
            const absent = Settings.parse(text);
            compare(absent.error, undefined, text);
            compare(absent.snapshot.panel.studyLayout, true, text);
        }
        for (const value of [false, true]) {
            const result = Settings.parse(JSON.stringify({
                panel: {
                    edgeInset: 24,
                    studyLayout: value
                }
            }));
            compare(result.error, undefined);
            compare(result.snapshot.panel.studyLayout, value);
            compare(result.snapshot.panel.edgeInset, 24);
            verify(Object.isFrozen(result.snapshot.panel));
        }
        for (const value of ["yes", "false", 0, 1, null, [],
            {}
        ]) {
            const result = Settings.parse(JSON.stringify({
                panel: {
                    studyLayout: value
                }
            }));
            compare(result.error, "$.panel.studyLayout: expected boolean", JSON.stringify(value));
            compare(result.snapshot, undefined);
        }
    }
    function test_all_semantic_colors_require_rgb_hex() {
        for (const group of ["text", "accent"]) {
            for (const key of Object.keys(Settings.defaults().appearance.popup[group]).filter(key => key !== "enabled")) {
                for (const color of ["red", "#fff", "#ffB4BDC3", "B4BDC3", 0, false, null]) {
                    const input = {
                        appearance: {
                            popup: {}
                        }
                    };
                    input.appearance.popup[group] = {};
                    input.appearance.popup[group][key] = color;
                    const result = Settings.parse(JSON.stringify(input));
                    compare(result.error, "$.appearance.popup." + group + "." + key + ": expected #RRGGBB color");
                    compare(result.snapshot, undefined);
                }
            }
        }
    }
}

import QtQuick
import QtTest
import "../Settings.js" as Settings

TestCase {
    name: "ThemeSettings"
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

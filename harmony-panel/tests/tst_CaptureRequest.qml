import QtQuick
import QtTest
import "../CaptureRequest.js" as Request
import "../CaptureRules.js" as Rules
import "../CaptureGlyphs.js" as Glyphs

TestCase {
    name: "CaptureRequest"

    function test_mode_admission_data() {
        const rows = [];
        for (const state of [{ name: "false", value: false }, { name: "true", value: true }, { name: "null", value: null }, { name: "undefined", value: undefined }]) {
            for (const mode of ["screenshot", "record", "text", "color", "", "invalid"])
                rows.push({ tag: mode + "/" + state.name, mode: mode, active: state.value,
                    expected: mode === "record" ? state.name === "false" : mode === "screenshot" && state.name !== "true" });
        }
        return rows;
    }

    function test_mode_admission(data) {
        compare(Request.allowed(data.mode, data.active), data.expected);
    }

    function test_compound_rules_refuse_unsupported_recording_states() {
        for (const active of [undefined, 0, 1, "false", "true", {}, []]) {
            for (const mode of ["screenshot", "record"])
                compare(Rules.allowed(mode, active, false, false, false), false);
        }
    }

    function test_shared_glyph_geometry_is_verbatim_and_immutable() {
        compare(Glyphs.paths.corners[0], "M3 7.5V5a2 2 0 0 1 2-2h2.5M14.5 3H17a2 2 0 0 1 2 2v2.5M19 14.5V17a2 2 0 0 1-2 2h-2.5M7.5 19H5a2 2 0 0 1-2-2v-2.5");
        compare(Glyphs.paths.ring[0], "M 17.5,11 A 6.5,6.5 0 1 1 4.5,11 A 6.5,6.5 0 1 1 17.5,11");
        verify(Object.isFrozen(Glyphs.paths));
        verify(Object.isFrozen(Glyphs.paths.corners));
        verify(Object.isFrozen(Glyphs.paths.ring));
    }
}

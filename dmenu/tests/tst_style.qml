import QtQuick
import QtTest
import ".."

Item {
    id: fixture
    width: 800
    height: 600

    Rectangle {
        anchors.fill: parent
        color: "#1c1917"
    }

    Component {
        id: pickerComponent
        Picker {}
    }

    TestCase {
        id: tests
        name: "DmenuPickerStyle"
        when: windowShown
        property var picker

        SignalSpy {
            id: chosen
            signalName: "chosen"
        }

        SignalSpy {
            id: cancelled
            signalName: "cancelled"
        }

        SignalSpy {
            id: appChosen
            signalName: "appChosen"
        }

        function application(text, detail) {
            return {
                desktopId: "org.example." + text.replace(/[^A-Za-z0-9]/g, ""),
                text: text,
                detail: detail || "",
                iconSource: "",
                searchFields: [text]
            };
        }

        function createPicker(requestOverrides) {
            const request = Object.assign({
                apps: false,
                options: ["Audioengine 2+"],
                inputOnly: false,
                prompt: "Search…",
                width: 644,
                minHeight: 0,
                maxHeight: 350,
                palette: {
                    base: "#1C1917",
                    text: "#888F94",
                    border: "#B4BDC3",
                    "selected-text": "#E0E0E0"
                }
            }, requestOverrides || {});
            picker = createTemporaryObject(pickerComponent, fixture, {
                width: request.width,
                request: request
            });
            verify(picker !== null);
            const instance = picker;
            instance.height = Qt.binding(() => instance.implicitHeight);
            chosen.target = picker;
            chosen.clear();
            cancelled.target = picker;
            cancelled.clear();
            appChosen.target = picker;
            appChosen.clear();
            return picker;
        }

        function selectedRow() {
            const row = findChild(picker, "resultRow0");
            verify(row !== null);
            return row;
        }

        function luminance(color) {
            function linear(channel) {
                return channel <= 0.04045 ? channel / 12.92 : Math.pow((channel + 0.055) / 1.055, 2.4);
            }
            return 0.2126 * linear(color.r) + 0.7152 * linear(color.g) + 0.0722 * linear(color.b);
        }

        function contrastRatio(first, second) {
            const lighter = Math.max(luminance(first), luminance(second));
            const darker = Math.min(luminance(first), luminance(second));
            return (lighter + 0.05) / (darker + 0.05);
        }

        function composite(foreground, background) {
            return Qt.rgba(foreground.r * foreground.a + background.r * (1 - foreground.a), foreground.g * foreground.a + background.g * (1 - foreground.a), foreground.b * foreground.a + background.b * (1 - foreground.a), 1);
        }

        function test_default_preserves_muted_highlight_and_transparency() {
            createPicker();
            tryVerify(() => findChild(picker, "resultRow0") !== null);
            verify(!picker.invertSelection);
            fuzzyCompare(picker.color.a, 0.75, 0.005);
            compare(picker.color, Qt.rgba(0x1c / 255, 0x19 / 255, 0x17 / 255, 0.75));
            fuzzyCompare(selectedRow().color.a, 0.07, 0.005);
            fuzzyCompare(picker.border.color.a, 0.10, 0.005);
        }

        function test_corners_stay_8_and_4() {
            createPicker();
            tryVerify(() => findChild(picker, "resultRow0") !== null);
            const row = selectedRow();
            compare(picker.radius, 8);
            compare(row.radius, 4);
            compare(picker.cornerScale, 1);
            compare(chosen.count, 0);
        }

        function test_label_block_has_real_vertical_padding_data() {
            return [
                {
                    tag: "single-line",
                    detail: ""
                },
                {
                    tag: "with-metadata",
                    detail: "Application · org.example.Editor"
                }
            ];
        }

        function test_label_block_has_real_vertical_padding(data) {
            createPicker({
                apps: true,
                options: []
            });
            picker.applications = [application("Editor", data.detail)];
            tryVerify(() => findChild(picker, "resultRow0") !== null);
            const row = selectedRow();
            const label = findChild(row, "resultLabel");
            const detail = findChild(row, "resultDetail");
            verify(waitForRendering(row));
            const labelTop = label.mapToItem(row, 0, 0).y;
            const labelBottom = labelTop + label.height;
            let blockBottom = labelBottom;
            compare(detail.visible, data.detail.length > 0);
            if (detail.visible) {
                const detailTop = detail.mapToItem(row, 0, 0).y;
                compare(detailTop - labelBottom, 4);
                blockBottom = detailTop + detail.height;
            }
            const bottomInset = row.height - blockBottom;
            verify(labelTop >= 6, "top inset=" + labelTop);
            verify(bottomInset >= 6, "bottom inset=" + bottomInset);
            fuzzyCompare(labelTop, bottomInset, 0.5);
            compare(chosen.count, 0);
        }

        function pointerSelectSecondRow() {
            const list = findChild(picker, "results");
            const first = list.mapToItem(picker, 20, 10);
            const second = list.mapToItem(picker, 22, picker.rowHeight + 10);
            picker.pointerMoved(first);
            picker.pointerMoved(second);
            compare(picker.selectedIndex, 1);
            verify(!picker.keyboardSelection);
            return findChild(picker, "resultRow1");
        }

        function test_pointer_fill_animates_but_selection_and_text_are_immediate() {
            createPicker({
                options: ["One", "Two"]
            });
            verify(waitForRendering(picker));
            const unselectedRow = findChild(picker, "resultRow1");
            const point = unselectedRow.mapToItem(fixture, 5, Math.floor(unselectedRow.height / 2));
            const baseline = grabImage(fixture).red(point.x, point.y);
            const row = pointerSelectSecondRow();
            const motion = findChild(row, "rowPointerMotion");
            compare(findChild(row, "resultLabel").color, Qt.color("#e0e0e0"));
            verify(motion.hoverAmount < 1);
            wait(40);
            verify(motion.hoverAmount > 0 && motion.hoverAmount < 1);
            verify(row.color.a > 0 && row.color.a < 0.07);
            const image = grabImage(fixture);
            const intermediate = image.red(point.x, point.y);
            tryCompare(motion, "hoverAmount", 1);
            fuzzyCompare(row.color.a, 0.07, 0.005);
            verify(waitForRendering(row));
            const settled = grabImage(fixture).red(point.x, point.y);
            verify(intermediate > baseline && intermediate < settled, "paint levels=" + [baseline, intermediate, settled]);
            compare(chosen.count, 0);
        }

        function test_pointer_motion_settles_immediately_data() {
            return [
                {
                    tag: "keyboard"
                },
                {
                    tag: "typing"
                },
                {
                    tag: "reset"
                },
                {
                    tag: "disabled"
                },
                {
                    tag: "hidden"
                },
                {
                    tag: "opt-out"
                }
            ];
        }

        function test_pointer_motion_settles_immediately(data) {
            createPicker({
                options: ["One", "Two"]
            });
            verify(waitForRendering(picker));
            const row = pointerSelectSecondRow();
            const motion = findChild(row, "rowPointerMotion");
            wait(40);
            verify(motion.hoverAmount > 0 && motion.hoverAmount < 1);
            if (data.tag === "keyboard")
                picker.moveSelection(-1);
            else if (data.tag === "typing")
                picker.query = "o";
            else if (data.tag === "reset")
                picker.resetForOpen();
            else if (data.tag === "disabled")
                picker.enabled = false;
            else if (data.tag === "hidden")
                picker.visible = false;
            else
                picker.animationsEnabled = false;
            // Query changes can replace delegates; inspect the current rows.
            const list = findChild(picker, "results");
            for (let index = 0; index < picker.results.length; index++) {
                const currentRow = list.itemAtIndex(index);
                if (currentRow) {
                    const currentMotion = findChild(currentRow, "rowPointerMotion");
                    compare(currentMotion.hoverAmount, currentRow.selected ? 1 : 0);
                    compare(currentMotion.pressAmount, 0);
                }
            }
            compare(chosen.count, 0);
        }

        function test_release_activates_once_during_press_animation() {
            createPicker({
                options: ["One", "Two"]
            });
            verify(waitForRendering(picker));
            const row = pointerSelectSecondRow();
            const motion = findChild(row, "rowPointerMotion");
            tryCompare(motion, "hoverAmount", 1);
            mousePress(row, 20, 10, Qt.LeftButton, Qt.NoModifier, 0);
            verify(motion.pressed);
            verify(motion.pressAmount < 1);
            compare(chosen.count, 0);
            mouseRelease(row, 20, 10, Qt.LeftButton, Qt.NoModifier, 0);
            compare(chosen.count, 1);
            compare(chosen.signalArguments[0][0], "Two");
            wait(100);
            compare(chosen.count, 1);
        }

        function test_keys_act_immediately_during_pointer_fade_data() {
            return [
                {
                    tag: "enter",
                    key: Qt.Key_Return
                },
                {
                    tag: "escape",
                    key: Qt.Key_Escape
                }
            ];
        }

        function test_keys_act_immediately_during_pointer_fade(data) {
            createPicker({
                options: ["One", "Two"]
            });
            verify(waitForRendering(picker));
            const row = pointerSelectSecondRow();
            const motion = findChild(row, "rowPointerMotion");
            verify(motion.hoverAmount < 1);
            findChild(picker, "search").forceActiveFocus();
            keyClick(data.key, Qt.NoModifier, 0);
            compare(chosen.count, data.tag === "enter" ? 1 : 0);
            compare(cancelled.count, data.tag === "escape" ? 1 : 0);
            if (data.tag === "enter")
                compare(chosen.signalArguments[0][0], "Two");
            wait(100);
            compare(chosen.count + cancelled.count, 1);
        }

        function test_inverse_pointer_selection_never_interpolates_contrast() {
            createPicker({
                apps: true,
                options: []
            });
            picker.applications = [application("One", "First metadata"), application("Two", "Second metadata")];
            picker.invertSelection = true;
            verify(waitForRendering(picker));
            const row = pointerSelectSecondRow();
            const label = findChild(row, "resultLabel");
            const detail = findChild(row, "resultDetail");
            const motion = findChild(row, "rowPointerMotion");
            mousePress(row, 20, 10, Qt.LeftButton, Qt.NoModifier, 0);
            for (let sample = 0; sample < 5; sample++) {
                compare(row.color, Qt.color("#e0e0e0"));
                compare(label.color, Qt.color("#1c1917"));
                compare(motion.hoverAmount, 1);
                verify(contrastRatio(label.color, row.color) >= 4.5);
                verify(contrastRatio(detail.color, row.color) >= 4.5);
                wait(20);
            }
            // Release outside the hit area: this test must not activate anything.
            mouseMove(row, row.width + 10, 10, 0);
            mouseRelease(row, row.width + 10, 10, Qt.LeftButton, Qt.NoModifier, 0);
            compare(chosen.count, 0);
            compare(appChosen.count, 0);
        }

        function cleanup() {
            chosen.target = null;
            cancelled.target = null;
            appChosen.target = null;
            if (picker) {
                picker.destroy();
                picker = null;
            }
        }

        function test_empty_search_uses_56px_header_without_nested_border() {
            createPicker();
            const container = findChild(picker, "searchContainer");
            const placeholder = findChild(picker, "searchPlaceholder");
            verify(container !== null);
            verify(placeholder !== null);
            compare(picker.searchHeight, 56);
            compare(container.height, 56);
            compare(container.border.width, 0);
            verify(placeholder.visible);
        }

        function test_placeholder_hides_for_query_while_search_icon_persists() {
            createPicker();
            const placeholder = findChild(picker, "searchPlaceholder");
            const icon = findChild(picker, "searchIcon");
            verify(placeholder !== null);
            verify(icon !== null);
            compare(placeholder.text, "Search…");
            picker.query = "audio";
            verify(!placeholder.visible);
            verify(icon.visible);
        }

        function test_app_query_and_single_result_labels_align() {
            createPicker({
                apps: true,
                options: [],
                applications: undefined
            });
            picker.applications = [application("Editor", "Application · org.example.Editor")];
            const search = findChild(picker, "search");
            tryVerify(() => findChild(picker, "resultLabel") !== null);
            const label = findChild(picker, "resultLabel");
            compare(picker.results.length, 1);
            compare(search.mapToItem(picker, 0, 0).x, label.mapToItem(picker, 0, 0).x);
        }

        function test_selected_variant_changes_colors_not_geometry_data() {
            return [
                {
                    tag: "inverse",
                    invert: true
                },
                {
                    tag: "subdued",
                    invert: false
                }
            ];
        }

        function test_selected_variant_changes_colors_not_geometry(data) {
            createPicker({
                apps: true,
                options: []
            });
            picker.applications = [application("Editor", "Application · org.example.Editor")];
            tryVerify(() => findChild(picker, "resultRow0") !== null);
            const row = selectedRow();
            const label = findChild(row, "resultLabel");
            const detail = findChild(row, "resultDetail");
            verify(label !== null);
            verify(detail !== null);
            picker.invertSelection = data.invert;
            const geometry = [row.x, row.y, row.width, row.height, label.x, label.y, label.width, label.height, detail.x, detail.y, detail.width, detail.height];
            const beforeBackground = row.color.toString();
            const beforeText = label.color.toString();

            picker.invertSelection = !data.invert;

            compare(row.x, geometry[0]);
            compare(row.y, geometry[1]);
            compare(row.width, geometry[2]);
            compare(row.height, geometry[3]);
            compare(label.x, geometry[4]);
            compare(label.y, geometry[5]);
            compare(label.width, geometry[6]);
            compare(label.height, geometry[7]);
            compare(detail.x, geometry[8]);
            compare(detail.y, geometry[9]);
            compare(detail.width, geometry[10]);
            compare(detail.height, geometry[11]);
            verify(row.color.toString() !== beforeBackground);
            verify(label.color.toString() !== beforeText);
        }

        function test_selected_detail_has_contrast_over_dark_backdrop_data() {
            return [
                {
                    tag: "inverse",
                    invert: true
                },
                {
                    tag: "subdued",
                    invert: false
                }
            ];
        }

        function test_selected_detail_has_contrast_over_dark_backdrop(data) {
            createPicker({
                apps: true,
                options: []
            });
            picker.applications = [application("Editor", "Application · org.example.Editor")];
            picker.invertSelection = data.invert;
            tryVerify(() => findChild(picker, "resultRow0") !== null);
            const row = selectedRow();
            const detail = findChild(row, "resultDetail");
            verify(detail !== null);
            const background = composite(row.color, composite(picker.color, Qt.color("#1c1917")));
            verify(contrastRatio(detail.color, background) >= 4.5, "selected detail requires 4.5:1 contrast on the tested dark backdrop");
        }

        function test_fonts_match_pre_styling_baseline() {
            createPicker({
                apps: true,
                options: []
            });
            picker.applications = [application("Editor", "Application · org.example.Editor")];
            tryVerify(() => findChild(picker, "resultRow0") !== null);
            const row = selectedRow();
            const label = findChild(row, "resultLabel");
            const detail = findChild(row, "resultDetail");
            const status = findChild(picker, "providerStatus");
            verify(label !== null);
            verify(detail !== null);
            verify(status !== null);
            const query = findChild(picker, "search");
            for (const primary of [label, query]) {
                compare(primary.font.family, "Hack Nerd Font Mono");
                compare(primary.font.pixelSize, primary === query ? 20 : 18);
                verify(primary.font.bold);
            }
            compare(detail.font.family, "Hack Nerd Font Mono");
            compare(detail.font.pixelSize, 12);
            verify(!detail.font.bold);
            compare(status.font.family, "Hack Nerd Font Mono");
            compare(status.font.pixelSize, 11);
            verify(!status.font.bold);
        }

        function test_colors_and_opacity_match_pre_styling_baseline() {
            createPicker({
                apps: true,
                options: []
            });
            picker.applications = [application("Editor", "Application · org.example.Editor")];
            tryVerify(() => findChild(picker, "resultRow0") !== null);
            const row = selectedRow();
            compare(findChild(picker, "search").color, Qt.color("#e0e0e0"));
            const placeholder = findChild(picker, "searchPlaceholder");
            compare(placeholder.color, Qt.color("#888f94"));
            compare(placeholder.opacity, 0.5);
            compare(findChild(picker, "searchIcon").opacity, 0.5);
            compare(findChild(row, "resultLabel").color, Qt.color("#e0e0e0"));
            compare(findChild(row, "resultDetail").color, Qt.color("#888f94"));
            compare(findChild(picker, "providerStatus").color, Qt.color("#888f94"));
            const footer = findChild(picker, "footer");
            compare(footer.opacity, 0.25);
            picker.fileSearchStatus = "error";
            compare(footer.opacity, 0.5);
        }

        function test_provider_activity_matches_settled_footer_data() {
            return [
                {
                    tag: "files",
                    property: "fileSearchStatus",
                    query: "Editor",
                    activity: "searching files…",
                    unavailable: "file search unavailable · start LocalSearch",
                    timeout: "file search timed out",
                    error: "file search failed · see launcher logs"
                },
                {
                    tag: "calculator",
                    property: "calculationStatus",
                    query: "1+1",
                    activity: "calculating…",
                    unavailable: "calculator unavailable · check Numbat",
                    timeout: "calculation timed out",
                    error: "calculator failed · see launcher logs"
                }
            ];
        }

        function test_provider_activity_matches_settled_footer(data) {
            createPicker({
                apps: true,
                options: []
            });
            // Inert provider inputs exercise presentation without running helpers.
            picker.applications = [application("Editor")];
            picker.query = data.query;
            picker.calculationQuery = data.query;
            picker.calculationResults = [
                {
                    kind: "calculation",
                    text: "2",
                    value: "2",
                    iconSource: ""
                }
            ];
            const footer = findChild(picker, "footer");
            const status = findChild(picker, "providerStatus");
            const hint = findChild(picker, "actionHint");
            verify(footer.visible);
            verify(hint.visible);
            const hintText = hint.text;
            const footerHeight = footer.height;
            // Searching covers both debounce/pending and running provider work.
            for (const state of ["idle", "searching", "ok", "searching", "invalid"]) {
                picker[data.property] = state;
                compare(picker.providerStatus, state);
                compare(status.text, state === "searching" ? data.activity : "esc cancel");
                compare(status.color, Qt.color("#888f94"));
                compare(hint.color, status.color);
                compare(footer.opacity, 0.25);
                compare(status.opacity, 1);
                compare(hint.opacity, 1);
                compare(hint.text, hintText);
                compare(footer.height, footerHeight);
                compare(picker.color, Qt.rgba(0x1c / 255, 0x19 / 255, 0x17 / 255, 0.75));
            }
            for (const state of ["unavailable", "timeout", "error"]) {
                picker[data.property] = state;
                compare(status.text, data[state]);
                compare(footer.opacity, 0.5);
                compare(status.color, Qt.rgba(0xde / 255, 0x6e / 255, 0x7c / 255, 1));
                compare(status.opacity, 1);
                compare(hint.color, Qt.color("#888f94"));
                compare(hint.text, hintText);
                compare(footer.children[0].color, picker.borderColor);
                compare(footer.children[0].opacity, 0.3);
            }
            picker[data.property] = "searching";
            compare(footer.opacity, 0.25);
            compare(status.color, Qt.color("#888f94"));
            compare(status.text, data.activity);
        }

        function test_inactive_provider_errors_do_not_color_input_hint() {
            createPicker({
                inputOnly: true
            });
            picker.fileSearchStatus = "error";
            picker.calculationStatus = "error";
            const status = findChild(picker, "providerStatus");
            compare(status.text, "esc cancel");
            compare(status.color, Qt.color("#888f94"));
            compare(findChild(picker, "footer").opacity, 0.25);
            compare(findChild(picker, "actionHint").text, "enter accept");
        }

        function test_no_action_hint_when_filter_has_no_matches() {
            createPicker();
            const hint = findChild(picker, "actionHint");
            verify(hint !== null);
            picker.query = "no matching option";
            compare(picker.results.length, 0);
            verify(!hint.visible);
        }

        function test_narrow_card_elides_long_app_label_within_bounds() {
            createPicker({
                apps: true,
                options: [],
                width: 160
            });
            picker.applications = [application("Very long application name that cannot fit in a narrow picker card", "Application · org.example.LongName")];
            tryVerify(() => findChild(picker, "resultRow0") !== null);
            const label = findChild(picker, "resultLabel");
            verify(label !== null);
            const position = label.mapToItem(picker, 0, 0);
            compare(label.elide, Text.ElideRight);
            verify(position.x >= 0);
            verify(position.x + label.width <= picker.width);
        }

        function test_input_only_returns_typed_text_and_exposes_accept_hint() {
            createPicker({
                inputOnly: true,
                options: [],
                prompt: "Type a value…"
            });
            const search = findChild(picker, "search");
            const placeholder = findChild(picker, "searchPlaceholder");
            const hint = findChild(picker, "actionHint");
            verify(search !== null);
            verify(placeholder !== null);
            verify(hint !== null);
            compare(placeholder.text, "Type a value…");
            verify(hint.visible);
            compare(hint.text, "enter accept");
            picker.query = "arbitrary text";
            search.forceActiveFocus();
            keyClick(Qt.Key_Return);
            compare(chosen.count, 1);
            compare(chosen.signalArguments[0][0], "arbitrary text");
        }
    }
}

import QtQuick
import QtTest
import ".."
import "../Filter.js" as Filter
import "../Applications.js" as Applications
import "../Icons.js" as Icons
import "../SearchResults.js" as SearchResults

Item {
    id: fixture
    width: 800
    height: 600

    Component {
        id: pickerComponent
        Picker {}
    }

    TestCase {
        id: tests
        name: "DmenuPicker"
        when: windowShown
        property var picker

        SignalSpy {
            id: appChosen
            signalName: "appChosen"
        }
        SignalSpy {
            id: fileChosen
            signalName: "fileChosen"
        }
        SignalSpy {
            id: calculationChosen
            signalName: "calculationChosen"
        }

        SignalSpy {
            id: chosen
            signalName: "chosen"
        }
        SignalSpy {
            id: cancelled
            signalName: "cancelled"
        }

        function init() {
            picker = createTemporaryObject(pickerComponent, fixture, {
                width: 644,
                request: {
                    options: ["Audioengine 2+", "Headphones", "Microphone"],
                    inputOnly: false,
                    prompt: "Audio…",
                    width: 644,
                    minHeight: 0,
                    maxHeight: 350,
                    palette: {
                        base: "#1C1917",
                        text: "#888F94",
                        border: "#B4BDC3",
                        "selected-text": "#E0E0E0"
                    }
                }
            });
            verify(picker !== null);
            picker.height = Qt.binding(() => picker.implicitHeight);
            chosen.target = picker;
            cancelled.target = picker;
            chosen.clear();
            cancelled.clear();
            appChosen.target = picker;
            appChosen.clear();
            fileChosen.target = picker;
            fileChosen.clear();
            calculationChosen.target = picker;
            calculationChosen.clear();
        }

        function test_fuzzy_case_insensitive_preserves_original() {
            const rows = Filter.matching(["other", "󰒙  Audioengine 2+"], "AE2");
            compare(rows.length, 1);
            compare(rows[0].text, "󰒙  Audioengine 2+");
        }

        function test_empty_query_preserves_duplicates_and_order() {
            compare(Filter.matching(["b", "a", "a"], "").map(row => row.text), ["b", "a", "a"]);
        }

        function test_contiguous_match_precedes_fuzzy_match() {
            compare(Filter.matching(["a---b", "ab"], "ab")[0].text, "ab");
            const longMatch = "x".repeat(2000) + "ab";
            compare(Filter.matching(["a-b", longMatch], "ab")[0].text, longMatch);
        }

        function test_keyboard_wrap_and_accept() {
            const search = findChild(picker, "search");
            search.forceActiveFocus();
            keyClick(Qt.Key_Up);
            compare(picker.selectedIndex, 2);
            keyClick(Qt.Key_Down);
            compare(picker.selectedIndex, 0);
            keyClick(Qt.Key_Return);
            compare(chosen.count, 1);
            compare(chosen.signalArguments[0][0], "Audioengine 2+");
        }

        function test_accessible_stdin_selection_keeps_typing_focus() {
            const search = findChild(picker, "search");
            const list = findChild(picker, "results");
            search.forceActiveFocus();
            list.forceLayout();
            compare(list.Accessible.role, Accessible.List);
            compare(search.Accessible.name, "Audio…");
            verify(search.Accessible.searchEdit);
            const first = list.itemAtIndex(0);
            const second = list.itemAtIndex(1);
            compare(first.Accessible.role, Accessible.ListItem);
            compare(first.Accessible.name, "Audioengine 2+");
            compare(first.Accessible.description, "");
            verify(first.Accessible.selectable);
            verify(first.Accessible.selected);
            keyClick(Qt.Key_Down);
            verify(search.activeFocus);
            verify(!first.Accessible.selected);
            verify(second.Accessible.selected);
            verify(search.Accessible.description.includes("Selected: Headphones"));
            tryCompare(picker, "announcedSelection", "Selected: Headphones");
            keyClick(Qt.Key_Return);
            compare(chosen.count, 1);
            compare(chosen.signalArguments[0][0], "Headphones");
            keyClick(Qt.Key_H);
            compare(search.text, "h");
            verify(search.activeFocus);
        }

        function test_accessible_result_press_uses_same_activation_data() {
            return [
                {
                    tag: "stdin",
                    kind: "stdin"
                },
                {
                    tag: "app",
                    kind: "app"
                },
                {
                    tag: "file",
                    kind: "file"
                },
                {
                    tag: "calculation",
                    kind: "calculation"
                }
            ];
        }

        function test_accessible_result_press_uses_same_activation(data) {
            if (data.kind !== "stdin") {
                picker.request = Object.assign({}, picker.request, {
                    apps: true
                });
                if (data.kind === "app") {
                    picker.applications = Applications.rows([
                        {
                            id: "fixture.Editor",
                            name: "Editor",
                            genericName: "Text editor"
                        }
                    ], icon => "");
                } else if (data.kind === "file") {
                    picker.query = "report";
                    picker.fileResultQuery = "report";
                    picker.fileResults = SearchResults.fileRows([
                        {
                            name: "report.txt",
                            path: "/fixture/<report>.txt",
                            uri: "file:///fixture/report.txt"
                        }
                    ], "");
                } else {
                    picker.query = "1+1";
                    picker.calculationQuery = "1+1";
                    picker.calculationResults = SearchResults.calculationRows([
                        {
                            value: "2"
                        }
                    ], "1+1", "");
                }
            }
            const list = findChild(picker, "results");
            list.forceLayout();
            const index = data.kind === "stdin" ? 1 : 0;
            const row = list.itemAtIndex(index);
            compare(row.Accessible.role, Accessible.ListItem);
            compare(row.Accessible.name, picker.results[index].text);
            compare(row.Accessible.description, picker.results[index].detail || "");
            verify(findChild(row, "resultLabel").Accessible.ignored);
            verify(findChild(row, "resultDetail").Accessible.ignored);
            row.Accessible.pressAction();
            const spy = data.kind === "stdin" ? chosen : data.kind === "app" ? appChosen : data.kind === "file" ? fileChosen : calculationChosen;
            compare(spy.count, 1);
            compare(spy.signalArguments[0][0], data.kind === "stdin" ? "Headphones" : data.kind === "app" ? "fixture.Editor" : data.kind === "file" ? "/fixture/<report>.txt" : "2");
            compare(picker.selectedIndex, index);
            compare(chosen.count + appChosen.count + fileChosen.count + calculationChosen.count, 1);
            verify(findChild(picker, "search").activeFocus);
            picker.enabled = false;
            row.Accessible.pressAction();
            compare(spy.count, 1);
        }

        function test_accessible_selection_context_ignores_result_count_and_reflow() {
            picker.request = Object.assign({}, picker.request, {
                apps: true
            });
            picker.applications = Applications.rows([
                {
                    id: "fixture.Editor",
                    name: "Editor"
                }
            ], icon => "");
            picker.query = "editor";
            const search = findChild(picker, "search");
            search.forceActiveFocus();
            tryCompare(picker, "announcedSelection", picker.selectionDescription);
            const description = search.Accessible.description;
            const announced = picker.announcedSelection;
            picker.fileResultQuery = "editor";
            picker.fileResults = SearchResults.fileRows([
                {
                    name: "editor.txt",
                    path: "/fixture/editor.txt",
                    uri: "file:///fixture/editor.txt"
                }
            ], "");
            wait(0);
            compare(search.Accessible.description, description);
            compare(picker.announcedSelection, announced);
            keyClick(Qt.Key_Down);
            verify(search.Accessible.description.includes("Selected: editor.txt. File · /fixture/editor.txt"));
            verify(search.activeFocus);
            picker.query = "no match";
            tryCompare(picker, "announcedSelection", "No results");
            verify(search.Accessible.description.endsWith("No results"));
            keyClick(Qt.Key_Return);
            compare(fileChosen.count + appChosen.count, 0);
        }

        function test_accessible_inputonly_has_no_hidden_result_context() {
            picker.request = Object.assign({}, picker.request, {
                inputOnly: true
            });
            const search = findChild(picker, "search");
            verify(!search.Accessible.searchEdit);
            compare(search.Accessible.description, "Enter accepts typed text. Escape cancels.");
            compare(picker.selectionDescription, "");
        }

        function test_filter_resets_selection_and_no_match_cannot_accept() {
            picker.moveSelection(2);
            picker.query = "head";
            compare(picker.selectedIndex, 0);
            picker.acceptSelection();
            compare(chosen.signalArguments[0][0], "Headphones");
            chosen.clear();
            picker.query = "zzzz";
            picker.moveSelection(1);
            picker.acceptSelection();
            compare(chosen.count, 0);
        }

        function test_escape_cancels() {
            findChild(picker, "search").forceActiveFocus();
            keyClick(Qt.Key_Escape);
            compare(cancelled.count, 1);
            compare(chosen.count, 0);
        }

        function test_inputonly_returns_typed_text() {
            picker.request = Object.assign({}, picker.request, {
                inputOnly: true
            });
            picker.query = "arbitrary text";
            picker.acceptSelection();
            compare(chosen.signalArguments[0][0], "arbitrary text");
        }

        function test_height_is_bounded() {
            tryVerify(() => picker.implicitHeight > 200);
            const initial = picker.implicitHeight;
            picker.listHeightLimit = 40;
            tryVerify(() => picker.implicitHeight < initial);
        }

        function test_reopening_clears_query_selection_and_pointer_priority() {
            picker.query = "head";
            picker.keyboardSelection = false;
            picker.pointerPositionKnown = true;
            picker.resetForOpen();
            compare(picker.query, "");
            compare(picker.selectedIndex, 0);
            verify(picker.keyboardSelection);
            verify(!picker.pointerPositionKnown);
            verify(findChild(picker, "search").activeFocus);
        }

        function test_single_frame_has_no_nested_search_field_border() {
            compare(picker.border.width, 1);
            compare(findChild(picker, "searchContainer").border.width, 0);
        }

        function test_fixed_height_survives_filtering_and_no_matches() {
            populateLongList();
            picker.request = Object.assign({}, picker.request, {
                minHeight: 350
            });
            const height = picker.implicitHeight;
            picker.query = "Choice 39";
            compare(picker.results.length, 1);
            compare(picker.implicitHeight, height);
            picker.query = "no matching entry";
            compare(picker.results.length, 0);
            compare(picker.implicitHeight, height);
        }

        function test_app_catalogue_filters_nodisplay_and_disambiguates_names() {
            const rows = Applications.rows([
                {
                    id: "org.example.B",
                    name: "Editor",
                    icon: "editor"
                },
                {
                    id: "org.example.A",
                    name: "Editor",
                    icon: ""
                },
                {
                    id: "org.example.Hidden",
                    name: "Hidden",
                    noDisplay: true
                }
            ], icon => icon);
            compare(rows.length, 2);
            compare(rows[0].desktopId, "org.example.A");
            verify(rows[0].text.includes("org.example.A"));
            compare(rows[0].iconSource, "application-x-executable");
            compare(rows[1].iconSource, "editor");
        }

        function test_icon_resolution_prefers_theme_then_standalone_then_generic() {
            const loose = {
                xpra: "file:///icons/xpra.png",
                printer: "file:///icons/printer.png"
            };
            const theme = name => name === "printer" || name === "application-x-executable" ? "image://icon/" + name : "";
            compare(Icons.resolve("printer", theme, loose), "image://icon/printer");
            compare(Icons.resolve("xpra", theme, loose), "file:///icons/xpra.png");
            compare(Icons.resolve("missing", theme, loose), "image://icon/application-x-executable");
            compare(Icons.resolve("", theme, loose), "image://icon/application-x-executable");
        }

        function test_absolute_icon_paths_are_encoded_not_sent_to_theme_lookup() {
            const noLookup = name => {
                fail("unexpected theme lookup: " + name);
                return "";
            };
            compare(Icons.resolve("/icons/a #?.svg", noLookup, {}), "file:///icons/a%20%23%3F.svg");
            compare(Icons.resolve("file:///icons/a%20b.png", noLookup, {}), "file:///icons/a%20b.png");
        }

        function test_app_search_uses_name_generic_name_keywords_and_id() {
            const rows = Applications.rows([
                {
                    id: "org.example.Navigator",
                    name: "Browse",
                    genericName: "Web Browser",
                    keywords: ["internet"]
                }
            ], icon => "");
            for (const query of ["browse", "web browser", "internet", "navigator"])
                compare(Filter.matchingApplications(rows, query).length, 1);
            compare(Filter.matchingApplications(rows, "unrelated").length, 0);
        }

        function test_app_selection_emits_id_not_duplicate_name() {
            picker.request = Object.assign({}, picker.request, {
                apps: true
            });
            picker.applications = Applications.rows([
                {
                    id: "org.example.A",
                    name: "Editor"
                },
                {
                    id: "org.example.B",
                    name: "Editor"
                }
            ], icon => "");
            picker.moveSelection(1);
            picker.acceptSelection();
            compare(appChosen.count, 1);
            compare(appChosen.signalArguments[0][0], "org.example.B");
            compare(chosen.count, 0);
        }

        function test_search_first_empty_query_has_only_search_and_cannot_launch() {
            picker.request = Object.assign({}, picker.request, {
                apps: true,
                minHeight: 350
            });
            picker.applications = Applications.rows([
                {
                    id: "org.example.Editor",
                    name: "Editor"
                }
            ], icon => "");
            picker.searchFirst = true;
            verify(picker.searchIdle);
            compare(picker.results.length, 0);
            compare(picker.implicitHeight, 56);
            verify(!findChild(picker, "results").visible);
            verify(!findChild(picker, "footer").visible);
            verify(!picker.fileSearchEnabled);
            picker.acceptSelection();
            compare(appChosen.count, 0);
            picker.query = "   ";
            verify(picker.searchIdle);
            picker.acceptSelection();
            compare(appChosen.count, 0);
        }

        function test_search_first_expands_on_input_and_collapses_when_cleared() {
            picker.request = Object.assign({}, picker.request, {
                apps: true,
                minHeight: 350
            });
            picker.searchFirst = true;
            picker.applications = Applications.rows([
                {
                    id: "org.example.Editor",
                    name: "Editor"
                }
            ], icon => "");
            const compactHeight = picker.implicitHeight;
            picker.query = "edit";
            compare(picker.results.length, 1);
            compare(picker.implicitHeight, compactHeight + 32 + 16 + 350);
            verify(picker.fileSearchEnabled);
            picker.acceptSelection();
            compare(appChosen.signalArguments[0][0], "org.example.Editor");
            picker.resetForOpen();
            compare(picker.implicitHeight, compactHeight);
            compare(picker.results.length, 0);
        }

        function test_search_first_opt_out_and_explicit_apps_keep_catalogue() {
            picker.request = Object.assign({}, picker.request, {
                apps: true
            });
            picker.applications = Applications.rows([
                {
                    id: "org.example.Editor",
                    name: "Editor"
                }
            ], icon => "");
            picker.searchFirst = true;
            picker.selectedMode = "apps";
            compare(picker.results.length, 1);
            picker.selectedMode = "auto";
            compare(picker.results.length, 0);
            picker.searchFirst = false;
            compare(picker.results.length, 1);
        }

        function test_app_catalogue_change_and_empty_results_do_not_launch_stale_id() {
            picker.request = Object.assign({}, picker.request, {
                apps: true
            });
            picker.applications = Applications.rows([
                {
                    id: "org.example.A",
                    name: "Editor"
                }
            ], icon => "");
            picker.applications = [];
            picker.acceptSelection();
            compare(appChosen.count, 0);
            compare(chosen.count, 0);
        }

        function test_file_results_follow_apps_and_preserve_selected_app_when_they_arrive() {
            picker.request = Object.assign({}, picker.request, {
                apps: true
            });
            picker.applications = Applications.rows([
                {
                    id: "org.example.Eclipse",
                    name: "Eclipse"
                },
                {
                    id: "org.example.Editor",
                    name: "Editor"
                }
            ], icon => "");
            picker.query = "e";
            compare(picker.results.map(row => row.desktopId), ["org.example.Eclipse", "org.example.Editor"]);
            picker.moveSelection(1);
            compare(picker.results[picker.selectedIndex].desktopId, "org.example.Editor");
            picker.fileResultQuery = "e";
            picker.fileResults = SearchResults.fileRows([
                {
                    name: "Editor notes",
                    path: "/one/Editor notes",
                    uri: "file:///one/Editor%20notes"
                }
            ], "");
            compare(picker.results.map(row => row.kind), [undefined, undefined, "file"]);
            compare(picker.results[picker.selectedIndex].desktopId, "org.example.Editor");
        }

        function test_stale_file_results_are_not_rendered_or_selectable() {
            picker.request = Object.assign({}, picker.request, {
                apps: true
            });
            picker.applications = Applications.rows([
                {
                    id: "org.example.Editor",
                    name: "Editor"
                }
            ], icon => "");
            picker.query = "editor";
            picker.fileResultQuery = "previous query";
            picker.fileResults = SearchResults.fileRows([
                {
                    name: "stale",
                    path: "/stale",
                    uri: "file:///stale"
                }
            ], "");
            compare(picker.results.length, 1);
            picker.acceptSelection();
            compare(appChosen.count, 1);
            compare(fileChosen.count, 0);
        }

        function test_enter_on_file_result_emits_its_path_not_an_app_id() {
            picker.request = Object.assign({}, picker.request, {
                apps: true
            });
            picker.applications = Applications.rows([
                {
                    id: "org.example.Editor",
                    name: "Editor"
                }
            ], icon => "");
            picker.query = "editor";
            picker.fileResultQuery = "editor";
            picker.fileResults = SearchResults.fileRows([
                {
                    name: "editor.txt",
                    path: "/fixture/editor.txt",
                    uri: "file:///fixture/editor.txt"
                }
            ], "");
            picker.moveSelection(1);
            picker.acceptSelection();
            compare(fileChosen.count, 1);
            compare(fileChosen.signalArguments[0][0], "/fixture/editor.txt");
            compare(appChosen.count, 0);
        }

        function test_content_arrival_preserves_file_selection_and_enter_opens_content() {
            picker.request = Object.assign({}, picker.request, {
                apps: true
            });
            picker.applications = Applications.rows([
                {
                    id: "fixture.Editor",
                    name: "Editor"
                }
            ], icon => "");
            picker.query = "editor";
            picker.fileResultQuery = "editor";
            const filename = {
                name: "editor.txt",
                path: "/fixture/editor.txt",
                uri: "file:///fixture/editor.txt"
            };
            const body = {
                name: "body.txt",
                path: "/fixture/body.txt",
                uri: "file:///fixture/body.txt"
            };
            const files = {
                status: "ok",
                resultQuery: "editor",
                rows: [filename]
            };
            const contents = {
                status: "ok",
                resultQuery: "editor",
                rows: [filename, body]
            };
            picker.fileResults = SearchResults.fileRows([filename], "");
            picker.moveSelection(1);
            compare(picker.results[picker.selectedIndex].path, filename.path);
            picker.fileResults = SearchResults.combinedFiles(files, contents, "editor", "");
            compare(picker.results[picker.selectedIndex].path, filename.path);
            compare(picker.results.length, 3);
            picker.moveSelection(1);
            verify(picker.results[picker.selectedIndex].detail.startsWith("File contents · "));
            picker.acceptSelection();
            compare(fileChosen.count, 1);
            compare(fileChosen.signalArguments[0][0], body.path);
            compare(appChosen.count, 0);
            // Promoting the selected content file into filename results retains
            // its identity, even though its numerical index changes.
            files.rows = [body, filename];
            picker.fileResults = SearchResults.combinedFiles(files, contents, "editor", "");
            compare(picker.results[picker.selectedIndex].path, body.path);
            compare(picker.selectedIndex, 1);
        }

        function test_auto_calculation_mode_switches_back_to_mixed_for_a_filename() {
            picker.request = Object.assign({}, picker.request, {
                apps: true
            });
            picker.query = "1+";
            compare(picker.route.mode, "calculator");
            verify(picker.calculationEnabled);
            verify(!picker.fileSearchEnabled);
            picker.query = "src/file";
            compare(picker.route.mode, "mixed");
            verify(!picker.calculationEnabled);
            verify(picker.fileSearchEnabled);
        }

        function test_explicit_modes_route_without_provider_dependencies_data() {
            return [
                {
                    tag: "apps",
                    mode: "apps",
                    apps: true,
                    files: false,
                    calculator: false
                },
                {
                    tag: "files",
                    mode: "files",
                    apps: false,
                    files: true,
                    calculator: false
                },
                {
                    tag: "calculator",
                    mode: "calculator",
                    apps: false,
                    files: false,
                    calculator: true
                }
            ];
        }

        function test_explicit_modes_route_without_provider_dependencies(data) {
            picker.request = Object.assign({}, picker.request, {
                apps: true
            });
            picker.selectedMode = data.mode;
            picker.query = "1+1";
            compare(picker.route.apps, data.apps);
            compare(picker.fileSearchEnabled, data.files);
            compare(picker.calculationEnabled, data.calculator);
        }

        function test_calculation_results_replace_app_and_file_rows() {
            picker.request = Object.assign({}, picker.request, {
                apps: true
            });
            picker.applications = Applications.rows([
                {
                    id: "org.example.Editor",
                    name: "Editor"
                }
            ], icon => "");
            picker.fileResultQuery = "1+1";
            picker.fileResults = SearchResults.fileRows([
                {
                    name: "one",
                    path: "/fixture/one",
                    uri: "file:///fixture/one"
                }
            ], "");
            picker.query = "1+1";
            picker.calculationQuery = "1+1";
            picker.calculationResults = SearchResults.calculationRows([
                {
                    value: "2"
                }
            ], "1+1", "");
            compare(picker.results.map(row => row.kind), ["calculation"]);
        }

        function test_stale_calculation_results_are_not_actionable() {
            picker.request = Object.assign({}, picker.request, {
                apps: true
            });
            picker.query = "1+1";
            picker.calculationQuery = "previous expression";
            picker.calculationResults = SearchResults.calculationRows([
                {
                    value: "2"
                }
            ], "previous expression", "");
            compare(picker.results.length, 0);
            picker.acceptSelection();
            compare(calculationChosen.count, 0);
            compare(appChosen.count, 0);
            compare(fileChosen.count, 0);
        }

        function test_enter_on_calculation_emits_value_without_launching() {
            picker.request = Object.assign({}, picker.request, {
                apps: true
            });
            picker.query = "1+1";
            picker.calculationQuery = "1+1";
            picker.calculationResults = SearchResults.calculationRows([
                {
                    value: "2"
                }
            ], "1+1", "");
            picker.acceptSelection();
            compare(calculationChosen.count, 1);
            compare(calculationChosen.signalArguments[0][0], "2");
            compare(appChosen.count, 0);
            compare(fileChosen.count, 0);
            compare(chosen.count, 0);
        }

        function test_duplicate_file_names_keep_distinct_paths_and_keys() {
            const rows = SearchResults.fileRows([
                {
                    name: "report.txt",
                    path: "/one/report.txt",
                    uri: "file:///one/report.txt"
                },
                {
                    name: "report.txt",
                    path: "/two/report.txt",
                    uri: "file:///two/report.txt"
                }
            ], "");
            compare(rows.map(row => row.text), ["report.txt", "report.txt"]);
            compare(rows.map(row => row.detail), ["File · /one/report.txt", "File · /two/report.txt"]);
            verify(SearchResults.key(rows[0]) !== SearchResults.key(rows[1]));
        }

        function populateLongList() {
            picker.request = Object.assign({}, picker.request, {
                options: Array.from({
                    length: 40
                }, (_, index) => "Choice " + index)
            });
            const list = findChild(picker, "results");
            tryCompare(list, "count", 40);
            tryVerify(() => list.contentHeight > list.height && list.height > 300);
            return list;
        }

        function test_page_keys_move_by_visible_rows_and_clamp_at_ends() {
            const list = populateLongList();
            const page = Math.floor(list.height / picker.rowHeight);
            findChild(picker, "search").forceActiveFocus();
            keyClick(Qt.Key_PageDown);
            compare(picker.selectedIndex, page);
            verify(list.contentY > list.originY);
            keyClick(Qt.Key_PageUp);
            compare(picker.selectedIndex, 0);
            keyClick(Qt.Key_PageUp);
            compare(picker.selectedIndex, 0);
            picker.selectedIndex = 39;
            keyClick(Qt.Key_PageDown);
            compare(picker.selectedIndex, 39);
        }

        function test_native_wheel_moves_in_both_directions() {
            const list = populateLongList();
            picker.touchpadMomentum = false;
            verify(list.visible);
            waitForRendering(list);
            mouseWheel(list, 10, 10, 0, -120);
            tryVerify(() => list.contentY > list.originY);
            tryCompare(list, "moving", false);
            const destination = list.contentY;
            mouseWheel(list, 10, 10, 0, 120);
            tryVerify(() => list.contentY < destination);
            tryCompare(list, "moving", false);
            verify(list.contentY >= list.originY);
        }

        function test_native_wheel_stops_at_bounds() {
            const list = populateLongList();
            picker.touchpadMomentum = false;
            waitForRendering(list);
            list.positionViewAtEnd();
            const bottom = list.originY + list.contentHeight - list.height;
            mouseWheel(list, 10, 10, 0, -120);
            tryCompare(list, "moving", false);
            compare(list.contentY, bottom);
            list.positionViewAtBeginning();
            mouseWheel(list, 10, 10, 0, 120);
            tryCompare(list, "moving", false);
            compare(list.contentY, list.originY);
        }

        function test_native_flick_is_cancelled_data() {
            return [
                {
                    tag: "keyboard",
                    action: "keyboard"
                },
                {
                    tag: "page-key",
                    action: "page-key"
                },
                {
                    tag: "query",
                    action: "query"
                },
                {
                    tag: "reset",
                    action: "reset"
                }
            ];
        }

        function test_native_flick_is_cancelled(data) {
            const list = populateLongList();
            waitForRendering(list);
            list.contentY = list.originY + 200;
            list.flick(0, -1000);
            verify(list.flicking);
            tryVerify(() => list.contentY > list.originY + 200);
            findChild(picker, "search").forceActiveFocus();
            if (data.action === "keyboard") {
                keyClick(Qt.Key_Down);
                compare(picker.selectedIndex, 1);
            } else if (data.action === "page-key") {
                keyClick(Qt.Key_PageDown);
                compare(picker.selectedIndex, Math.floor(list.height / picker.rowHeight));
            } else if (data.action === "query") {
                picker.query = "Choice 2";
                compare(list.contentY, list.originY);
            } else {
                picker.resetForOpen();
                compare(list.contentY, list.originY);
            }
            verify(!list.flicking);
            const stopped = list.contentY;
            wait(100);
            compare(list.contentY, stopped);
        }

        function test_touchpad_scroll_controller_is_wired_to_results() {
            const list = populateLongList();
            const controller = findChild(picker, "touchpadScrollController");
            verify(controller !== null);
            compare(controller.flickable, list);
            compare(controller.target, null);
            compare(controller.speed, 3.5);
            verify(picker.touchpadMomentum);
            compare(picker.touchpadScrollScale, 3.5);
        }

        function test_hover_yields_to_keyboard_until_pointer_moves_again() {
            const list = populateLongList();
            waitForRendering(list);
            mouseMove(list, 20, 10);
            mouseMove(list, 22, 10);
            const pointerY = picker.rowHeight * 2 + 10;
            mouseMove(list, 22, pointerY);
            compare(picker.selectedIndex, 2);
            verify(!picker.keyboardSelection);
            findChild(picker, "search").forceActiveFocus();
            keyClick(Qt.Key_Down);
            compare(picker.selectedIndex, 3);
            verify(picker.keyboardSelection);
            mouseMove(list, 22, pointerY);
            compare(picker.selectedIndex, 3);
            picker.query = "Choice 2";
            compare(picker.selectedIndex, 0);
            waitForRendering(list);
            mouseMove(list, 22, pointerY);
            compare(picker.selectedIndex, 0);
            keyClick(Qt.Key_Return);
            compare(chosen.signalArguments[0][0], "Choice 2");
            mouseMove(list, 24, pointerY);
            compare(picker.selectedIndex, 2);
            verify(!picker.keyboardSelection);
        }

        function test_resize_reflow_does_not_reenable_hover_selection() {
            const list = populateLongList();
            waitForRendering(list);
            mouseMove(list, 20, 10);
            mouseMove(list, 22, 10);
            const pointerY = picker.rowHeight * 2 + 10;
            mouseMove(list, 22, pointerY);
            compare(picker.selectedIndex, 2);
            picker.query = "Choice 39";
            tryCompare(list, "height", picker.rowHeight);
            waitForRendering(list);
            compare(picker.selectedIndex, 0);
            picker.query = "";
            tryCompare(list, "height", 350);
            waitForRendering(list);
            compare(picker.selectedIndex, 0);
            // First hover event after geometry changes establishes a baseline.
            mouseMove(list, 22, pointerY);
            compare(picker.selectedIndex, 0);
            verify(picker.keyboardSelection);
            mouseMove(list, 24, pointerY);
            compare(picker.selectedIndex, 2);
        }

        function test_scrolling_under_stationary_pointer_keeps_keyboard_selection() {
            const list = populateLongList();
            picker.touchpadMomentum = false;
            waitForRendering(list);
            mouseMove(list, 20, 10);
            mouseMove(list, 22, 10);
            findChild(picker, "search").forceActiveFocus();
            keyClick(Qt.Key_Down);
            compare(picker.selectedIndex, 1);
            mouseWheel(list, 22, 10, 0, -120);
            tryVerify(() => list.contentY > list.originY);
            tryCompare(list, "moving", false);
            mouseMove(list, 22, 10);
            compare(picker.selectedIndex, 1);
            verify(picker.keyboardSelection);
        }

        function test_mouse_click_still_selects_clicked_row() {
            const list = populateLongList();
            waitForRendering(list);
            mouseClick(list, 20, picker.rowHeight + 10);
            compare(chosen.count, 1);
            compare(chosen.signalArguments[0][0], "Choice 1");
        }

        function test_content_waits_for_window_resize_before_shrinking() {
            const list = populateLongList();
            // Hold the surface at its old size while a smaller size is requested.
            picker.height = picker.implicitHeight;
            const oldHeight = picker.height;
            const oldListHeight = list.height;
            picker.query = "Choice 39";
            compare(picker.implicitHeight, picker.fixedHeight + picker.rowHeight);
            verify(picker.implicitHeight < oldHeight);
            compare(list.height, oldListHeight);
            // Simulate the compositor committing the requested geometry.
            picker.height = picker.implicitHeight;
            compare(list.height, picker.rowHeight);
            const footer = findChild(picker, "footer");
            tryCompare(footer, "y", picker.searchHeight + picker.rowHeight + 16);
            compare(footer.mapToItem(picker, 0, footer.height).y, picker.height);
        }
    }
}

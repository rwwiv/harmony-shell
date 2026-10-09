import QtQuick
import QtTest
import ".."
import "../MathQuery.js" as MathQuery
import "../SearchMode.js" as SearchMode

Item {
    TestCase {
        name: "SearchMode"

        function test_math_detection_data() {
            return [
                {
                    tag: "arithmetic",
                    query: "2 + 2",
                    expected: true
                },
                {
                    tag: "unit conversion",
                    query: "12 km to m",
                    expected: true
                },
                {
                    tag: "partial expression",
                    query: "1+",
                    expected: true
                },
                {
                    tag: "negative number",
                    query: "-1 * 3",
                    expected: true
                },
                {
                    tag: "function",
                    query: "sqrt(9)",
                    expected: true
                },
                {
                    tag: "name with dash",
                    query: "foo-bar",
                    expected: false
                },
                {
                    tag: "source path",
                    query: "src/file",
                    expected: false
                },
                {
                    tag: "programming language",
                    query: "C++",
                    expected: false
                },
                {
                    tag: "password tool",
                    query: "1password-cli",
                    expected: false
                },
                {
                    tag: "password tool phrase",
                    query: "1password-cli settings",
                    expected: false
                },
                {
                    tag: "archive application",
                    query: "7-zip",
                    expected: false
                },
                {
                    tag: "date filename",
                    query: "2026-09-18",
                    expected: false
                },
                {
                    tag: "date query",
                    query: "2026-09-18 notes",
                    expected: false
                },
                {
                    tag: "compact unit conversion",
                    query: "10km to mi",
                    expected: true
                },
                {
                    tag: "math constant subtraction",
                    query: "2-pi",
                    expected: true
                },
                {
                    tag: "scientific arithmetic",
                    query: "1e3 + 2",
                    expected: true
                },
                {
                    tag: "extension",
                    query: "report.txt",
                    expected: false
                },
                {
                    tag: "empty",
                    query: "",
                    expected: false
                }
            ];
        }

        function test_math_detection(data) {
            compare(MathQuery.isMath(data.query), data.expected);
        }

        function test_auto_mode_returns_to_mixed_for_ordinary_text() {
            compare(SearchMode.resolve("1+", "auto").mode, "calculator");
            const route = SearchMode.resolve("src/file", "auto");
            compare(route.mode, "mixed");
            verify(route.apps);
            verify(route.files);
            verify(!route.calculator);
        }

        function test_explicit_modes_override_auto_detection_data() {
            return [
                {
                    tag: "apps override math",
                    mode: "apps",
                    expected: "apps"
                },
                {
                    tag: "files override math",
                    mode: "files",
                    expected: "files"
                },
                {
                    tag: "calculator override text",
                    mode: "calculator",
                    expected: "calculator"
                }
            ];
        }

        function test_explicit_modes_override_auto_detection(data) {
            const route = SearchMode.resolve("1+1", data.mode);
            compare(route.mode, data.expected);
            compare(route.apps, data.mode === "apps");
            compare(route.files, data.mode === "files");
            compare(route.calculator, data.mode === "calculator");
        }

        function test_calculator_route_excludes_application_and_file_rows() {
            const route = SearchMode.resolve("1+1", "auto");
            const apps = [
                {
                    kind: "app",
                    desktopId: "org.example.Editor"
                }
            ];
            const files = [
                {
                    kind: "file",
                    path: "/fixture/one"
                }
            ];
            const calculations = [
                {
                    kind: "calculation",
                    value: "2"
                }
            ];
            compare(SearchMode.results(route, apps, files, calculations), calculations);
        }
    }
}

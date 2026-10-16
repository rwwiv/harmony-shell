import QtQuick
import QtTest
import "../Applications.js" as Applications

Item {
    TestCase {
        name: "LauncherExclusions"

        function test_parse_comments_blank_lines_and_crlf() {
            compare(Applications.exclusions(" # comment\r\n\n openchamber.desktop \r\nOpenchamber\n"), ["openchamber.desktop", "Openchamber"]);
        }

        function test_exact_case_sensitive_ids_with_optional_suffix() {
            const entries = [
                {
                    id: "openchamber",
                    name: "Managed"
                },
                {
                    id: "Openchamber.desktop",
                    name: "Custom"
                },
                {
                    id: "other.desktop",
                    name: "Other"
                },
                {
                    id: "hidden",
                    name: "Hidden",
                    noDisplay: true
                }
            ];
            compare(Applications.rows(entries, icon => icon, ["openchamber.desktop"]).map(row => row.desktopId), ["Openchamber.desktop", "other.desktop"]);
            compare(Applications.rows(entries, icon => icon, ["other"]).map(row => row.desktopId), ["Openchamber.desktop", "openchamber"]);
            compare(Applications.rows(entries, icon => icon, ["open"]).length, 3);
            compare(Applications.rows(entries, icon => icon).length, 3);
        }
    }
}

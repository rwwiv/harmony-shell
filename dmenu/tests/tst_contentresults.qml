import QtQuick
import QtTest
import "../SearchResults.js" as SearchResults
import "../SearchMode.js" as SearchMode

TestCase {
    name: "ContentResults"

    function row(name) {
        return { name: name, path: "/fixture/" + name, uri: "file:///fixture/" + name };
    }

    function provider(rows, status, query) {
        return { active: true, rows: rows, status: status || "ok", resultQuery: query || "needle" };
    }

    function test_filenames_first_and_content_deduplicated_by_uri() {
        const files = provider([row("zulu"), row("alpha")]);
        const contents = provider([row("alpha"), row("body"), row("body")]);
        const rows = SearchResults.combinedFiles(files, contents, "needle", "");
        compare(rows.map(r => r.text), ["zulu", "alpha", "body"]);
        verify(rows[0].detail.startsWith("File · "));
        verify(rows[2].detail.startsWith("File contents · "));
        compare(SearchResults.key(rows[2]), "file:file:///fixture/body");
        const apps = [{desktopId: "fixture.App"}];
        compare(SearchMode.results(SearchMode.resolve("needle", "auto"), apps, rows, []).map(r => r.desktopId || r.text), ["fixture.App", "zulu", "alpha", "body"]);
        compare(SearchMode.results(SearchMode.resolve("needle", "files"), apps, rows, []), rows);
    }

    function test_out_of_order_and_old_query_rows_are_gated() {
        const contents = provider([row("body")]);
        compare(SearchResults.combinedFiles(provider([], "searching"), contents, "needle", ""), []);
        compare(SearchResults.combinedFiles(provider([], "error"), contents, "needle", "").length, 1);
        compare(SearchResults.combinedFiles(provider([row("old")]), contents, "new query", ""), []);
    }

    function test_activation_requires_current_active_provider_membership() {
        const contents = provider([row("body")]);
        verify(SearchResults.hasCurrentFile(contents, "needle", "/fixture/body"));
        verify(!SearchResults.hasCurrentFile(contents, "new query", "/fixture/body"));
        verify(!SearchResults.hasCurrentFile(contents, "needle", "/arbitrary"));
        contents.active = false;
        verify(!SearchResults.hasCurrentFile(contents, "needle", "/fixture/body"));
    }

    function test_errors_remain_visible_while_other_provider_searches() {
        compare(SearchResults.fileStatus("error", "searching"), "error");
        compare(SearchResults.fileStatus("ok", "timeout"), "timeout");
        compare(SearchResults.fileStatus("ok", "searching"), "searching");
        compare(SearchResults.fileStatus("ok", "ok"), "ok");
    }
}

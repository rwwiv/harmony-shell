import QtQuick
import QtTest
import ".."
import "../components/PanelStyle.js" as SharedStyle

Item {
    id: fixture
    width: 900
    height: 700

    Component {
        id: surfaceComponent
        LauncherSurface {}
    }

    TestCase {
        name: "LauncherSurface"
        when: windowShown
        property var surface

        function init() {
            surface = createTemporaryObject(surfaceComponent, fixture, {
                searchFirst: true,
                availableWidth: 1920,
                availableHeight: 1080,
                request: {
                    apps: true,
                    options: [],
                    inputOnly: false,
                    prompt: "Search…",
                    width: 644,
                    minHeight: 350,
                    maxHeight: 350,
                    palette: {
                        base: "#1C1917",
                        text: "#888F94",
                        border: "#B4BDC3",
                        "selected-text": "#E0E0E0"
                    }
                }
            });
            verify(surface !== null);
        }

        function test_results_motion_reads_shared_disclosure_timing() {
            compare(surface.resultsMotionDuration, SharedStyle.disclosureMotionDuration);
            compare(surface.resultsMotionDuration, 180);
        }

        function test_open_close_leaves_fade_to_compositor_and_disables_input_immediately() {
            verify(!surface.enabled);
            compare(surface.opacity, 1);
            compare(surface.transform.length, 0);
            surface.opened = true;
            verify(surface.enabled);
            compare(surface.opacity, 1);
            tryCompare(findChild(surface, "search"), "activeFocus", true);
            surface.opened = false;
            verify(!surface.enabled);
            compare(surface.opacity, 1);
        }

        function test_query_growth_keeps_window_and_search_position_fixed() {
            surface.opened = true;
            const compactHeight = surface.height;
            const windowHeight = surface.windowHeight;
            const search = findChild(surface, "search");
            const searchY = search.mapToItem(fixture, 0, 0).y;
            surface.card.query = "editor";
            verify(surface.height < surface.implicitHeight);
            tryCompare(surface, "height", surface.implicitHeight);
            verify(surface.height > compactHeight);
            compare(surface.windowHeight, windowHeight);
            compare(search.mapToItem(fixture, 0, 0).y, searchY);
            surface.card.query = "";
            tryCompare(surface, "height", compactHeight);
        }

        function test_rapid_close_reopen_finishes_visible_with_cleared_query() {
            surface.opened = true;
            surface.card.query = "editor";
            surface.opened = false;
            surface.card.resetForOpen();
            surface.opened = true;
            compare(surface.card.query, "");
            verify(surface.enabled);
            compare(surface.height, surface.implicitHeight);
            tryCompare(findChild(surface, "search"), "activeFocus", true);
        }

        function test_motion_opt_out_settles_expansion_without_moving_host_or_search() {
            surface.opened = true;
            const windowHeight = surface.windowHeight;
            const search = findChild(surface, "search");
            const searchY = search.mapToItem(fixture, 0, 0).y;
            surface.card.query = "editor";
            wait(25);
            verify(surface.height < surface.implicitHeight);
            surface.animationsEnabled = false;
            compare(surface.height, surface.implicitHeight);
            verify(!surface.card.animationsEnabled);
            verify(surface.card.touchpadMomentum);
            compare(surface.windowHeight, windowHeight);
            compare(search.mapToItem(fixture, 0, 0).y, searchY);
            surface.card.query = "";
            compare(surface.height, surface.implicitHeight);
            surface.animationsEnabled = true;
            surface.card.query = "editor";
            verify(surface.height < surface.implicitHeight);
            tryCompare(surface, "height", surface.implicitHeight);
        }

        function test_close_reopen_settles_pointer_and_height_tails() {
            surface.applications = [
                {
                    desktopId: "one",
                    text: "Editor One",
                    detail: "",
                    iconSource: "",
                    searchFields: ["editor"]
                },
                {
                    desktopId: "two",
                    text: "Editor Two",
                    detail: "",
                    iconSource: "",
                    searchFields: ["editor"]
                }
            ];
            surface.opened = true;
            surface.card.query = "editor";
            tryCompare(surface, "height", surface.implicitHeight);
            const list = findChild(surface, "results");
            surface.card.pointerMoved(list.mapToItem(surface.card, 20, 10));
            surface.card.pointerMoved(list.mapToItem(surface.card, 22, surface.card.rowHeight + 10));
            const row = findChild(surface, "resultRow1");
            const motion = findChild(row, "rowPointerMotion");
            wait(40);
            verify(motion.hoverAmount > 0 && motion.hoverAmount < 1);
            surface.opened = false;
            compare(motion.hoverAmount, 1);
            verify(!motion.runningEnabled);
            surface.card.resetForOpen();
            surface.opened = true;
            compare(surface.height, surface.implicitHeight);
            compare(surface.card.query, "");
            verify(surface.card.keyboardSelection);
            wait(100);
            compare(surface.height, surface.implicitHeight);
        }
    }
}

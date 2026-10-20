import QtQuick
import QtTest
import "../OsdPlacement.js" as Placement

TestCase {
    id: tests
    name: "BarFullscreen"

    Component {
        id: fixture
        QtObject {
            id: state
            property QtObject sourceWorkspace: QtObject {
                property int id: 1
                property string name: "1"
                property bool hasFullscreen: true
                property var lastIpcObject: ({id: 1})
            }
            property QtObject destinationWorkspace: QtObject {
                property int id: 2
                property bool hasFullscreen: false
                property var lastIpcObject: ({id: 2})
            }
            property QtObject monitor: QtObject {
                property string name: "A"
                property var activeWorkspace: state.sourceWorkspace
            }
            property QtObject previousWindow: QtObject {
                property var monitor: state.monitor
                property var workspace: state.sourceWorkspace
                property var wayland: ({fullscreen: true})
            }
            property var active: previousWindow
            property var windows: [previousWindow]
            readonly property bool fullscreen: Placement.fullscreen("A", [monitor], windows, active)
        }
    }

    function test_workspace_switch_ignores_previous_fullscreen_window_data() {
        return [
            {tag: "empty", occupied: false, sourceName: "1"},
            {tag: "windowed", occupied: true, sourceName: "1"},
            {tag: "named-source", occupied: false, sourceName: "work"}
        ];
    }

    function test_workspace_switch_ignores_previous_fullscreen_window(data) {
        const state = createTemporaryObject(fixture, tests);
        state.sourceWorkspace.name = data.sourceName;
        compare(state.fullscreen, true);
        const destinationWindow = {
            monitor: state.monitor,
            workspace: state.destinationWorkspace,
            wayland: {fullscreen: false}
        };
        if (data.occupied)
            state.windows = [state.previousWindow, destinationWindow];

        // The monitor changes before activewindowv2; on an empty workspace
        // Quickshell 0.3.2 can retain the old active toplevel indefinitely.
        state.monitor.activeWorkspace = state.destinationWorkspace;
        compare(state.fullscreen, false);
        state.active = data.occupied ? destinationWindow : null;
        compare(state.fullscreen, false);

        state.monitor.activeWorkspace = state.sourceWorkspace;
        compare(state.fullscreen, true);
    }

    function test_unready_destination_recovers_without_active_window_change() {
        const state = createTemporaryObject(fixture, tests);
        state.destinationWorkspace.lastIpcObject = {};
        state.monitor.activeWorkspace = state.destinationWorkspace;
        compare(state.fullscreen, true);
        state.destinationWorkspace.lastIpcObject = {id: 2};
        compare(state.fullscreen, false);
    }

    function test_active_special_workspace_keeps_fullscreen_fallback() {
        const state = createTemporaryObject(fixture, tests);
        state.sourceWorkspace.id = -99;
        state.sourceWorkspace.name = "special:scratchpad";
        state.monitor.activeWorkspace = state.destinationWorkspace;
        compare(state.fullscreen, true);
        state.previousWindow.wayland = {fullscreen: false};
        compare(state.fullscreen, false);
    }

    function test_window_fallback_ignores_hidden_workspace() {
        const previousWorkspace = {id: 1, name: "1"};
        const workspace = {id: 2};
        const monitor = {name: "A", activeWorkspace: workspace};
        const active = {
            monitor: monitor,
            workspace: previousWorkspace,
            wayland: {fullscreen: true}
        };
        compare(Placement.fullscreen("A", [monitor], [active], active), false);
        const visible = {monitor: monitor, workspace: workspace, wayland: {fullscreen: true}};
        compare(Placement.fullscreen("A", [monitor], [active, visible], active), true);
        active.wayland = null;
        compare(Placement.fullscreen("A", [monitor], [active], active), false);
    }
}

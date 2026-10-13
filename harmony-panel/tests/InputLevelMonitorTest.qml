import QtQuick
import QtTest
import ".."
import "../InputLevel.js" as InputLevel

TestCase {
    id: test
    name: "InputLevelMonitor"
    Component {
        id: monitorFactory
        InputLevelMonitor {}
    }
    Component {
        id: nodeFactory
        QtObject {}
    }

    function makeMonitor() {
        return createTemporaryObject(monitorFactory, test, {
            node: createTemporaryObject(nodeFactory, test)
        });
    }

    function test_enabled_and_node_pass_through() {
        const state = makeMonitor();
        compare(state.monitor.node, state.node);
        compare(state.monitor.enabled, false);
        state.enabled = true;
        compare(state.monitor.enabled, true);
        state.monitor.publish([0.5], 0.5);
        verify(state.known);
        state.node = createTemporaryObject(nodeFactory, test);
        compare(state.monitor.node, state.node);
        compare(state.known, false);
        compare(state.level, 0);
        state.monitor.publish([0.2], 0.2);
        verify(state.known);
    }

    function test_known_false_until_peaks_published_after_enable() {
        const state = makeMonitor();
        compare(state.known, false);
        state.enabled = true;
        compare(state.known, false);
        // Actual native order: peaksChanged precedes peakChanged. At silence
        // there is no peakChanged at all, but a zero vector is still known.
        state.monitor.publish([0, 0], 0);
        verify(state.known);
        compare(state.level, 0);
        state.monitor.publish([], 0);
        verify(state.known, "An empty clearing vector is ignored");
        state.enabled = false;
        state.enabled = true;
        compare(state.known, false);
        state.monitor.peak = 0.4;
        compare(state.known, false, "A peak notification alone is not a published vector");
        compare(state.level, 0);
        state.monitor.publish([0], 0);
        verify(state.known);
    }

    function test_known_and_level_reset_when_disabled() {
        const state = makeMonitor();
        state.enabled = true;
        state.monitor.publish([1], 1);
        verify(state.known);
        compare(state.level, 1);
        state.enabled = false;
        compare(state.monitor.enabled, false);
        compare(state.known, false);
        compare(state.level, 0);
        state.monitor.publish([0.5], 0.5);
        compare(state.known, false);
        compare(state.level, 0);
        state.enabled = true;
        compare(state.known, false, "Previous vectors never make a new enable known");
    }

    function test_level_delegates_to_the_fraction() {
        const state = makeMonitor();
        state.enabled = true;
        for (const peak of [0, 0.1, Math.pow(10, -1 / 3), 1, 2]) {
            state.monitor.publish([peak], peak);
            verify(state.known);
            compare(state.level, InputLevel.fraction(peak));
        }
        state.monitor.publish([], 0);
        verify(state.known);
        compare(state.level, 0);
    }
}

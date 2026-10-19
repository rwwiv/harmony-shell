// The runner inserts PanelInstance's production focusPopup method here.
// This verifies ordered requests, not native compositor focus delivery.
// qmllint disable unqualified
import QtQuick
import QtTest
import ".."

TestCase {
    id: root
    name: "PopupFocus"
    when: true
    property bool ownsPopup: true
    property var coordinator: ({
            bars: [bar]
        })
    property var commits: []
    QtObject {
        id: bar
    }
    QtObject {
        id: otherBar
    }
    QtObject {
        id: sharedPopup
        property bool opened: true
    }
    QtObject {
        id: connectivityPopup
        property bool opened: true
    }
    NativeFocusHandoff {
        id: popupGrab
        opened: true
        windows: [sharedPopup, connectivityPopup].concat(root.coordinator.bars)
    }
    Connections {
        target: popupGrab.nativeGrab
        function onWindowsChanged() {
            root.commits.push(popupGrab.nativeGrab.windows.slice());
        }
    }

    // PRODUCTION_FOCUS_METHOD

    function init() {
        ownsPopup = true;
        sharedPopup.opened = true;
        connectivityPopup.opened = true;
        coordinator = {
            bars: [bar]
        };
        commits = [];
    }
    function cleanupTestCase() {
        console.info("FOCUS_RESULTS", qtest_results.passCount, qtest_results.failCount, qtest_results.skipCount);
    }
    function test_root_child_and_return_have_ordered_commits() {
        for (const popup of [sharedPopup, connectivityPopup, sharedPopup]) {
            commits = [];
            focusPopup(popup);
            compare(commits.length, 2);
            compare(commits[0].length, 1);
            compare(commits[0][0], popup);
            compare(commits[1].length, 3);
            compare(commits[1][0], sharedPopup);
            compare(commits[1][1], connectivityPopup);
            compare(commits[1][2], bar);
        }
    }
    function test_bar_membership_binding_survives_focus_selection() {
        focusPopup(sharedPopup);
        coordinator = {
            bars: [bar, otherBar]
        };
        compare(popupGrab.windows.length, 4);
        compare(popupGrab.windows[3], otherBar);
    }
    function test_retired_or_closed_surface_cannot_request_focus() {
        ownsPopup = false;
        focusPopup(sharedPopup);
        ownsPopup = true;
        connectivityPopup.opened = false;
        focusPopup(connectivityPopup);
        connectivityPopup.opened = true;
        sharedPopup.opened = false;
        focusPopup(connectivityPopup);
        compare(commits.length, 0);
    }
}

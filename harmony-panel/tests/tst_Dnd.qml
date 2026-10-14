import QtQuick
import QtTest
import ".."

TestCase {
    id: testCase
    name: "Dnd"
    visible: true
    when: windowShown
    width: 400
    height: 400
    Component {
        id: buttonComponent
        DndButton {}
    }
    SignalSpy {
        id: spy
        signalName: "toggleRequested"
    }

    function test_right_click_requires_known_idle_state() {
        const button = createTemporaryObject(buttonComponent, testCase);
        spy.target = button;
        spy.clear();
        mouseClick(button, 5, 5, Qt.RightButton);
        compare(spy.count, 0);
        button.dndEnabled = false;
        mouseClick(button, 5, 5, Qt.RightButton);
        compare(spy.count, 1);
        button.busy = true;
        mouseClick(button, 5, 5, Qt.RightButton);
        compare(spy.count, 1);
    }
    function test_bar_fixture_has_no_mode_popup() {
        const button = createTemporaryObject(buttonComponent, testCase);
        compare(button.menuComponent, null);
    }
    function test_stable_envelope_and_gap() {
        const button = createTemporaryObject(buttonComponent, testCase);
        const initialWidth = button.implicitWidth;
        compare(initialWidth, 40);
        for (const state of [true, false, null]) {
            button.dndEnabled = state;
            compare(button.inverted, state === true);
            compare(button.implicitWidth, initialWidth);
            compare(button.layoutBounds.width, 18);
        }
    }
}

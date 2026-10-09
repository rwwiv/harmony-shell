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
    Component {
        id: menuComponent
        DndMenu {}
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
    function test_menu_toggle_and_error() {
        const menu = createTemporaryObject(menuComponent, testCase);
        const action = findChild(menu, "dndToggle");
        const header = findChild(menu, "dndHeader");
        compare(header.titleLabel.font.pixelSize, 18);
        compare(menu.popupRadius, 8);
        compare(action.background.radius, 4);
        spy.target = menu;
        spy.clear();
        verify(!action.enabled);
        menu.dndEnabled = false;
        compare(action.text, "Turn on Do Not Disturb");
        mouseClick(action);
        compare(spy.count, 1);
        compare(menu.dndEnabled, false);
        menu.dndEnabled = true;
        compare(action.text, "Turn off Do Not Disturb");
        menu.errorText = "Action failed";
        compare(findChild(menu, "dndError").text, "Action failed");
        menu.busy = true;
        verify(!action.enabled);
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

import QtQuick
import QtTest
import ".."

TestCase {
    id: testCase
    name: "Recording"
    visible: true
    when: windowShown
    width: 200
    height: 100
    QtObject {
        id: controller
        property var active: true
        property string errorText: ""
        property int stops: 0
        function stop() {
            stops++;
        }
    }
    Component {
        id: buttonComponent
        RecordingButton {}
    }
    function init() {
        controller.active = true;
        controller.errorText = "";
        controller.stops = 0;
    }
    function test_pointer_keyboard_and_unknown_guard() {
        const button = createTemporaryObject(buttonComponent, testCase, {
            controller: controller
        });
        mouseClick(button);
        compare(controller.stops, 1);
        button.forceActiveFocus();
        keyClick(Qt.Key_Space);
        keyClick(Qt.Key_Return);
        compare(controller.stops, 3);
        button.Accessible.pressAction();
        compare(controller.stops, 4);
        keyClick(Qt.Key_Enter);
        compare(controller.stops, 5);
        controller.active = null;
        controller.errorText = "Recording status unavailable";
        mouseClick(button);
        keyClick(Qt.Key_Space);
        compare(controller.stops, 5);
        compare(button.errorText, controller.errorText);
        controller.active = false;
        mouseClick(button);
        compare(controller.stops, 5);
    }
}

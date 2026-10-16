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
    SignalSpy {
        id: capture
        signalName: "captureRequested"
    }
    function init() {
        controller.active = true;
        controller.errorText = "";
        controller.stops = 0;
        capture.clear();
    }
    function test_pointer_keyboard_and_unknown_guard() {
        const button = createTemporaryObject(buttonComponent, testCase, {
            controller: controller
        });
        capture.target = button;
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
        compare(capture.count, 0);
        controller.active = null;
        controller.errorText = "Recording status unavailable";
        const actions = [() => mouseClick(button), () => keyClick(Qt.Key_Space), () => keyClick(Qt.Key_Return), () => button.Accessible.pressAction(), () => keyClick(Qt.Key_Enter)];
        for (let i = 0; i < actions.length; i++) {
            actions[i]();
            compare(capture.count, i + 1, "one Capture request per unknown activation");
            compare(controller.stops, 5, "unknown never stops");
        }
        compare(button.errorText, controller.errorText);
        for (const state of [false, null]) {
            button.controller = state === null ? null : controller;
            controller.active = false;
            for (const action of actions)
                action();
            compare(controller.stops, 5);
            compare(capture.count, actions.length, "idle or absent controller never opens Capture");
        }
    }
    function test_activation_keys_refuse_autorepeat_in_both_states() {
        const button = createTemporaryObject(buttonComponent, testCase, {
            controller
        });
        capture.target = button;
        button.forceActiveFocus();
        for (const state of [true, null]) {
            controller.active = state;
            for (const key of [Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter]) {
                const stops = controller.stops;
                const requests = capture.count;
                keyPress(key);
                compare(controller.stops, stops + Number(state === true));
                compare(capture.count, requests + Number(state === null));
                button.activateKey({
                    key,
                    isAutoRepeat: true,
                    accepted: false
                });
                keyRelease(key);
                compare(controller.stops, stops + Number(state === true));
                compare(capture.count, requests + Number(state === null));
            }
        }
    }
}

pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import ".."

Item {
    id: fixture
    width: 300
    height: 120
    PopupCoordinator {
        id: coordinator
    }
    QtObject {
        id: fakePopup
        property bool opened: false
        function open() {
            opened = true;
        }
        function close() {
            opened = false;
        }
        function cancelMapping() {
            opened = false;
        }
    }
    QtObject {
        id: host
        property var popup: fakePopup
        property var selectedControl: null
    }
    QtObject {
        id: audioState
        property var node: null
        property bool microphone: false
        property bool available: false
        property bool muted: false
        property string deviceName: ""
        property var deviceRows: []
        property string actionError: ""
        property int muteCalls: 0
        function toggleMute() {
            muteCalls++;
        }
    }
    Component {
        id: moduleComponent
        ModuleButton {
            id: button
            x: 20
            y: 20
            width: 40
            popupActive: coordinator.owner === host && coordinator.current === button && host.popup.opened
            onPopupRequested: coordinator.toggle(host, button, "module", closeRequested)
        }
    }
    Component {
        id: audioComponent
        AudioButton {
            id: button
            x: 20
            y: 20
            width: 40
            controller: audioState
            popupActive: coordinator.owner === host && coordinator.current === button && host.popup.opened
            onPopupRequested: coordinator.toggle(host, button, "audio", closeRequested)
        }
    }
    TestCase {
        name: "PopupClick"
        when: windowShown
        function cleanup() {
            coordinator.dismiss();
        }
        function test_reclick_keeps_close_intent_data() {
            return [
                {
                    tag: "module-normal",
                    component: moduleComponent,
                    interrupted: false
                },
                {
                    tag: "module-dismissed-during-press",
                    component: moduleComponent,
                    interrupted: true
                },
                {
                    tag: "audio-normal",
                    component: audioComponent,
                    interrupted: false
                },
                {
                    tag: "audio-dismissed-during-press",
                    component: audioComponent,
                    interrupted: true
                }
            ];
        }
        function test_reclick_keeps_close_intent(data) {
            const button = createTemporaryObject(data.component, fixture);
            mouseClick(button);
            verify(fakePopup.opened);
            mousePress(button);
            if (data.interrupted)
                coordinator.dismiss(host);
            mouseRelease(button);
            verify(!fakePopup.opened);
            compare(coordinator.owner, null);
            verify(!button.closeRequested);
            mouseClick(button);
            verify(fakePopup.opened);
        }
        function test_other_control_and_programmatic_activation_still_toggle() {
            const first = createTemporaryObject(moduleComponent, fixture);
            const second = createTemporaryObject(audioComponent, fixture, {
                x: 100
            });
            mouseClick(first);
            mouseClick(second);
            verify(fakePopup.opened);
            compare(coordinator.current, second);
            second.popupRequested();
            verify(!fakePopup.opened);
        }
        function test_drag_out_and_right_click_do_not_toggle_popup() {
            const button = createTemporaryObject(audioComponent, fixture);
            mouseClick(button);
            mousePress(button);
            mouseMove(button, 150, 70);
            mouseRelease(button, 150, 70);
            verify(fakePopup.opened);
            const before = audioState.muteCalls;
            mouseClick(button, 10, 10, Qt.RightButton);
            compare(audioState.muteCalls, before + 1);
            verify(fakePopup.opened);
            mouseClick(button);
            verify(!fakePopup.opened);
        }
    }
}

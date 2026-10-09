import ".."
import QtQuick
import QtTest

TestCase {
    id: testCase

    function test_failed_in_flight_observation_cancels_drag_without_write() {
        const transport = createTemporaryObject(processFactory, testCase);
        const state = createTemporaryObject(stateFactory, testCase, {
            "helperProcess": transport,
            "monitors": [
                {
                    "name": "DP-1",
                    "description": "Studio display"
                }
            ]
        });
        state.observing = true;
        state.started = true;
        state.response = JSON.stringify({
            "rows": [
                {
                    "id": "DP-1",
                    "name": state.inventory()[0].name,
                    "supported": true,
                    "available": true,
                    "value": 40,
                    "error": "",
                    "busy": false
                }
            ],
            "identities": {
                "DP-1": {
                    "edid": "a"
                }
            }
        });
        transport.running = false;
        state.complete(0, 0, state.response);
        const menu = createTemporaryObject(menuFactory, testCase, {
            "brightnessController": state
        });
        const slider = findChild(menu, "brightnessSlider_DP-1");
        verify(state.refresh());
        mousePress(slider, slider.width / 2, slider.height / 2);
        mouseMove(slider, slider.width * 0.8, slider.height / 2);
        verify(slider.pressed && slider.pendingValue !== null);
        const launches = transport.launches;
        state.started = true;
        state.response = "";
        transport.running = false;
        state.complete(1, 0, "");
        compare(findChild(menu, "brightnessReading_DP-1").text, "Unknown");
        verify(!slider.enabled && !slider.handle.visible);
        compare(menu.brightnessGestureId, "");
        compare(slider.pendingValue, null);
        mouseRelease(slider, slider.width * 0.8, slider.height / 2);
        compare(transport.launches, launches);
        verify(!state.setBrightness("DP-1", 80));
    }

    name: "BrightnessInteraction"
    width: 420
    height: 520
    visible: true
    when: windowShown

    Component {
        id: stateFactory

        BrightnessState {
            observing: false
        }
    }

    Component {
        id: processFactory

        QtObject {
            property bool running: false
            property var command: []
            property int launches: 0

            signal started
            signal exited(int exitCode, int exitStatus)

            onRunningChanged: {
                if (running) {
                    launches++;
                }
            }
        }
    }

    Component {
        id: menuFactory

        ControlsMenu {
            animationsEnabled: false
        }
    }
}

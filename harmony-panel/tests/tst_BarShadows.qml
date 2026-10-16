import QtQuick
import QtTest
import ".."

Rectangle {
    id: fixture
    width: 640
    height: 180
    color: "#eeeeee"

    Component {
        id: blockComponent
        ModuleButton {
            animationsEnabled: false
            contentComponent: Rectangle {
                readonly property rect layoutBounds: Qt.rect(0, 0, 10, 28)
                implicitWidth: 10
                implicitHeight: 28
                color: "white"
            }
        }
    }
    Component {
        id: audioComponent
        AudioButtonView {}
    }
    Component {
        id: networkComponent
        NetworkButton {}
    }
    Component {
        id: clockComponent
        ClockButton {}
    }
    Component {
        id: batteryComponent
        BatteryButton {}
    }
    Component {
        id: idleComponent
        IdleButton {
            animationsEnabled: false
        }
    }
    Component {
        id: controlsComponent
        ControlsButton {
            animationsEnabled: false
        }
    }
    Component {
        id: trayComponent
        TrayModuleButton {
            animationsEnabled: false
            centerPitch: 38
            items: [
                {
                    status: 2
                }
            ]
        }
    }

    TestCase {
        name: "BarShadows"
        when: windowShown

        function init() {
            if (GraphicsInfo.api === GraphicsInfo.Software)
                skip("Requires RHI shadows");
            fixture.color = "#eeeeee";
        }

        function image(item) {
            wait(40);
            return grabImage(fixture);
        }

        function test_foreground_shadow_extends_without_input_or_layout_growth() {
            const button = createTemporaryObject(blockComponent, fixture, {
                x: 20,
                y: 20
            });
            const bounds = button.layoutBounds;
            const width = button.width;
            const height = button.height;
            const shaded = image(button);
            button.shadowEnabled = false;
            const plain = image(button);
            compare(button.layoutBounds, bounds);
            compare(button.width, width);
            compare(button.height, height);
            verify(!button.contains(Qt.point(width / 2, height + 1)), "shadow is outside input bounds");
            verify(shaded.red(35, 48) < plain.red(35, 48) - 10, "visible shadow below hit area");
            verify(shaded.red(35, 48) < shaded.red(35, 19), "shadow displaced downward");
            compare(shaded.pixel(35, 30), plain.pixel(35, 30), "opaque foreground unchanged");
            compare(shaded.pixel(21, 30), plain.pixel(21, 30), "empty button background casts no shadow");
        }

        function test_inverse_has_no_shadow() {
            const button = createTemporaryObject(idleComponent, fixture, {
                x: 20,
                y: 20,
                inhibited: true
            });
            const shaded = image(button);
            button.shadowEnabled = false;
            verify(image(button).equals(shaded), "inverse art and square identical with shadow toggle");
        }

        function test_tray_attention_dot_shares_foreground_shadow_without_bounds_growth() {
            const button = createTemporaryObject(trayComponent, fixture, {
                x: 60,
                y: 40
            });
            const dot = findChild(button, "attentionDot");
            const center = dot.mapToItem(fixture, 2.5, 2.5);
            const bounds = button.layoutBounds;
            const activeShadow = image(button);
            button.shadowEnabled = false;
            const activePlain = image(button);
            button.items = [
                {
                    status: 1
                }
            ];
            const inactivePlain = image(button);
            button.shadowEnabled = true;
            const inactiveShadow = image(button);
            let active = 0, inactive = 0;
            for (let y = Math.floor(center.y) - 2; y <= Math.floor(center.y) + 6; ++y)
                for (let x = Math.ceil(center.x + 3); x <= Math.ceil(center.x + 5); ++x) {
                    active += activePlain.red(x, y) - activeShadow.red(x, y);
                    inactive += inactivePlain.red(x, y) - inactiveShadow.red(x, y);
                }
            verify(active > inactive + 5, "the dot casts its own shadow outside its fill, through the existing slot");
            compare(button.layoutBounds, bounds);
            compare(button.width, 38);
            compare(button.height, 28);
        }

        function test_controls_attention_dot_shares_foreground_shadow_without_bounds_growth() {
            const button = createTemporaryObject(controlsComponent, fixture, {
                x: 60, y: 40, centerPitch: 38,
                notificationController: {ready: true, unseen: 2}
            });
            const dot = findChild(button, "attentionDot");
            const center = dot.mapToItem(fixture, 2.5, 2.5);
            const bounds = button.layoutBounds;
            const shaded = image(button);
            button.shadowEnabled = false;
            const plain = image(button);
            button.notificationController = null;
            const inactivePlain = image(button);
            button.shadowEnabled = true;
            const inactiveShadow = image(button);
            let active = 0, inactive = 0;
            for (let y = Math.floor(center.y) - 2; y <= Math.floor(center.y) + 6; ++y)
                for (let x = Math.ceil(center.x + 3); x <= Math.ceil(center.x + 5); ++x) {
                    active += plain.red(x, y) - shaded.red(x, y);
                    inactive += inactivePlain.red(x, y) - inactiveShadow.red(x, y);
                }
            verify(active > inactive + 5, "badge shares the slot shadow outside its fill");
            compare(button.layoutBounds, bounds);
            compare(button.width, 38);
            compare(button.height, 28);
        }

        function test_audio_mute_and_dynamic_unknown() {
            const button = createTemporaryObject(audioComponent, fixture, {
                x: 20,
                y: 20,
                muted: true
            });
            const muted = image(button);
            button.shadowEnabled = false;
            verify(image(button).equals(muted), "mute square and dark art have no shadow");
            button.muted = false;
            button.shadowEnabled = true;
            const width = button.width;
            for (const state of ["speaker", "unknown", "error", "speaker"]) {
                button.available = state !== "unknown";
                button.actionError = state === "error" ? "Failed" : "";
                button.volume = state === "speaker" ? 0.9 : 0;
                button.shadowEnabled = true;
                const shaded = image(button);
                button.shadowEnabled = false;
                const plain = image(button);
                verify(!shaded.equals(plain), state + " receives current foreground shadow");
                compare(button.width, width);
            }
        }

        function test_native_foreground_on_black_data() {
            return [
                {
                    tag: "tray-attention-alpha-mask",
                    component: trayComponent,
                    properties: {}
                },
                {
                    tag: "clock",
                    component: clockComponent,
                    properties: {
                        now: new Date(2026, 8, 29, 10, 42)
                    }
                },
                {
                    tag: "clock-unknown",
                    component: clockComponent,
                    properties: {}
                },
                {
                    tag: "wifi-off",
                    component: networkComponent,
                    properties: {
                        snapshot: {
                            available: true,
                            connected: false,
                            kind: "wifi",
                            signal: 0
                        }
                    }
                },
                {
                    tag: "speaker",
                    component: audioComponent,
                    properties: {
                        volume: 0.9
                    }
                },
                {
                    tag: "charging-alpha-mask",
                    component: batteryComponent,
                    properties: {
                        snapshot: {
                            ready: true,
                            present: true,
                            percentage: 0.72,
                            state: "Charging"
                        }
                    }
                },
                {
                    tag: "battery-unknown",
                    component: batteryComponent,
                    properties: {}
                },
                {
                    tag: "idle-unknown",
                    component: idleComponent,
                    properties: {}
                },
                {
                    tag: "controls-active-marker",
                    component: controlsComponent,
                    properties: {
                        dndEnabled: true,
                        inhibited: true
                    }
                },
                {
                    tag: "module-error",
                    component: controlsComponent,
                    properties: {
                        errorText: "Failed"
                    }
                }
            ];
        }

        function test_native_foreground_on_black(data) {
            fixture.color = "black";
            const button = createTemporaryObject(data.component, fixture, data.properties);
            button.x = 20;
            button.y = 20;
            const shaded = image(button);
            button.shadowEnabled = false;
            verify(image(button).equals(shaded), "native foreground pixels and alpha holes preserved on black");
            fixture.color = "#eeeeee";
            const plain = image(button);
            button.shadowEnabled = true;
            verify(!image(button).equals(plain), "foreground casts visible shadow on light background");
        }
    }
}

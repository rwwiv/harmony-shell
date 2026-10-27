pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".."

TestCase {
    id: tests
    name: "BarAccessibility"
    when: windowShown
    visible: true
    width: 400
    height: 100
    QtObject {
        id: audio
        property bool microphone: false
        property bool available: true
        property bool muted: false
        property var node: ({
                audio: {
                    volume: 0.5
                }
            })
        property string deviceName: "Fixture speaker"
        property var deviceRows: []
        property string actionError: ""
        property int mutes: 0
        function toggleMute() {
            mutes++;
        }
    }
    Component {
        id: moduleComponent
        ModuleButton {
            width: 38
            hint: "Fixture module"
        }
    }
    Component {
        id: audioComponent
        AudioButton {
            controller: audio
            centerPitch: 38
        }
    }
    Component {
        id: networkComponent
        NetworkButton {}
    }
    Component {
        id: batteryComponent
        BatteryButton {}
    }
    Component {
        id: controlsComponent
        ControlsButton {}
    }
    Component {
        id: clockComponent
        ClockButton {}
    }
    Component {
        id: calendarCloseSpyComponent
        SignalSpy {
            signalName: "closePopupRequested"
        }
    }
    Component {
        id: accountsStubComponent
        QtObject {
            signal finished(bool success)
        }
    }
    Component {
        id: launcherComponent
        LauncherButton {
            centerPitch: 38
        }
    }
    Component {
        id: trayModuleComponent
        TrayModuleButton {
            centerPitch: 38
            items: [
                {
                    id: "fixture"
                }
            ]
        }
    }
    Component {
        id: trayComponent
        TrayButton {}
    }
    SignalSpy {
        id: primary
        signalName: "popupRequested"
    }
    SignalSpy {
        id: secondary
        signalName: "secondaryRequested"
    }
    function init() {
        failOnWarning(/.*/);
        audio.available = true;
        audio.microphone = audio.muted = false;
        audio.mutes = 0;
        primary.clear();
        secondary.clear();
    }
    function test_controls_missed_count_is_accessible_only_and_requires_ready() {
        const button = createTemporaryObject(controlsComponent, tests, {connectivityEnabled: false});
        const original = button.Accessible.description;
        compare(button.missedNotifications, 0);
        for (const state of [{ready: true, unseen: 4}, {ready: false, unseen: 4}, {ready: true, unseen: 0}]) {
            button.notificationController = state;
            const missed = state.ready && state.unseen > 0;
            compare(button.Accessible.name, "Controls");
            compare(button.Accessible.description, original + (missed ? " · 4 missed notifications" : ""));
            compare(findChild(button, "attentionDot").visible, missed);
        }
        button.notificationController = null;
        compare(button.Accessible.description, original);
    }
    function test_calendar_handoff_forwards_close_without_changing_the_clock() {
        const runner = createTemporaryObject(accountsStubComponent, tests);
        const clock = createTemporaryObject(clockComponent, tests, {
            now: new Date(2026, 9, 1, 10, 10),
            calendarState: {
                snapshot: {
                    first: "2026-09-27",
                    last: "2026-11-08",
                    status: "ready",
                    events: []
                },
                requestRange: function (date) {}
            },
            accountsRunner: runner
        });
        const before = [clock.width, clock.height, clock.hint, clock.Accessible.name, clock.Accessible.description];
        const spy = createTemporaryObject(calendarCloseSpyComponent, tests, {
            target: clock
        });
        const urls = [];
        const menu = createTemporaryObject(clock.menuComponent, tests, {
            urlLauncher: url => {
                urls.push(url);
                return true;
            }
        });
        compare(menu.accountsRunner, runner);
        findChild(menu, "calendarWeb").clicked();
        compare(urls, ["https://calendar.google.com/calendar/r/day/2026/10/1"]);
        compare(spy.count, 1);
        compare([clock.width, clock.height, clock.hint, clock.Accessible.name, clock.Accessible.description], before);
    }
    function test_activation_data() {
        return [
            {
                tag: "module",
                component: moduleComponent
            },
            {
                tag: "audio",
                component: audioComponent
            },
            {
                tag: "controls",
                component: controlsComponent
            },
            {
                tag: "clock",
                component: clockComponent
            },
            {
                tag: "launcher",
                component: launcherComponent
            },
            {
                tag: "tray-module",
                component: trayModuleComponent
            }
        ];
    }
    function test_activation(data) {
        const button = createTemporaryObject(data.component, tests);
        primary.target = button;
        verify(button.activeFocusOnTab);
        compare(button.Accessible.role, Accessible.Button);
        verify(button.Accessible.name.length > 0);
        button.forceActiveFocus(Qt.TabFocusReason);
        compare(primary.count, 0, "Focus never activates");
        for (const key of [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space]) {
            const before = primary.count;
            keyClick(key);
            compare(primary.count, before + 1, "Exactly one activation per key");
        }
        mouseClick(button);
        compare(primary.count, 4);
        mouseClick(button, button.width / 2, button.height / 2, Qt.MiddleButton);
        compare(primary.count, 4);
        mouseClick(button, button.width / 2, button.height / 2, Qt.RightButton);
        compare(primary.count, data.tag === "tray-module" ? 5 : 4, "Only Tray maps secondary to its primary toggle");
        compare(audio.mutes, data.tag === "audio" ? 1 : 0);
        const beforeAccessible = primary.count;
        button.Accessible.pressAction();
        wait(0);
        compare(primary.count, beforeAccessible + 1, "Exactly one accessible activation");
    }
    function test_base_and_audio_toggle_guard() {
        for (const component of [moduleComponent, audioComponent]) {
            const button = createTemporaryObject(component, tests);
            primary.target = button;
            primary.clear();
            let closes = [];
            button.popupRequested.connect(() => closes.push(button.closeRequested));
            button.forceActiveFocus();
            button.popupActive = true;
            keyClick(Qt.Key_Enter);
            compare(closes.length, 1);
            compare(closes[0], true);
            compare(button.closeRequested, false);
            button.activateKey({
                accepted: false,
                isAutoRepeat: true
            });
            compare(primary.count, 1);
            button.enabled = false;
            button.activate();
            compare(primary.count, 1);
        }
    }
    function test_secondary_pointer_path() {
        const button = createTemporaryObject(moduleComponent, tests);
        primary.target = secondary.target = button;
        mouseClick(button, button.width / 2, button.height / 2, Qt.RightButton);
        compare(secondary.count, 1);
        compare(primary.count, 0);
    }
    function test_legacy_checkable_accessible_action_runs_once() {
        const tray = createTemporaryObject(trayComponent, tests);
        const expander = findChild(tray, "trayExpander");
        compare(tray.expanded, false);
        expander.Accessible.pressAction();
        compare(tray.expanded, true);
        expander.Accessible.pressAction();
        compare(tray.expanded, false);
    }
    function test_controls_hint_names_connectivity_only_with_its_tiles() {
        // PanelInstance binds connectivityEnabled to the legacy layout.
        const study = createTemporaryObject(controlsComponent, tests, {
            desktopStudyEnabled: true,
            connectivityEnabled: false
        });
        verify(!study.hint.includes("Bluetooth"), study.hint);
        verify(!study.hint.includes("Tailscale"), study.hint);
        compare(study.Accessible.description, study.hint);
        const legacy = createTemporaryObject(controlsComponent, tests);
        verify(legacy.hint.includes("Bluetooth unavailable"), legacy.hint);
        verify(legacy.hint.includes("Tailscale"), legacy.hint);
    }
    function test_names_follow_observations() {
        const network = createTemporaryObject(networkComponent, tests);
        compare(network.Accessible.name, "Network, status unavailable");
        network.snapshot = {
            available: true,
            connected: true,
            kind: "wifi",
            name: "Fixture Wi-Fi",
            address: "192.0.2.1"
        };
        compare(network.Accessible.name, "Network, Wi-Fi, Fixture Wi-Fi");
        network.snapshot = {
            available: false,
            connected: true,
            kind: "wifi",
            name: "Old Wi-Fi"
        };
        compare(network.Accessible.name, "Network, status unavailable");
        verify(!network.Accessible.description.includes("Old Wi-Fi"));
        const battery = createTemporaryObject(batteryComponent, tests);
        compare(battery.Accessible.name, "Battery unavailable");
        battery.snapshot = {
            ready: true,
            present: true,
            percentage: 0.5,
            state: "Charging"
        };
        compare(battery.Accessible.name, "Battery, 50% · Charging");
        battery.snapshot = {
            ready: true,
            present: true,
            state: "Charging"
        };
        compare(battery.Accessible.name, "Battery unavailable");
        battery.snapshot = {
            ready: false,
            present: true,
            percentage: 0.5,
            state: "Charging"
        };
        compare(battery.Accessible.name, "Battery unavailable");
        const output = createTemporaryObject(audioComponent, tests);
        compare(output.Accessible.name, "Audio output, 50%");
        audio.muted = true;
        compare(output.Accessible.name, "Audio output, muted");
        audio.available = false;
        compare(output.Accessible.name, "Audio output, unavailable");
        audio.microphone = true;
        compare(output.Accessible.name, "Microphone, unavailable");
    }
}

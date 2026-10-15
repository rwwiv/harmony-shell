// Platform hosts/grabs are replaced by the Python runner. Services are inert.
// The runner copies this beside production types and the shared directory.
// qmllint disable import unused-imports unqualified
import QtQuick
import QtTest
import ".."
import "../components"

TestCase {
    id: testCase
    name: "ProductionMotion"
    when: true
    width: 1200
    height: 800
    QtObject {
        id: screenStub
        property int width: 1200
        property int height: 800
        property string name: "fixture"
    }
    QtObject {
        id: settingsStub
        // The openDetails cases need the legacy menu and its child card.
        property var snapshot: ({
                panel: {
                    edgeInset: 12,
                    studyLayout: false
                }
            })
    }
    QtObject {
        id: fixtureServices
        property var settings: settingsStub
        property var clock: ({
                date: new Date(2026, 8, 30)
            })
        property var dndState: ({
                enabled: false,
                actionBusy: false,
                errorText: "",
                refresh: () => {}
            })
        property var idleState: ({
                enabled: false,
                actionBusy: false,
                errorText: "",
                refresh: () => {}
            })
        property var vpnState: ({
                snapshot: null,
                errorText: "",
                available: false,
                actionBusy: false,
                pending: () => false,
                shownValue: () => null
            })
        property var bluetoothState: ({
                snapshot: null,
                enabled: null,
                canToggle: false,
                actionBusy: false
            })
        property var networkState: ({
                snapshot: {
                    available: false
                }
            })
        property var batteryState: ({
                snapshot: {
                    ready: true,
                    present: true,
                    percentage: 0.5,
                    state: "Discharging",
                    onBattery: true
                }
            })
        property var bluetoothActions: ({
                errorText: ""
            })
        property var networkActions: ({
                errorText: ""
            })
        property var batteryActions: ({
                errorText: ""
            })
        property var powerProfiles: ({
                profiles: [],
                activeProfile: ""
            })
        property var audioStreams: ({
                recordingRows: [],
                playbackRows: [],
                errorText: ""
            })
        property var audioInput: ({
                node: {
                    audio: {
                        volume: 1
                    }
                },
                microphone: true,
                available: true,
                muted: false,
                deviceName: "Fixture",
                deviceRows: [],
                actionError: ""
            })
        property var audioOutput: ({
                node: {
                    audio: {
                        volume: 1
                    }
                },
                microphone: false,
                available: true,
                muted: false,
                deviceName: "Fixture",
                deviceRows: [],
                actionError: ""
            })
    }
    PopupCoordinator {
        id: fixtureCoordinator
    }
    PanelInstance {
        id: panel
        screen: screenStub
        services: fixtureServices
        coordinator: fixtureCoordinator
        animationsEnabled: false
        // Motion coverage must not instantiate the live compositor singleton.
        osdFullscreen: false
    }
    readonly property var inertPanel: panel
    QtObject {
        id: fixtureController
        property bool busy: false
        property bool checking: false
        property string errorText: ""
        property string successText: ""
        property var rows: []
        property int calls: 0
        property double calledAt: 0
        signal actionFinished(bool success)
        function refresh() {
        }
        function activate() {
            calls++;
            calledAt = Date.now();
            return true;
        }
    }
    SessionSurface {
        id: session
        controller: fixtureController
        coordinator: fixtureCoordinator
        animationsEnabled: false
    }
    CaptureSurface {
        id: capture
        controller: fixtureController
        coordinator: fixtureCoordinator
        sessionSurface: session
        animationsEnabled: false
    }
    ReminderSurface {
        id: reminder
        controller: fixtureController
        coordinator: fixtureCoordinator
        sessionSurface: session
        captureSurface: capture
        animationsEnabled: false
    }

    function checkTree(item, expected, visited) {
        if (!item || visited.includes(item))
            return 0;
        visited.push(item);
        let count = 0;
        // SelectableLabel has no decorative motion in a frame; its context menu
        // is owned and governed by the frame, not by the text's local fallback.
        if ("animationsEnabled" in item && !(item instanceof SelectableLabel)) {
            if (item.animationsEnabled !== expected)
                console.log("MOTION_MISMATCH", String(item), item.animationsEnabled, expected);
            compare(item.animationsEnabled, expected, item.objectName || String(item));
            count++;
        }
        if (item.data && typeof item.data !== "function" && typeof item.data.length === "number")
            for (const child of item.data)
                count += checkTree(child, expected, visited);
        for (const key of ["contentItem", "background", "loadedContent", "menu"])
            if (key in item)
                count += checkTree(item[key], expected, visited);
        return count;
    }
    function cleanup() {
        fixtureCoordinator.dismiss();
        settingsStub.snapshot = {
            panel: {
                edgeInset: 12,
                studyLayout: false
            }
        };
        session.close();
        capture.close();
        reminder.close();
        panel.animationsEnabled = false;
        fixtureController.calls = 0;
    }
    function cleanupTestCase() {
        console.info("MOTION_RESULTS", qtest_results.passCount, qtest_results.failCount, qtest_results.skipCount);
    }
    function test_panel_root_reaches_bar_loaded_menus_and_child() {
        for (const flag of [false, true, false]) {
            panel.animationsEnabled = flag;
            wait(0);
            compare(panel.popup.animationsEnabled, flag);
            compare(panel.childPopup.animationsEnabled, flag);
            const row = findChild(panel.bar, "panelRightContent").item;
            const count = checkTree(row, flag, []);
            verify(count >= 10);
            const workspaces = findChild(panel.bar, "panelLeftContent").item;
            compare(workspaces.animationsEnabled, flag);
            for (const button of row.children.filter(item => "menuComponent" in item && item.menuComponent !== null)) {
                panel.selectedControl = button;
                tryVerify(() => panel.popup.menu !== null);
                wait(0);
                compare(panel.popup.menu.animationsEnabled, flag);
                try {
                    verify(checkTree(panel.popup.menu, flag, []) > 0);
                } catch (error) {
                    console.log("MOTION_TREE_ERROR", String(error), error.stack);
                    throw error;
                }
            }
            const controls = findChild(row, "panelControls");
            fixtureCoordinator.toggle(panel, controls, "controls", false);
            panel.popup.menu.detailsRequested("tailscale", controls);
            tryVerify(() => panel.childPopup.menu !== null);
            compare(panel.childPopup.menu.animationsEnabled, flag);
            checkTree(panel.childPopup.menu, flag, []);
            fixtureCoordinator.dismiss();
        }
    }
    function test_outside_group_callback_closes_both_and_releases_input() {
        const controls = findChild(panel.bar, "panelControls");
        fixtureCoordinator.toggle(panel, controls, "controls", false);
        panel.popup.menu.openDetails("vpn");
        verify(panel.popup.opened && panel.childPopup.opened);
        const grab = inertPanel.testGrab;
        verify(grab.active);
        verify(grab.windows.includes(panel.popup));
        verify(grab.windows.includes(panel.childPopup));
        verify(grab.windows.includes(panel.bar));
        // Exercise the production onCleared callback, not native hit testing.
        grab.cleared();
        verify(!panel.popup.opened && !panel.childPopup.opened);
        verify(!grab.active);
        compare(fixtureCoordinator.owner, null);
        for (const popup of [panel.popup, panel.childPopup]) {
            verify(!popup.contentItem.enabled);
            const gate = popup.mask.regions[popup.mask.regions.length - 1];
            compare(gate.width, 0);
            compare(gate.height, 0);
        }
    }
    function test_layout_key_dismisses_the_popover_before_swapping_menu_and_modules() {
        const row = findChild(panel.bar, "panelRightContent").item;
        const controls = findChild(row, "panelControls");
        const connectivity = row.children.filter(item => item instanceof VpnButton || item instanceof BluetoothButton);
        compare(connectivity.length, 2);
        verify(connectivity.every(item => !item.visible));
        verify(controls.connectivityStatus !== "");
        for (const study of [true, false]) {
            fixtureCoordinator.toggle(panel, controls, "controls", false);
            tryVerify(() => panel.popup.menu !== null);
            verify(panel.popup.opened);
            verify(panel.popup.menu instanceof (study ? LegacyControlsMenu : ControlsMenu));
            const openedAtSwap = [];
            const record = () => openedAtSwap.push(panel.popup.opened);
            controls.menuComponentChanged.connect(record);
            connectivity[0].visibleChanged.connect(record);
            connectivity[1].visibleChanged.connect(record);
            settingsStub.snapshot = {
                panel: {
                    edgeInset: 12,
                    studyLayout: study
                }
            };
            controls.menuComponentChanged.disconnect(record);
            connectivity[0].visibleChanged.disconnect(record);
            connectivity[1].visibleChanged.disconnect(record);
            // No wait: the dismissal and the swap land in the same frame,
            // the dismissal first.
            compare(openedAtSwap, [false, false, false]);
            verify(!panel.popup.opened);
            compare(fixtureCoordinator.owner, null);
            compare(panel.desktopStudyEnabled, study);
            verify(connectivity.every(item => item.visible === study));
            compare(controls.connectivityEnabled, !study);
            compare(controls.connectivityStatus === "", study);
            fixtureCoordinator.toggle(panel, controls, "controls", false);
            tryVerify(() => panel.popup.menu instanceof (study ? ControlsMenu : LegacyControlsMenu));
            fixtureCoordinator.dismiss();
        }
    }
    function test_independent_surfaces_propagate_and_cancel_pending_entrance() {
        for (const surface of [session, capture, reminder]) {
            for (const flag of [false, true]) {
                surface.animationsEnabled = flag;
                surface.open(screenStub);
                wait(0);
                verify(surface.shown);
                verify(checkTree(surface.window.contentItem, flag, []) > 2);
                surface.animationsEnabled = false;
                checkTree(surface.window.contentItem, false, []);
                surface.close();
                verify(!surface.window.visible);
                wait(130);
                verify(!surface.window.visible);
                compare(fixtureController.calls, 0);
            }
        }
    }
    function test_capture_unmaps_before_handoff_and_cancel_clears_selection() {
        capture.animationsEnabled = true;
        capture.open(screenStub);
        const started = Date.now();
        capture.select("screenshot", false, false);
        verify(!capture.shown);
        verify(!capture.window.visible);
        compare(fixtureController.calls, 0);
        tryCompare(fixtureController, "calls", 1);
        verify(fixtureController.calledAt - started >= 120);
        verify(!capture.launchPending);
        capture.open(screenStub);
        capture.select("record", false, false);
        capture.close();
        wait(160);
        compare(fixtureController.calls, 1);
        verify(!capture.launchPending);
        capture.open(screenStub);
        capture.select("screenshot", false, false);
        capture.open(screenStub); // pending handoff must not reopen the surface
        verify(!capture.shown);
        capture.close();
    }
}

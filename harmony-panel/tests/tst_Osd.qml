import QtQuick
import QtTest
import ".." as Panel
import "../OsdPlacement.js" as Placement
import "../components/PanelStyle.js" as Style

TestCase {
    id: test
    name: "Osd"
    when: windowShown
    width: 400
    height: 120
    visible: true
    QtObject {
        id: device
        property bool available: true
        property bool muted: false
        property real volume: 0.5
        property var node: ({
                id: 1
            })
        property bool accept: true
        property int writes: 0
        property real requested: 0
        function setVolume(value) {
            writes++;
            requested = value;
            if (accept)
                volume = value;
        }
    }
    Panel.OsdState {
        id: state
        audioOutput: device
        audioInput: device
        duration: 180
    }
    Panel.OsdMotion {
        id: motion
        opened: state.shown
        snapshot: state.snapshot
    }
    Component {
        id: viewComponent
        Panel.OsdView {}
    }
    function test_level_presentation_has_long_track_without_text_data() {
        return [
            {
                tag: "output-zero",
                kind: "output",
                level: 0
            },
            {
                tag: "output-half",
                kind: "output",
                level: 0.5
            },
            {
                tag: "input-full",
                kind: "input",
                level: 1
            },
            {
                tag: "brightness",
                kind: "brightness",
                level: 0.65
            },
            {
                tag: "keyboard",
                kind: "keyboard",
                level: 0.33
            }
        ];
    }
    function test_level_presentation_has_long_track_without_text(data) {
        const view = createTemporaryObject(viewComponent, test, {
            snapshot: {
                kind: data.kind,
                level: data.level,
                muted: false,
                text: "unused"
            }
        });
        verify(view !== null);
        compare(view.width, Style.osdWidth);
        compare(view.height, Style.osdHeight);
        const track = findChild(view, "osdTrack");
        verify(track.visible);
        fuzzyCompare(track.width, 232.35, 0.000001);
        fuzzyCompare(view.width - track.x - track.width, 17.05, 0.000001);
        fuzzyCompare(track.height, 4.4, 0.000001);
        fuzzyCompare(track.y + track.height / 2, view.height / 2, 0.000001);
        fuzzyCompare(findChild(view, "osdFill").width, track.width * data.level, 0.000001);
        for (const name of ["osdAudioIcon", "osdStatusIcon"]) {
            const icon = findChild(view, name);
            compare(icon.width, 22);
            compare(icon.height, 22);
            fuzzyCompare(icon.width * icon.scale, 24.2, 0.000001);
            fuzzyCompare(icon.x + 11 - 11 * icon.scale, 13.2, 0.000001);
            fuzzyCompare(icon.y + 11, view.height / 2, 0.000001);
        }
        const message = findChild(view, "osdMessage");
        verify(!message.visible);
        compare(message.text, "");
    }
    function test_mute_only_empties_audio_fill_data() {
        return [
            {
                tag: "output",
                kind: "output",
                audio: true
            },
            {
                tag: "input",
                kind: "input",
                audio: true
            },
            {
                tag: "brightness",
                kind: "brightness",
                audio: false
            },
            {
                tag: "keyboard",
                kind: "keyboard",
                audio: false
            }
        ];
    }
    function test_mute_only_empties_audio_fill(data) {
        const view = createTemporaryObject(viewComponent, test);
        const track = findChild(view, "osdTrack");
        const fill = findChild(view, "osdFill");
        for (const muted of [false, true, false]) {
            const snapshot = {
                kind: data.kind,
                level: 0.65,
                muted: muted,
                text: ""
            };
            view.snapshot = snapshot;
            verify(view.hasLevel);
            verify(track.visible);
            fuzzyCompare(fill.width, data.audio && muted ? 0 : track.width * 0.65, 0.000001);
            compare(snapshot.level, 0.65);
            compare(view.snapshot.level, 0.65);
        }
        view.snapshot = {
            kind: data.kind,
            level: -1,
            muted: true,
            text: ""
        };
        verify(!view.hasLevel);
        verify(!track.visible);
        verify(findChild(view, "osdMessage").visible);
        compare(findChild(view, "osdMessage").text, "—");
        compare(view.snapshot.level, -1);
        compare(device.writes, 0);
    }
    function test_custom_message_replaces_track_and_keeps_geometry() {
        const view = createTemporaryObject(viewComponent, test, {
            snapshot: {
                kind: "touchpad",
                level: -1,
                muted: false,
                text: "Touchpad disabled"
            }
        });
        verify(view !== null);
        compare(view.width, Style.osdWidth);
        compare(view.height, Style.osdHeight);
        verify(!findChild(view, "osdTrack").visible);
        const message = findChild(view, "osdMessage");
        verify(message.visible);
        compare(message.text, "Touchpad disabled");
        fuzzyCompare(message.width, 232.35, 0.000001);
        // Qt exports QQmlApplication metadata, without QGuiApplication's font.
        // qmllint disable missing-property
        compare(message.font.family, Qt.application.font.family);
        // qmllint enable missing-property
        compare(message.font.pixelSize, Math.round(Style.primarySize * Style.osdScale));
        compare(message.scale, 1);
        compare(message.textFormat, Text.PlainText);
        view.snapshot = {
            kind: "output",
            level: 1,
            muted: false,
            text: ""
        };
        verify(!message.visible);
        compare(message.text, "");
        compare(view.width, Style.osdWidth);
        fuzzyCompare(findChild(view, "osdTrack").width, 232.35, 0.000001);
    }
    function init() {
        state.dismiss();
        state.screens = [];
        state.screens = [
            {
                name: "A"
            },
            {
                name: "B"
            }
        ];
        state.focusedScreen = "B";
        device.available = true;
        device.node = {
            id: 1
        };
        device.muted = false;
        device.volume = 0.5;
        device.accept = true;
        device.writes = 0;
        motion.animationsEnabled = false;
    }
    function test_startup_and_passive_changes_stay_quiet() {
        verify(!state.shown);
        device.volume = 0.2;
        device.muted = true;
        verify(!state.shown);
        compare(device.writes, 0);
    }
    function test_native_delta_and_zero_presentation_only() {
        verify(showAudio("output", 5));
        compare(state.snapshot.level, 0.55);
        compare(state.targetScreen.name, "B");
        compare(device.writes, 1);
        device.volume = 0;
        device.muted = true;
        verify(showAudio("input", 0));
        compare(device.writes, 1);
        compare(state.snapshot.level, 0);
        verify(state.snapshot.muted);
        compare(state.snapshot.kind, "input");
        verify(showAudio("output", -100));
        compare(device.volume, 0);
        verify(showAudio("output", 100));
        compare(device.volume, 1);
    }
    function test_unavailable_and_failed_readback_never_claim_success() {
        device.available = false;
        verify(!state.audio("output", 5, ""));
        verify(!state.shown);
        device.available = true;
        device.accept = false;
        verify(state.audio("output", 5, ""));
        verify(!state.shown);
        verify(state.audio("output", 5, ""));
        compare(Math.round(device.requested * 100), 60);
        device.volume = 0.6;
        verify(!state.shown);
        compare(state.confirm(state.pending.serial, 0.6, false), "shown");
        verify(state.shown);
        compare(state.snapshot.level, 0.6);
        state.dismiss();
        verify(state.audio("output", 5, ""));
        wait(750);
        compare(state.pending, null);
        verify(!state.shown);
    }

    function showAudio(direction, delta) {
        const ticket = state.audio(direction, delta, "");
        return ticket && state.confirm(ticket, device.volume, device.muted) === "shown";
    }

    function test_optimistic_assignment_and_stale_confirm_stay_quiet() {
        const first = state.audio("output", 5, "");
        verify(!state.shown);
        compare(device.volume, 0.55);
        compare(state.confirm(first, 0.5, false), "pending");
        const second = state.audio("output", 5, "");
        compare(state.confirm(first, 0.55, false), "stale");
        verify(!state.shown);
        compare(state.confirm(second, 0.6, false), "shown");
    }
    function test_unbalanced_channels_compare_wpctl_channel_zero_not_average() {
        device.node = {
            id: 1,
            audio: {
                volumes: [0.4, 0.6]
            }
        };
        const ticket = state.audio("output", 5, "");
        compare(device.requested, 0.55);
        // wpctl reports channel zero: 0.4 * (0.55 / 0.5) = 0.44.
        compare(state.confirm(ticket, 0.55, false), "pending");
        compare(state.confirm(ticket, 0.44, false), "shown");
        compare(state.snapshot.level, 0.44);
        device.node = {
            id: 1
        };
    }
    function test_interleaved_feedback_keeps_every_unobserved_delta() {
        device.accept = false;
        state.audio("output", 5, "");
        state.present("keyboard", 0.3, "", "");
        state.audio("input", 1, "");
        state.audio("output", 5, "");
        compare(device.writes, 3);
        compare(Math.round(device.requested * 100), 60);
        compare(state.confirm(state.pending.serial, 0.6, false), "shown");
    }
    function test_screen_selection_and_removal() {
        state.present("keyboard", 0, "", "");
        compare(state.targetScreen.name, "B");
        state.focusedScreen = "A";
        compare(state.targetScreen.name, "B");
        state.present("brightness", 1, "", "");
        compare(state.targetScreen.name, "A");
        state.focusedScreen = "unknown";
        state.present("brightness", 0.2, "", "");
        compare(state.targetScreen.name, "A");
        verify(!state.present("brightness", 1, "", "removed"));
        state.screens = [state.screens[1]];
        verify(!state.shown);
        verify(!motion.mapped);
        verify(!state.audio("output", 1, "removed"));
    }
    function test_stale_audio_does_not_replace_new_event() {
        device.accept = false;
        state.audio("output", 5, "");
        state.present("keyboard", 0.3, "", "");
        device.volume = 0.55;
        compare(state.snapshot.kind, "keyboard");
        compare(state.snapshot.level, 0.3);
    }
    function test_repeat_restarts_inactivity() {
        state.present("keyboard", 0.1, "", "");
        wait(120);
        state.present("keyboard", 0.2, "", "");
        wait(120);
        verify(state.shown);
        compare(state.snapshot.level, 0.2);
        tryCompare(state, "shown", false, 200);
        verify(!motion.mapped);
    }
    function test_expiry_and_dismiss_unmap_immediately_for_compositor_fade() {
        motion.animationsEnabled = true;
        state.present("brightness", 0.5, "", "");
        verify(motion.mapped);
        compare(motion.amount, 1);
        state.dismiss();
        verify(!motion.mapped);
        state.present("brightness", 0.6, "", "");
        motion.animationsEnabled = false;
        compare(motion.amount, 1);
        state.dismiss();
        compare(motion.amount, 0);
        verify(!motion.mapped);
        motion.animationsEnabled = true;
        state.present("brightness", 0.5, "", "");
        tryCompare(state, "shown", false, 300);
        verify(!motion.mapped);
        compare(motion.snapshot.level, 0.5);
    }
    function test_placement_recomputes_after_screen_resize() {
        compare(Placement.top(1080, 44), 842);
        compare(Placement.top(1440, 44), 1130);
        compare(Placement.top(1080, 44), 842);
    }

    function test_fullscreen_placement_uses_target_monitor_native_state() {
        const workspaceA = {
            id: 1
        };
        const workspaceB = {
            id: 2
        };
        const monitorA = {
            name: "A",
            activeWorkspace: workspaceA
        };
        const monitorB = {
            name: "B",
            activeWorkspace: workspaceB
        };
        const active = {
            monitor: monitorA,
            workspace: workspaceA,
            wayland: {
                fullscreen: false
            }
        };
        const other = {
            monitor: monitorB,
            workspace: workspaceB,
            wayland: {
                fullscreen: true
            }
        };
        compare(Placement.fullscreen("A", [monitorA, monitorB], [active, other], active), false);
        compare(Placement.fullscreen("B", [monitorA, monitorB], [active, other], active), true);
        active.wayland = null;
        compare(Placement.fullscreen("A", [monitorA, monitorB], [active, other], active), true);
        other.workspace = workspaceA;
        compare(Placement.fullscreen("B", [monitorA, monitorB], [active, other], active), false);
        compare(Placement.fullscreen("unknown", [monitorA], [], null), true);
    }
    function test_workspace_fullscreen_readiness_and_authority() {
        const workspace = {
            id: 1,
            hasFullscreen: false,
            lastIpcObject: ({})
        };
        const monitor = {
            name: "A",
            activeWorkspace: workspace
        };
        const active = {
            monitor: monitor,
            workspace: workspace,
            wayland: {
                fullscreen: false
            }
        };
        compare(Placement.fullscreen("A", [monitor], [active], active), true);
        workspace.lastIpcObject = {
            id: 1
        };
        compare(Placement.fullscreen("A", [monitor], [active], active), false);
        workspace.hasFullscreen = true;
        compare(Placement.fullscreen("A", [monitor], [active], active), true);
        workspace.hasFullscreen = false;
        active.wayland.fullscreen = true;
        // Workspace state is compositor-owned, unlike client-requested fullscreen.
        compare(Placement.fullscreen("A", [monitor], [active], active), false);
        active.workspace = {
            id: -99
        };
        compare(Placement.fullscreen("A", [monitor], [active], active), true);
        active.wayland.fullscreen = false;
        compare(Placement.fullscreen("A", [monitor], [active], active), false);
    }
    function test_custom_validation() {
        verify(state.present("keyboard", 0, "", ""));
        compare(state.snapshot.level, 0);
        verify(!state.present("execute", 0, "", ""));
        verify(!state.present("brightness", NaN, "", ""));
        verify(!state.present("brightness", 2, "", ""));
        verify(state.present("touchpad", -1, "Touchpad disabled", ""));
        compare(state.snapshot.text, "Touchpad disabled");
    }
}

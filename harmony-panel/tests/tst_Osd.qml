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
    QtObject {
        id: microphone
        property bool available: true
        property bool muted: false
        property real volume: 0.5
        property var node: ({
                id: 2
            })
        function setVolume(value) {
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
        state.audioInput = device;
        device.available = true;
        device.node = {
            id: 1
        };
        device.muted = false;
        device.volume = 0.5;
        device.accept = true;
        device.writes = 0;
        microphone.available = true;
        microphone.node = {
            id: 2
        };
        microphone.muted = false;
        microphone.volume = 0.5;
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
    function test_external_ticket_displays_each_live_volume_change_in_order() {
        const ticket = state.audio("output", 5, "", true);
        verify(ticket);
        const pending = state.pending;
        const sequence = state.sequence;
        verify(pending.externalWrite);
        verify(!state.shown);
        for (const level of [0.55, 0.6, 0.65]) {
            device.volume = level;
            verify(state.shown);
            compare(state.snapshot.kind, "output");
            compare(state.snapshot.level, level);
            compare(state.snapshot.muted, false);
            compare(state.snapshot.text, "");
            compare(state.targetScreen.name, "B");
            verify(state.pending === pending);
            verify(state.outputTarget === pending);
            compare(pending.serial, ticket);
            verify(!pending.writeCompleted);
            compare(state.sequence, sequence);
        }
        // The resident, not the native setter, owns the write.
        compare(device.writes, 0);
        // The queue has not drained yet, so the readback is not due.
        compare(state.confirm(ticket, 0.65, false), "pending");
        state.externalWriteFinished(pending);
        compare(state.confirm(ticket, 0.65, false), "shown");
        compare(state.snapshot.level, 0.65);
        compare(state.pending, null);
    }
    function test_burst_of_admissions_shows_every_reported_step_in_order() {
        const reported = [];
        const shown = [];
        for (let step = 1; step <= 20; step++) {
            verify(state.audio("output", 1, "", true));
            // The node applies half of each requested percent.
            device.volume = 0.5 + step * 0.005;
            reported.push(device.volume);
            shown.push(state.snapshot.level);
        }
        verify(state.shown);
        compare(shown.length, 20);
        for (let index = 0; index < 20; index++)
            compare(shown[index], reported[index], "step " + (index + 1));
        compare(device.writes, 0);
        // The request (70%) is never what is shown (60%).
        compare(Math.round(state.pending.expected * 100), 70);
        compare(Math.round(state.snapshot.level * 100), 60);
    }
    function test_live_change_without_a_ticket_stays_quiet() {
        compare(state.pending, null);
        const before = state.snapshot;
        device.volume = 0.7;
        device.muted = true;
        verify(!state.shown);
        verify(state.snapshot === before);
        compare(device.writes, 0);
    }
    function test_native_ticket_never_displays_from_live_change_until_confirm() {
        // The native setter assigns the node's volume before any server report.
        const ticket = state.audio("output", 5, "");
        verify(ticket);
        verify(!state.pending.externalWrite);
        compare(device.writes, 1);
        compare(device.volume, 0.55);
        verify(!state.shown);
        device.volume = 0.6;
        device.muted = true;
        verify(!state.shown);
        compare(state.confirm(ticket, 0.55, false), "shown");
        verify(state.shown);
        compare(state.snapshot.level, 0.55);
        compare(state.snapshot.muted, false);
    }
    function test_other_direction_service_change_is_ignored_data() {
        return [
            {
                tag: "input-ticket-output-change",
                ticket: "input",
                other: "output"
            },
            {
                tag: "output-ticket-input-change",
                ticket: "output",
                other: "input"
            }
        ];
    }
    function test_other_direction_service_change_is_ignored(data) {
        state.audioInput = microphone;
        const services = {
            input: microphone,
            output: device
        };
        verify(state.audio(data.ticket, 5, "", true));
        services[data.other].volume = 0.9;
        services[data.other].muted = true;
        verify(!state.shown);
        // The ticket's own service is live, so the silence above is not vacuous.
        services[data.ticket].volume = 0.55;
        verify(state.shown);
        compare(state.snapshot.kind, data.ticket);
        compare(state.snapshot.level, 0.55);
        compare(state.snapshot.muted, false);
    }
    function test_observe_audio_shows_nothing_for_the_other_direction() {
        verify(state.audio("output", 5, "", true));
        // One fake backs both directions here, so only the ticket's kind decides.
        state.observeAudio("input");
        verify(!state.shown);
        state.observeAudio("output");
        verify(state.shown);
        compare(state.snapshot.kind, "output");
        compare(state.snapshot.level, 0.5);
    }
    function test_live_change_after_confirm_or_cancel_shows_nothing_data() {
        return [
            {
                tag: "confirm"
            },
            {
                tag: "cancel"
            }
        ];
    }
    function test_live_change_after_confirm_or_cancel_shows_nothing(data) {
        const ticket = state.audio("output", 5, "", true);
        device.volume = 0.55;
        verify(state.shown);
        if (data.tag === "confirm") {
            state.externalWriteFinished(state.pending);
            compare(state.confirm(ticket, 0.55, false), "shown");
        } else {
            state.cancelAudio(ticket);
        }
        compare(state.pending, null);
        state.dismiss();
        const before = state.snapshot;
        device.volume = 0.6;
        device.muted = true;
        verify(!state.shown);
        verify(state.snapshot === before);
    }
    function test_live_mute_follows_the_service() {
        verify(state.audio("output", 5, "", true));
        verify(!state.shown);
        device.muted = true;
        verify(state.shown);
        compare(state.snapshot.muted, true);
        compare(state.snapshot.level, 0.5);
        device.volume = 0.55;
        compare(state.snapshot.muted, true);
        compare(state.snapshot.level, 0.55);
        device.muted = false;
        compare(state.snapshot.muted, false);
        compare(state.snapshot.level, 0.55);
    }
    function test_changed_node_or_unavailable_service_shows_nothing_data() {
        return [
            {
                tag: "node-changed"
            },
            {
                tag: "unavailable"
            }
        ];
    }
    function test_changed_node_or_unavailable_service_shows_nothing(data) {
        verify(state.audio("output", 5, "", true));
        const ticket = state.pending;
        if (data.tag === "node-changed")
            device.node = {
                id: 2
            };
        else
            device.available = false;
        // checkAudio() already cancelled the ticket. Restore it so that only
        // observeAudio's own checks stand between the change and the display.
        compare(state.pending, null);
        state.pending = ticket;
        state.observeAudio("output");
        verify(!state.shown);
        device.volume = 0.6;
        verify(!state.shown);
        compare(state.pending, null);
    }
    function test_non_finite_live_volume_shows_nothing() {
        verify(state.audio("output", 5, "", true));
        device.volume = NaN;
        verify(!state.shown);
        device.volume = 0.55;
        verify(state.shown);
        compare(state.snapshot.level, 0.55);
    }
    function test_read_only_external_ticket_does_not_display_live() {
        const ticket = state.audio("output", 0, "", true);
        verify(ticket);
        verify(state.pending.readOnly);
        device.volume = 0.6;
        device.muted = true;
        verify(!state.shown);
        // The readback stays the only source for a presentation-only ticket.
        compare(state.confirm(ticket, 0.6, true), "shown");
        compare(state.snapshot.level, 0.6);
        compare(state.snapshot.muted, true);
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

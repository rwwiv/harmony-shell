import QtQuick
import QtTest
import ".."
import "../components" as Shared
import "../components/PanelStyle.js" as Style

TestCase {
    id: test
    name: "AudioDeviceState"
    Component {
        id: processFactory
        QtObject {
            property var command: []
            property bool running: false
            property int launches: 0
            signal started
            signal exited(int exitCode, int exitStatus)
            onRunningChanged: if (running)
                launches++
        }
    }
    Component {
        id: audioFactory
        QtObject {
            property real volume: 0.5
            property bool muted: false
            property bool refuseWrites: false
            property var writes: []
        }
    }
    Component {
        id: serviceFactory
        QtObject {
            property bool ready: true
            property var defaultAudioSink: null
            property var defaultAudioSource: null
            property var preferredDefaultAudioSink: null
            property var preferredDefaultAudioSource: null
            property QtObject nodes: QtObject {
                property var values: []
            }
        }
    }
    Component {
        id: stateFactory
        AudioDeviceState {
            node: microphone ? pipewire.defaultAudioSource : pipewire.defaultAudioSink
            switchTimeout: 40
        }
    }
    Component {
        id: buttonFactory
        AudioButton {}
    }

    function makeState(microphone) {
        const service = createTemporaryObject(serviceFactory, test);
        const sink = makeNode(1, true);
        const otherSink = makeNode(2, true);
        const source = makeNode(3, false);
        service.defaultAudioSink = sink;
        service.defaultAudioSource = source;
        service.nodes.values = [sink, otherSink, source];
        return createTemporaryObject(stateFactory, test, {
            pipewire: service,
            microphone: !!microphone,
            mixerProcess: createTemporaryObject(processFactory, test)
        });
    }

    function makeNode(nodeId, isSink) {
        const control = createTemporaryObject(audioFactory, test);
        const audio = {};
        Object.defineProperty(audio, "volume", {
            get: () => control.volume,
            set: value => control.volume = value
        });
        Object.defineProperty(audio, "muted", {
            get: () => control.muted,
            set: value => {
                control.writes = control.writes.concat([value]);
                if (!control.refuseWrites)
                    control.muted = value;
            }
        });
        return {
            id: nodeId,
            ready: true,
            isStream: false,
            isSink: isSink,
            nickname: "Device",
            audio: audio,
            audioControl: control
        };
    }

    function makeButton(state) {
        return createTemporaryObject(buttonFactory, test, {
            controller: state
        });
    }

    function makeMenu(button) {
        const menu = button.menuComponent.createObject(test);
        verify(menu !== null);
        return menu;
    }

    function test_two_views_serialize_mixer_and_survive_origin_destruction() {
        const state = makeState(false);
        const first = makeButton(state);
        const second = makeButton(state);
        const firstMenu = makeMenu(first);
        const secondMenu = makeMenu(second);
        let closed = false;
        first.closePopupRequested.connect(() => closed = true);
        state.mixerProcess.runningChanged.connect(() => {
            if (state.mixerProcess.running)
                test.verify(closed, "Close signal must precede launch");
        });
        firstMenu.mixerRequested();
        compare(state.mixerProcess.launches, 1);
        compare(state.mixerProcess.command, ["timeout", "--kill-after=1s", "10s", "omarchy-launch-audio"]);
        state.mixerProcess.started();
        secondMenu.mixerRequested();
        compare(state.mixerProcess.launches, 1);
        firstMenu.destroy();
        first.destroy();
        wait(0);
        verify(state.mixerProcess.running);
        state.mixerProcess.running = false;
        state.mixerProcess.exited(124, 0);
        compare(second.actionError, "Could not open audio mixer.");
        compare(secondMenu.mixerError, second.actionError);
        secondMenu.mixerRequested();
        compare(state.mixerProcess.launches, 2);
        compare(second.actionError, "");
        secondMenu.destroy();
    }

    function test_unconfirmed_switch_survives_origin_destruction() {
        const state = makeState(false);
        const first = makeButton(state);
        const second = makeButton(state);
        const menu = makeMenu(first);
        menu.deviceRequested(2);
        compare(state.pipewire.preferredDefaultAudioSink.id, 2);
        compare(state.pendingDevice, 2);
        menu.destroy();
        first.destroy();
        tryCompare(state, "pendingDevice", -1);
        compare(second.actionError, "Device switch was not confirmed.");
        compare(second.node.id, 1);
    }

    function test_latest_switch_confirmation_is_shared() {
        const state = makeState(false);
        const first = makeButton(state);
        const second = makeButton(state);
        const menu = makeMenu(first);
        const otherMenu = makeMenu(second);
        menu.deviceRequested(2);
        otherMenu.deviceRequested(1);
        compare(state.pendingDevice, -1);
        wait(70);
        compare(state.actionError, "");
        menu.deviceRequested(2);
        compare(first.node, second.node);
        menu.destroy();
        first.destroy();
        wait(0);
        state.pipewire.defaultAudioSink = state.pipewire.nodes.values[1];
        compare(state.pendingDevice, -1);
        compare(second.node.id, 2);
        wait(70);
        compare(second.actionError, "");
        otherMenu.destroy();
    }

    function test_input_output_actions_are_independent_and_readiness_gated() {
        const output = makeState(false);
        const input = createTemporaryObject(stateFactory, test, {
            pipewire: output.pipewire,
            microphone: true,
            mixerProcess: createTemporaryObject(processFactory, test)
        });
        output.openMixer();
        input.openMixer();
        compare(output.mixerProcess.launches, 1);
        compare(input.mixerProcess.launches, 1);
        compare(input.mixerProcess.command.slice(-2), ["-v", "recording"]);
        input.toggleMute();
        verify(input.muted);
        verify(!output.muted);
        input.setVolume(2);
        compare(input.volume, 1);
        input.setVolume(NaN);
        compare(input.volume, 1);
        input.selectDevice(1);
        verify(input.actionError.includes("no longer available"));
        compare(input.pipewire.preferredDefaultAudioSource, null);
        input.selectDevice(3);
        compare(input.pipewire.preferredDefaultAudioSource, input.node);
        input.pipewire.ready = false;
        input.toggleMute();
        input.setVolume(0);
        verify(input.node.audio.muted);
        compare(input.node.audio.volume, 1);
        verify(!input.available);
    }

    function test_start_failure_is_shared_and_retry_clears_error() {
        const state = makeState(false);
        const first = makeButton(state);
        const second = makeButton(state);
        state.openMixer();
        state.mixerProcess.running = false;
        compare(first.actionError, "Could not open audio mixer.");
        compare(first.actionError, second.actionError);
        state.openMixer();
        compare(second.actionError, "");
        state.mixerProcess.started();
        state.mixerProcess.running = false;
        state.mixerProcess.exited(0, 0);
        compare(second.actionError, "");
    }

    function test_mute_press_writes_inverse_and_shows_it_at_once() {
        for (const microphone of [false, true]) {
            const state = makeState(microphone);
            const button = makeButton(state);
            const menu = makeMenu(button);
            const slider = findChild(menu, "volumeSlider");
            const fill = findChild(slider, "sliderFill");
            const live = Shared.PopupStyle.foreground;
            const mutedInk = Shared.PopupStyle.disabledText;
            for (const value of [true, false]) {
                state.toggleMute();
                compare(state.muted, value);
                compare(button.muted, value);
                compare(menu.muted, value);
                verify(menu.ownFlip);
                compare(state.actionError, "");
                wait(Style.stateMotionDuration / 4);
                verify(!state.ownFlip);
                verify(fill.color.r > mutedInk.r && fill.color.r < live.r, "Native echo starts a blend that survives clearing its mark");
                verify(slider.handle.color.r > mutedInk.r && slider.handle.color.r < live.r);
                tryCompare(fill, "color", value ? mutedInk : live);
                tryCompare(slider.handle, "color", value ? mutedInk : live);
            }
            compare(state.node.audioControl.writes, [true, false]);
            wait(150);
            compare(state.node.audioControl.writes, [true, false], "No queued replay or readback");
            menu.destroy();
        }
    }

    function test_mute_write_that_does_not_take_sets_actionError() {
        for (const microphone of [false, true]) {
            const state = makeState(microphone);
            const button = makeButton(state);
            const menu = makeMenu(button);
            state.node.audioControl.refuseWrites = true;
            for (const current of [false, true]) {
                state.node.audioControl.muted = current;
                wait(0);
                state.toggleMute();
                compare(state.muted, current);
                compare(button.muted, current);
                compare(menu.muted, current);
                compare(state.actionError, current ? "Unmute was not confirmed." : "Mute was not confirmed.");
                verify(!state.ownFlip);
            }
            compare(state.node.audioControl.writes, [true, false]);
            state.node.audioControl.refuseWrites = false;
            state.toggleMute();
            compare(state.actionError, "");
            menu.destroy();
        }
    }

    function test_server_disagreement_arrives_as_an_unmarked_flip() {
        for (const microphone of [false, true]) {
            const state = makeState(microphone);
            state.toggleMute();
            wait(0);
            verify(!state.ownFlip);
            state.node.audioControl.muted = false;
            compare(state.muted, false);
            verify(!state.ownFlip);
            compare(state.actionError, "");
            compare(state.node.audioControl.writes, [true]);
        }
    }

    function test_key_flip_readback_first_marks_yours() {
        for (const microphone of [false, true]) {
            const state = makeState(microphone);
            const menu = makeMenu(makeButton(state));
            state.keyReadback(true);
            verify(state.ownFlip);
            verify(menu.ownFlip);
            compare(state.muted, false, "Admission never writes the native value");
            state.node.audioControl.muted = true;
            compare(menu.muted, true);
            wait(0);
            verify(!state.ownFlip);
            compare(state.node.audioControl.writes, []);
            menu.destroy();
        }
    }

    function test_key_flip_observation_first_jumps_and_late_mark_moves_nothing() {
        for (const microphone of [false, true]) {
            const state = makeState(microphone);
            const menu = makeMenu(makeButton(state));
            state.node.audioControl.muted = true;
            compare(menu.muted, true);
            verify(!menu.ownFlip);
            state.keyReadback(true);
            verify(!state.ownFlip);
            compare(menu.muted, true);
            compare(state.node.audioControl.writes, []);
            menu.destroy();
        }
    }

    function test_flip_without_admission_jumps() {
        for (const microphone of [false, true]) {
            const state = makeState(microphone);
            const menu = makeMenu(makeButton(state));
            state.node.audioControl.muted = true;
            compare(menu.muted, true);
            verify(!menu.ownFlip);
            compare(state.actionError, "");
            compare(state.node.audioControl.writes, []);
            menu.destroy();
        }
    }

    function test_unchanged_readback_marks_nothing() {
        for (const microphone of [false, true]) {
            const state = makeState(microphone);
            state.keyReadback(false);
            verify(!state.ownFlip);
            state.node.audioControl.muted = true;
            wait(0);
            state.keyReadback(true);
            verify(!state.ownFlip);
            compare(state.node.audioControl.writes, []);
        }
    }

    function test_error_fields_are_independent_and_action_error_reads_the_first() {
        for (const microphone of [false, true]) {
            const state = makeState(microphone);
            const menu = makeMenu(makeButton(state));
            state.selectDevice(-1);
            state.node.audioControl.refuseWrites = true;
            state.toggleMute();
            state.openMixer();
            state.mixerProcess.running = false;
            state.mixerProcess.exited(1, 0);
            compare(state.deviceError, "That device is no longer available.");
            compare(state.muteError, "Mute was not confirmed.");
            compare(state.mixerError, "Could not open audio mixer.");
            compare(state.actionError, state.deviceError);
            compare(menu.deviceError, state.deviceError);
            compare(menu.muteError, state.muteError);
            compare(menu.mixerError, state.mixerError);
            state.setVolume(0.25);
            compare(state.deviceError, "That device is no longer available.");
            compare(state.muteError, "Mute was not confirmed.");
            compare(state.mixerError, "Could not open audio mixer.");
            state.selectDevice(state.node.id);
            compare(state.deviceError, "");
            compare(state.actionError, state.muteError);
            compare(state.mixerError, "Could not open audio mixer.");
            state.node.audioControl.refuseWrites = false;
            state.toggleMute();
            compare(state.muteError, "");
            compare(state.actionError, state.mixerError);
            state.openMixer();
            compare(state.mixerError, "");
            compare(state.actionError, "");
            menu.destroy();
        }
    }

    function test_microphone_mixer_launches_recording_view() {
        const state = makeState(true);
        const menu = makeMenu(makeButton(state));
        menu.mixerRequested();
        compare(state.mixerProcess.command, ["timeout", "--kill-after=1s", "10s", "omarchy-launch-audio", "-v", "recording"]);
        compare(state.mixerProcess.launches, 1);
        state.mixerProcess.started();
        menu.mixerRequested();
        compare(state.mixerProcess.launches, 1, "An already-running Mixer is not launched twice");
        menu.destroy();
    }
}

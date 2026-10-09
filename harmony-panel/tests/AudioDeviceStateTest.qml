import QtQuick
import QtTest
import ".."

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
        return {
            id: nodeId,
            ready: true,
            isStream: false,
            isSink: isSink,
            nickname: "Device",
            audio: createTemporaryObject(audioFactory, test)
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
        compare(secondMenu.errorText, second.actionError);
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
}

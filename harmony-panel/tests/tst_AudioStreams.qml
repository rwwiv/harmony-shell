pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import "../AudioStreams.js" as Streams

TestCase {
    id: testCase
    name: "AudioStreams"
    // Arbitrary fake enum values, no Pipewire singleton or tracker instantiated.
    readonly property int playback: 101
    readonly property int recording: 102

    Component {
        id: reactiveComponent
        QtObject {
            id: fakeState
            property QtObject stream: QtObject {
                property int id: 7
                property int type: testCase.playback
                property bool isStream: true
                property bool ready: false
                property var properties: ({"application.name": "Player"})
                property string description: ""
                property string name: "player"
                property QtObject audio: QtObject {
                    property real volume: 0.4
                    property bool muted: false
                }
            }
            property var nodes: [stream]
            readonly property var rows: Streams.rows(nodes, testCase.playback)
        }
    }

    function test_audio_feedback_keeps_rows_stable_while_metadata_and_membership_refresh() {
        const state = createTemporaryObject(reactiveComponent, testCase);
        compare(state.rows.length, 0);
        state.stream.ready = true;
        compare(state.rows.length, 1);
        const rows = state.rows;
        compare(rows[0].node, state.stream);
        state.stream.audio.volume = 0.85;
        state.stream.audio.muted = true;
        verify(state.rows === rows, "audio feedback must not replace the model");
        state.stream.properties = {"application.name": "Renamed"};
        compare(state.rows[0].label, "Renamed");
        state.nodes = [];
        compare(state.rows.length, 0);
    }

    function node(id, type) {
        return {
            id: id,
            type: type,
            isStream: true,
            ready: true,
            properties: {
                "application.name": "Browser",
                "media.name": "Music"
            },
            description: "Description",
            name: "Name",
            audio: {
                volume: 0.5,
                muted: false
            }
        };
    }

    function test_discovery_does_not_require_tracked_properties() {
        const pending = {
            id: 1,
            type: playback,
            isStream: true,
            ready: false
        };
        Object.defineProperty(pending, "audio", {
            get: function () {
                throw new Error("untracked audio read");
            }
        });
        Object.defineProperty(pending, "properties", {
            get: function () {
                throw new Error("untracked properties read");
            }
        });
        compare(Streams.streams([pending], playback).length, 1);
        compare(Streams.rows([pending], playback).length, 0);
        verify(Streams.setVolume([pending], true, playback, 1, 0.7).length > 0);
    }

    function test_direction_labels_and_duplicate_streams() {
        const first = node(9, playback);
        const second = node(3, playback);
        const input = node(10, recording);
        const device = node(12, playback);
        device.isStream = false;
        const rows = Streams.rows([first, input, device, second], playback);
        compare(rows.length, 2);
        compare(rows[0].id, 3);
        compare(rows[0].label, "Browser · Music (#3)");
        compare(rows[1].label, "Browser · Music (#9)");
        compare(Streams.rows([input, first], recording)[0].id, 10);
        first.properties = {};
        compare(Streams.rows([first], playback)[0].name, "Description");
        first.description = "";
        compare(Streams.rows([first], playback)[0].name, "Name");
    }

    function test_building_rows_does_not_write_and_actions_resolve_current_node() {
        const old = node(1, playback);
        const snapshot = Streams.rows([old], playback);
        compare(snapshot[0].node, old);
        compare(old.audio.volume, 0.5);
        const current = node(1, playback);
        compare(Streams.setVolume([current], true, playback, 1, 0.8), "");
        compare(current.audio.volume, 0.8);
        compare(old.audio.volume, 0.5);
        verify(Streams.setVolume([], true, playback, 1, 0.1).length > 0);
        verify(Streams.setVolume([current], false, playback, 1, 0.1).length > 0);
        verify(Streams.setVolume([current], true, recording, 1, 0.1).length > 0);
        compare(current.audio.volume, 0.8);
        current.ready = false;
        verify(Streams.setVolume([current], true, playback, 1, 0.1).length > 0);
        current.ready = true;
        current.audio = null;
        verify(Streams.setVolume([current], true, playback, 1, 0.1).length > 0);
    }

    function test_volume_bounds_and_invalid_numbers() {
        const current = node(1, playback);
        for (const value of [NaN, Infinity, -Infinity])
            verify(Streams.setVolume([current], true, playback, 1, value).length > 0);
        compare(current.audio.volume, 0.5);
        compare(Streams.setVolume([current], true, playback, 1, 2), "");
        compare(current.audio.volume, 1);
        compare(Streams.setVolume([current], true, playback, 1, -1), "");
        compare(current.audio.volume, 0);
    }

    function test_recording_rows_exclude_only_peak_monitor_names() {
        const ordinary = node(1, recording);
        for (const name of ["node-name", "property-node-name", "application-name"]) {
            const meter = node(2, recording);
            if (name === "node-name")
                meter.name = "quickshell-peak-monitor";
            else if (name === "property-node-name")
                meter.properties["node.name"] = "quickshell-peak-monitor";
            else
                meter.properties["application.name"] = "Quickshell Peak Detect";
            const rows = Streams.rows([meter, ordinary], recording);
            compare(rows.length, 1);
            compare(rows[0].node, ordinary);
            compare(rows[0].label, "Browser · Music");
            compare(Streams.streams([meter, ordinary], recording).length, 2, "Discovery still tracks nodes");
        }
        ordinary.properties["application.name"] = "Quickshell";
        compare(Streams.rows([ordinary], recording).length, 1, "Unrelated Quickshell capture stays");
    }
}

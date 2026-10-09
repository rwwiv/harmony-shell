import QtQuick
import QtTest
import "../AudioDevices.js" as AudioDevices

TestCase {
    name: "AudioDevices"

    function test_rows_filter_and_split_devices_with_nickname_fallback() {
        const nodes = [
            {
                id: 1,
                nickname: "Main output",
                description: "Ignored",
                name: "ignored",
                isStream: false,
                isSink: true,
                audio: {}
            },
            {
                id: 2,
                nickname: "",
                description: "Desk mic",
                name: "ignored",
                isStream: false,
                isSink: false,
                audio: {}
            },
            {
                id: 3,
                nickname: "",
                description: "",
                name: "Name fallback",
                isStream: false,
                isSink: true,
                audio: {}
            },
            {
                id: 4,
                nickname: "Stream",
                isStream: true,
                isSink: true,
                audio: {}
            },
            // PwNode exposes non-audio nodes through a null audio property.
            {
                id: 5,
                nickname: "Video",
                isStream: false,
                isSink: true,
                audio: null
            },
            {
                id: 6,
                nickname: "No audio",
                isStream: false,
                isSink: true
            }
        ];

        const outputs = AudioDevices.rows(nodes, false, 3);
        const inputs = AudioDevices.rows(nodes, true, 2);
        compare(outputs.length, 2, "streams, video nodes, and non-audio nodes are not device choices");
        compare(outputs[0].name, "Main output");
        compare(outputs[1].name, "Name fallback");
        compare(outputs[1].selected, true);
        compare(inputs.length, 1);
        compare(inputs[0].id, 2);
        compare(inputs[0].name, "Desk mic");
        compare(inputs[0].selected, true);
    }

    function test_rows_handles_live_removal_without_throwing() {
        const remaining = [
            {
                id: 9,
                nickname: "USB",
                isStream: false,
                isSink: true,
                audio: {}
            }
        ];
        compare(AudioDevices.rows(remaining, false, 9).length, 1);
        compare(AudioDevices.rows([], false, 9).length, 0);
        compare(AudioDevices.rows([null], false, 9).length, 0);
    }
}

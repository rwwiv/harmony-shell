pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "KeybindsKeymap.js" as Keymap

Scope {
    id: root

    property bool cancelled: false
    property int group: 1
    property var reader: null
    readonly property bool busy: reader !== null

    signal resolved(var keyNames)

    function cancel() {
        cancelled = true;
        const previous = reader;
        reader = null;
        if (previous) previous.cancel();
    }
    function fail(reason, exitCode) {
        if (cancelled) return;
        console.warn("harmony-panel: operation=resolve_keymap reason=" + reason + " exit=" + exitCode);
        cancel();
        resolved({});
    }
    function launch(command, phase) {
        reader = readerFactory.createObject(root, {argv: command, phase: phase});
        if (!reader) {
            fail("create_failed", -1);
            return;
        }
        reader.start();
    }
    function start() {
        launch(["timeout", "--kill-after=0.5s", "1s", "hyprctl", "--batch", "j/devices;j/getoption input:kb_file"], "metadata");
    }
    function accept(text, phase) {
        try {
            if (phase === "metadata") {
                const metadata = Keymap.metadata(text);
                group = metadata.group;
                launch(metadata.command, "compile");
            } else {
                const keyNames = Keymap.names(text, group);
                if (Object.keys(keyNames).length === 0) {
                    fail("unsupported_symbols", 0);
                    return;
                }
                resolved(keyNames);
            }
        } catch (error) {
            // Reasons are local constants, never parser errors containing input.
            const known = ["invalid_metadata", "main_keyboard_unknown", "custom_keymap", "unsupported_keymap"];
            fail(known.indexOf(error.message) >= 0 ? error.message : "invalid_response", -1);
        }
    }

    Component {
        id: readerFactory

        Scope {
            id: transaction

            required property var argv
            required property string phase
            property bool retired: false
            property bool didExit: false
            property bool streamDone: false
            property int exitCode: -1
            property int exitStatus: -1

            function current() {
                return !retired && !root.cancelled && root.reader === transaction;
            }
            function cancel() {
                retired = true;
                deadline.stop();
                worker.stdout = null;
                if (worker.running) {
                    worker.running = false;
                    reapDeadline.start();
                } else transaction.destroy();
            }
            function reject(reason) {
                if (current()) root.fail(phase + "_" + reason, didExit ? exitCode : -1);
            }
            function complete() {
                if (!current() || !didExit || !streamDone) return;
                if (exitCode !== 0 || exitStatus !== 0) {
                    reject("process_exit");
                    return;
                }
                const text = output.text;
                root.reader = null;
                cancel();
                root.accept(text, phase);
            }
            function start() {
                deadline.start();
                worker.running = true;
            }

            Process {
                id: worker

                command: transaction.argv
                stderr: SplitParser {
                    splitMarker: ""
                    onRead: data => {}
                }
                stdout: StdioCollector {
                    id: output

                    waitForEnd: false
                    onDataChanged: {
                        if (transaction.current() && data.byteLength > Keymap.maxBytes)
                            transaction.reject("response_too_large");
                    }
                    onStreamFinished: {
                        transaction.streamDone = true;
                        transaction.complete();
                    }
                }
                onExited: (code, status) => {
                    transaction.didExit = true;
                    transaction.exitCode = code;
                    transaction.exitStatus = status;
                    if (transaction.retired) {
                        reapDeadline.stop();
                        transaction.destroy();
                    } else transaction.complete();
                }
            }
            Timer {
                id: deadline
                interval: transaction.phase === "metadata" ? 2000 : 3500
                onTriggered: transaction.reject("deadline")
            }
            Timer {
                id: reapDeadline
                interval: 1000
                onTriggered: {
                    if (worker.running && worker.processId > 0) worker.signal(9);
                    transaction.destroy();
                }
            }
        }
    }
}

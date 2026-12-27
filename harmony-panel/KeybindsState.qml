pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "KeybindsModel.js" as KeybindsModel

Scope {
    id: root

    property bool active: false
    required property var source
    property string errorText: ""
    property bool loading: false
    property bool queried: false
    // True only for a successfully parsed snapshot, including an empty one.
    property bool ready: false
    property var request: null
    property var rows: []

    function fail(reason, exitCode) {
        rows = [];
        ready = false;
        loading = false;
        errorText = "Could not read shortcuts.";
        console.warn("harmony-panel: operation=read_bindings reason=" + reason + " exit=" + exitCode);
    }
    function refresh() {
        // One automatic read per opening; only the explicit Retry asks again.
        if (!active || !source.bindingsCommand.length || loading || request !== null)
            return;

        queried = true;
        rows = [];
        ready = false;
        errorText = "";
        loading = true;
        request = readFactory.createObject(root);
        if (!request) {
            fail("create_failed", -1);
            return;
        }
        request.start();
    }

    Component.onCompleted: {
        if (active && !queried)
            refresh();
    }
    onActiveChanged: {
        if (active) {
            if (!queried)
                refresh();
        } else {
            const previous = request;
            request = null;
            queried = false;
            loading = false;
            ready = false;
            rows = [];
            errorText = "";
            if (previous)
                previous.cancel();
        }
    }

    Component {
        id: readFactory

        // A new object per opening keeps late stdout/exit callbacks from an old
        // process isolated even when close and reopen happen in one event turn.
        Scope {
            id: transaction

            property bool didExit: false
            property bool didStart: false
            property int exitCode: -1
            property int exitStatus: -1
            property bool retired: false
            property bool streamDone: false
            property bool resolving: false
            property var fallbackRows: []
            property var bindings: []

            function cancel() {
                retired = true;
                deadline.stop();
                optionalDeadline.stop();
                const keymapBusy = keymap.busy;
                keymap.cancel();
                // Close the read channel immediately, including on oversized
                // responses; do not collect more while termination completes.
                worker.stdout = null;
                if (worker.running) {
                    // timeout forwards TERM to the compositor query and applies kill-after.
                    worker.running = false;
                    reapDeadline.start();
                } else if (keymapBusy) {
                    reapDeadline.start();
                } else {
                    transaction.destroy();
                }
            }
            function complete() {
                if (!current() || resolving || !didExit || !streamDone)
                    return;

                if (exitCode !== 0 || exitStatus !== 0) {
                    reject("process_exit");
                    return;
                }
                let parsed;
                try {
                    bindings = root.source.translateBindings(output.text);
                    parsed = KeybindsModel.rowsFor(bindings);
                } catch (error) {
                    reject("invalid_response");
                    return;
                }
                fallbackRows = parsed;
                deadline.stop();
                if (root.source.keymapCommand.length && parsed.some(row => row.needsKeymap)) {
                    resolving = true;
                    optionalDeadline.start();
                    keymap.start();
                } else {
                    publish(parsed);
                }
            }
            function publish(parsed) {
                if (!current())
                    return;
                root.rows = parsed;
                root.ready = true;
                root.loading = false;
                root.errorText = "";
                root.request = null;
                cancel();
            }
            function current() {
                return !retired && root.active && root.request === transaction;
            }
            function reject(reason) {
                if (!current())
                    return;

                root.request = null;
                root.fail(reason, didExit ? exitCode : -1);
                cancel();
            }
            function start() {
                deadline.start();
                worker.running = true;
            }

            KeybindsKeymap {
                id: keymap
                source: root.source

                onResolved: keyNames => {
                    if (!transaction.current())
                        return;
                    try {
                        transaction.publish(KeybindsModel.rowsFor(transaction.bindings, keyNames));
                    } catch (error) {
                        console.warn("harmony-panel: operation=resolve_keymap reason=model_response exit=-1");
                        transaction.publish(transaction.fallbackRows);
                    }
                }
            }
            Timer {
                id: optionalDeadline

                interval: 6000
                onTriggered: {
                    console.warn("harmony-panel: operation=resolve_keymap reason=deadline exit=-1");
                    transaction.publish(transaction.fallbackRows);
                }
            }

            Process {
                id: worker

                command: root.source.bindingsCommand

                // Drain without accumulating or logging possibly private stderr.

                stderr: SplitParser {
                    splitMarker: ""

                    onRead: data => {}
                }
                stdout: StdioCollector {
                    id: output

                    // Check raw bytes on each chunk, not only after collection.
                    // Keeping bytes together preserves UTF-8 across pipe reads.
                    waitForEnd: false

                    onDataChanged: {
                        if (transaction.current() && data.byteLength > KeybindsModel.maxBytes)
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
                    } else {
                        transaction.complete();
                    }
                }
                onStarted: transaction.didStart = true
            }
            Timer {
                id: deadline

                // Also covers failed startup: Process exposes no error signal.
                interval: 5000

                onTriggered: transaction.reject(transaction.didStart ? "deadline" : "startup_timeout")
            }
            Timer {
                id: reapDeadline

                interval: 1500

                onTriggered: {
                    if (worker.running && worker.processId > 0)
                        worker.signal(9);

                    transaction.destroy();
                }
            }
        }
    }
}

pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "OutputRefreshPolicy.js" as Policy

Scope {
    id: root

    // One command queue owns refresh and optional compositor scaling.
    property bool enabled: false
    property string socket: Quickshell.env("SWAYSOCK")
    property bool maximumRefresh: true
    property var scaling: null
    property var screens: Quickshell.screens
    readonly property bool compositorScaling: scaling?.owner === "compositor"
    readonly property bool initialSettled: !enabled || state.settled
    readonly property var scaleMetrics: screens.map(screen => ({name: screen.name,
        width: screen.width, height: screen.height, density: screen.physicalPixelDensity}))

    QtObject {
        id: state
        property bool stopping: false
        property int generation: 0
        property var transaction: null
        property var attempts: Object.create(null)
        property var densities: Object.create(null)
        property var screens: []
        property bool settled: false
    }

    function diagnostic(change, stage, code, reason) {
        const operation = change?.kind === "scale" ? "output-scale"
            : !change && compositorScaling ? "output-policy" : "output-refresh";
        const record = JSON.stringify({operation: operation, stage: stage,
            output: change?.output || "", resolution: change?.resolution || "",
            from: change?.from || 0, to: change?.to || 0, source: change?.source || "",
            dpi: change?.dpi || 0, code: code, reason: reason});
        if (reason === "acknowledged" || reason === "confirmed") console.info(record);
        else console.warn(record);
    }

    function refresh() {
        if (state.stopping || !enabled) return;
        if (state.settled) debounce.restart();
        else Qt.callLater(root.startInitialQuery);
    }

    function startInitialQuery() {
        // Coalesce startup bindings without delaying the first visible frame.
        if (!state.settled && state.screens.length > 0)
            launch(null, null);
    }

    function observeScreens(screens) {
        const current = screens.filter(screen => Policy.connector(screen.name))
            .map(screen => ({name: screen.name, screen: screen}));
        const retained = Object.create(null);
        const densities = Object.create(null);
        let changed = current.length !== state.screens.length;
        for (const entry of current) {
            const previous = state.screens.find(old => old.name === entry.name && old.screen === entry.screen);
            if (!previous) changed = true;
            else {
                if (Object.prototype.hasOwnProperty.call(state.attempts, entry.name))
                    retained[entry.name] = state.attempts[entry.name];
                if (Object.prototype.hasOwnProperty.call(state.densities, entry.name))
                    densities[entry.name] = state.densities[entry.name];
            }
        }
        // Invalidate synchronously, before debouncing the next IPC snapshot.
        // Rapid unplug/replug must not retain a rejected target, nor may an
        // in-flight snapshot from the old connection restore that cache.
        state.screens = current;
        if (changed) {
            state.attempts = retained;
            state.densities = densities;
            state.generation++;
        }
        refresh();
    }

    function reset() {
        state.generation++;
        state.attempts = Object.create(null);
        state.densities = Object.create(null);
        debounce.stop();
        state.settled = false;
        initialBudget.stop();
        if (enabled) initialBudget.start();
        if (state.transaction) state.transaction.abort("cancelled");
        refresh();
    }

    function launch(change, readback) {
        if (state.stopping || !enabled || state.transaction) return;
        const argv = Policy.command(socket, change);
        if (argv.length === 0) {
            diagnostic(change || readback, "launch", -1, "invalid-socket-or-command");
            state.settled = true;
            return;
        }
        state.transaction = transactionFactory.createObject(root, {
            argv: argv, change: change, readback: readback, generation: state.generation,
            initial: !state.settled
        });
        if (state.transaction) state.transaction.start();
        else {
            diagnostic(change || readback, "launch", -1, "create-failed");
            state.settled = true;
        }
    }

    function completed(transaction, error, code, output) {
        if (state.transaction !== transaction) return;
        state.transaction = null;
        // A missed startup deadline must not queue another startup modeset
        // once the surface is visible.
        if (state.stopping || (transaction.initial && state.settled)) return;
        if (transaction.generation !== state.generation || !enabled) {
            refresh();
            return;
        }
        if (transaction.change) {
            const reason = error !== "" ? error : Policy.acknowledged(output) ? "acknowledged" : "request-rejected-or-invalid-reply";
            diagnostic(transaction.change, "request", code, reason);
            // Even an error may follow a partially applied request. Read it back;
            // never infer actual hardware state from an IPC acknowledgement.
            launch(null, transaction.change);
            return;
        }
        if (error !== "") {
            diagnostic(transaction.readback, transaction.readback ? "readback" : "query", code, error);
            state.settled = true;
            return;
        }
        const metrics = scaleMetrics.map(entry => ({name: entry.name, width: entry.width,
            height: entry.height, density: entry.density,
            cachedDpi: state.densities[entry.name]?.dpi || 0,
            cachedResolution: state.densities[entry.name]?.resolution || ""}));
        const snapshot = Policy.plan(output, metrics, scaling, maximumRefresh);
        for (let i = 0; i < snapshot.diagnostics.length; i++) {
            const entry = snapshot.diagnostics[i];
            diagnostic(entry, "query", code, entry.reason);
        }
        if (!snapshot.ok) {
            if (transaction.readback)
                diagnostic(transaction.readback, "readback", code, "invalid-reply");
            state.settled = true;
            return;
        }
        state.attempts = Policy.prune(state.attempts, snapshot.outputs);
        const densities = Object.create(null);
        for (const observed of snapshot.outputs) {
            if (observed.dpi > 0 && observed.mode)
                densities[observed.name] = {dpi: observed.dpi, resolution: Policy.resolution(observed.mode)};
            else if (observed.mode && state.densities[observed.name]?.resolution === Policy.resolution(observed.mode))
                densities[observed.name] = state.densities[observed.name];
        }
        state.densities = densities;
        if (transaction.readback)
            diagnostic(transaction.readback, "readback", code, Policy.readback(snapshot, transaction.readback));
        // One request at a time; each next connector uses a fresh snapshot.
        for (let i = 0; i < snapshot.changes.length; i++) {
            const change = snapshot.changes[i];
            if (Policy.attempted(state.attempts, change)) continue;
            const entries = state.attempts[change.output] || [];
            entries.push(Policy.signature(change));
            state.attempts[change.output] = entries;
            launch(change, null);
            return;
        }
        state.settled = true;
    }

    onEnabledChanged: reset()
    onSocketChanged: reset()
    onMaximumRefreshChanged: reset()
    onScalingChanged: reset()
    onScreensChanged: observeScreens(screens)
    onScaleMetricsChanged: refresh()
    Component.onCompleted: {
        reset();
        observeScreens(screens);
    }
    Component.onDestruction: {
        state.stopping = true;
        if (state.transaction) state.transaction.abort("cancelled");
    }

    Timer {
        id: initialBudget
        interval: 3000
        onTriggered: {
            if (!state.settled) {
                root.diagnostic(null, "initial", -1, "initial-budget");
                state.settled = true;
                if (state.transaction) state.transaction.abort("initial-budget");
            }
        }
    }
    Timer {
        id: debounce
        interval: 300
        onTriggered: {
            if (state.transaction) restart();
            else root.launch(null, null);
        }
    }
    Timer {
        // Screen membership need not change on resume, DPMS or refresh changes.
        // A bounded periodic snapshot covers those without a resident IPC child.
        interval: 15000
        repeat: true
        running: root.enabled && !state.stopping
        onTriggered: root.refresh()
    }

    Component {
        id: transactionFactory

        Scope {
            id: transaction
            required property var argv
            required property var change
            required property var readback
            required property int generation
            required property bool initial
            property bool started: false
            property bool exited: false
            property bool stdoutDone: false
            property bool stderrDone: false
            property bool retired: false
            property int exitCode: -1
            property int exitStatus: -1
            property string error: ""

            function start() {
                startDeadline.start();
                deadline.start();
                worker.running = true;
            }

            function finish() {
                if (retired) return;
                retired = true;
                startDeadline.stop();
                deadline.stop();
                reapDeadline.stop();
                const output = stdoutDone && stderrDone ? stdoutCollector.text : "";
                worker.stdout = null;
                worker.stderr = null;
                root.completed(transaction, error, exitCode, output);
                transaction.destroy();
            }

            function abort(reason) {
                if (retired || error !== "") return;
                error = reason;
                startDeadline.stop();
                deadline.stop();
                worker.stdout = null;
                worker.stderr = null;
                if (worker.running) {
                    // Let timeout forward TERM and enforce its group kill-after.
                    if (worker.processId > 0) worker.signal(15);
                    reapDeadline.start();
                } else finish();
            }

            function complete() {
                if (!exited || retired) return;
                if (error !== "") finish();
                else if (stdoutDone && stderrDone) {
                    if (exitCode !== 0 || exitStatus !== 0) error = "process-exit";
                    finish();
                }
            }

            Process {
                id: worker
                command: transaction.argv
                clearEnvironment: true
                onStarted: {
                    transaction.started = true;
                    startDeadline.stop();
                    if (transaction.error !== "" && processId > 0) worker.signal(15);
                }
                onRunningChanged: {
                    if (!running && !transaction.started && !transaction.retired)
                        Qt.callLater(function () {
                            if (!worker.running && !transaction.started && !transaction.exited)
                                transaction.abort("start-failed");
                        });
                }
                stdout: StdioCollector {
                    id: stdoutCollector
                    waitForEnd: false
                    onDataChanged: {
                        if (data.byteLength > (transaction.change ? 16384 : Policy.maxBytes))
                            transaction.abort("stdout-limit");
                    }
                    onStreamFinished: {
                        transaction.stdoutDone = true;
                        transaction.complete();
                    }
                }
                stderr: StdioCollector {
                    waitForEnd: false
                    onDataChanged: {
                        if (data.byteLength > 16384) transaction.abort("stderr-limit");
                    }
                    onStreamFinished: {
                        transaction.stderrDone = true;
                        transaction.complete();
                    }
                }
                // Quickshell metadata omits QProcess::ExitStatus.
                // qmllint disable signal-handler-parameters
                onExited: (code, status) => {
                    transaction.exited = true;
                    transaction.exitCode = code;
                    transaction.exitStatus = status;
                    transaction.complete();
                }
                // qmllint enable signal-handler-parameters
            }
            Timer {
                id: startDeadline
                interval: 1500
                onTriggered: transaction.abort("start-timeout")
            }
            Timer {
                id: deadline
                interval: 5500
                onTriggered: transaction.abort("deadline")
            }
            Timer {
                id: reapDeadline
                interval: 1500
                onTriggered: {
                    if (worker.running && worker.processId > 0) worker.signal(9);
                    transaction.finish();
                }
            }
        }
    }
}

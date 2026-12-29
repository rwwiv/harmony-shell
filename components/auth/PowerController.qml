pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "PowerPolicy.js" as Policy

Scope {
    id: root

    // Provider presence is independent of the current caller's authorization.
    readonly property bool available: true
    readonly property bool monitorReady: state.monitorReady
    readonly property bool restartAvailable: monitorReady && Policy.allowed(state.restart)
    readonly property bool shutdownAvailable: monitorReady && Policy.allowed(state.shutdown)
    readonly property bool suspendAvailable: monitorReady && Policy.allowed(state.suspend)
    readonly property bool pending: state.dispatchPending || Policy.held(state.lifecycle)
    readonly property string actionFailure: state.actionFailure
    // Publish one state so consumers can't observe pending sleep as an
    // ordinary withdrawal while two separate bindings settle.
    readonly property string authenticationState: state.lifecycle.sleep ? "suspended"
        : state.monitorReady && !state.dispatchPending && !Policy.held(state.lifecycle) ? "ready" : "withdrawn"
    readonly property string failure: state.actionFailure || state.monitorFailure || (state.queryFailed ? "Could not check power permissions. The login service will retry." : "")
    readonly property string status: failure !== "" ? "" : statusMessage()

    signal sleepTransition(bool active)

    QtObject {
        id: state
        property string restart: ""
        property string shutdown: ""
        property string suspend: ""
        property bool checked: false
        property bool refreshing: false
        property bool queryFailed: false
        property bool dispatchPending: false
        property string actionFailure: ""
        property var lifecycle: Policy.lifecycle()
        property bool monitorReady: false
        property string monitorFailure: ""
        property var monitor: null
        property string owner: ""
        property var inspection: null
        property bool stopping: false
        property var query: null
        property var action: null
        property int queryIndex: 0
        readonly property var actions: ["restart", "shutdown", "suspend"]
    }

    function statusMessage() {
        if (state.lifecycle.shutdown)
            return "The system is preparing to shut down…";
        if (state.lifecycle.sleep)
            return "The system is preparing to sleep…";
        if (pending)
            return "Waiting for the system to confirm the power transition…";
        if (!monitorReady)
            return "Connecting to the system power service…";
        if (!state.checked)
            return "Checking power permissions…";
        if (!restartAvailable && !shutdownAvailable && !suspendAvailable)
            return "Power actions are not permitted without authentication, are unsupported, or are inhibited.";
        return "";
    }

    function canRequest(action) {
        if (pending || !monitorReady || Policy.method(action) === "")
            return false;
        if (action === "restart")
            return restartAvailable;
        if (action === "shutdown")
            return shutdownAvailable;
        return suspendAvailable;
    }

    function request(action) {
        if (!canRequest(action))
            return false;
        state.actionFailure = "";
        // This holds synchronously, even before a Process exists. RPC success is
        // only an acknowledgement: the lifecycle hold outlives the child process.
        state.dispatchPending = true;
        state.lifecycle = Policy.begin(state.lifecycle, action);
        transitionDeadline.restart();
        Qt.callLater(function () {
            // An external transition or monitor loss can win the deferred turn.
            // Nothing has been dispatched, so withdraw only our local request.
            if (!root.monitorReady || state.lifecycle.shutdown || state.lifecycle.sleep || state.lifecycle.request === "") {
                state.lifecycle = Policy.denied(state.lifecycle);
                if (!Policy.held(state.lifecycle))
                    state.actionFailure = root.monitorReady ? "" : "Power monitoring was lost before the request could be sent.";
                state.dispatchPending = false;
                transitionDeadline.stop();
                return;
            }
            state.action = transactionFactory.createObject(root, {
                action: action,
                probe: false,
                owner: state.owner
            });
            if (state.action)
                state.action.start();
            else {
                root.diagnostic("request", Policy.method(action), -1, -1, "create-failed");
                state.actionFailure = "Could not start the power request. Try again.";
                state.lifecycle = Policy.denied(state.lifecycle);
                state.dispatchPending = false;
                transitionDeadline.stop();
            }
        });
        return true;
    }

    function startMonitor() {
        if (state.stopping || state.monitor !== null || state.inspection !== null) return;
        inspect("owner");
    }

    function inspect(kind) {
        state.inspection = transactionFactory.createObject(root, {
            action: "", probe: true, inspection: kind, owner: state.owner
        });
        if (state.inspection) state.inspection.start();
        else {
            if (state.monitor) state.monitor.fail("inspection-create-failed", -1, -1);
            else {
                monitorUnavailable("inspection-create-failed", -1, -1);
                monitorRetry.restart();
            }
        }
    }

    function inspected(transaction, error, code, exitStatus, output) {
        if (state.inspection !== transaction) return;
        state.inspection = null;
        const kind = transaction.inspection;
        const method = kind === "owner" ? "GetNameOwner" : kind === "shutdown" ? "PreparingForShutdown" : "PreparingForSleep";
        const value = kind === "owner" ? Policy.owner(output) : Policy.preparing(output);
        if (error === "" && (value === "" || value === null)) error = "invalid-reply";
        diagnostic("inspect", method, code, exitStatus, error);
        if (kind !== "owner" && (!state.monitor || state.monitor.failed || transaction.owner !== state.owner)) {
            if (state.monitor === null) monitorRetry.restart();
            return;
        }
        if (error !== "") {
            if (state.monitor) state.monitor.fail("inspection-" + error, code, exitStatus);
            else {
                monitorUnavailable("inspection-" + error, code, exitStatus);
                monitorRetry.restart();
            }
        } else if (kind === "owner") {
            state.owner = value;
            state.monitor = monitorFactory.createObject(root, {owner: value});
            if (state.monitor) state.monitor.start();
            else {
                monitorUnavailable("create-failed", -1, -1);
                monitorRetry.restart();
            }
        } else {
            state.lifecycle = Policy.snapshot(state.lifecycle, kind, value);
            if (kind === "shutdown") inspect("sleep");
            else {
                // Both bounded snapshots succeeded. These are samples, not an
                // atomic barrier or proof of AddMatch completion in gdbus.
                state.monitorReady = true;
                state.monitorFailure = "";
                root.refresh();
            }
        }
    }

    function monitorUnavailable(reason, code, exitStatus) {
        state.monitorReady = false;
        state.owner = "";
        state.lifecycle = Policy.monitorLost(state.lifecycle);
        state.monitorFailure = "System power monitoring is unavailable. Retrying…";
        if (pending)
            state.actionFailure = "Power monitoring was lost. A power transition may still be active; login remains paused until its end is observed.";
        diagnostic("monitor", "PrepareForShutdown/PrepareForSleep", code, exitStatus, reason);
    }

    function observeTransition(kind, active) {
        const before = state.lifecycle;
        state.lifecycle = Policy.observe(before, kind, active);
        diagnostic("transition", kind === "shutdown" ? "PrepareForShutdown" : "PrepareForSleep", 0, 0, "", active ? "begin" : "end");
        if (active && before.request === kind) transitionDeadline.stop();
        if (active && (before.request === kind || before.request === ""))
            state.actionFailure = "";
        if (!Policy.held(state.lifecycle)) {
            state.actionFailure = "";
            transitionDeadline.stop();
        }
        if (kind === "sleep" && before.sleep !== state.lifecycle.sleep)
            sleepTransition(state.lifecycle.sleep);
    }

    function diagnostic(operation, method, code, status, error, event) {
        const record = JSON.stringify({
            component: "greeter-power",
            operation: operation,
            method: method,
            exit: code,
            exitStatus: status,
            error: error,
            event: event || ""
        });
        if (error !== "")
            console.warn(record);
        else
            console.info(record);
    }

    function refresh() {
        if (state.refreshing || pending || !monitorReady)
            return;
        state.refreshing = true;
        state.queryIndex = 0;
        state.queryFailed = false;
        nextQuery();
    }

    function nextQuery() {
        if (!state.refreshing || state.query !== null)
            return;
        if (!monitorReady) {
            state.refreshing = false;
            return;
        }
        if (state.queryIndex >= state.actions.length) {
            state.checked = true;
            state.refreshing = false;
            return;
        }
        const action = state.actions[state.queryIndex];
        state.query = transactionFactory.createObject(root, {
            action: action,
            probe: true,
            owner: state.owner
        });
        if (state.query)
            state.query.start();
        else {
            diagnostic("probe", "Can" + Policy.method(action), -1, -1, "create-failed");
            recordCapability(action, "");
            state.queryFailed = true;
            state.queryIndex++;
            Qt.callLater(root.nextQuery);
        }
    }

    function recordCapability(action, value) {
        if (action === "restart")
            state.restart = value;
        else if (action === "shutdown")
            state.shutdown = value;
        else if (action === "suspend")
            state.suspend = value;
    }

    function completed(transaction, error, code, exitStatus, output, denied) {
        if (transaction.inspection !== "") {
            inspected(transaction, error, code, exitStatus, output);
            return;
        }
        const probe = transaction.probe;
        const action = transaction.action;
        let value = "";
        if (error === "" && probe) {
            value = Policy.capability(output);
            if (value === "")
                error = "invalid-reply";
        } else if (error === "" && output !== "")
            error = "unexpected-reply";
        diagnostic(probe ? "probe" : "request", (probe ? "Can" : "") + Policy.method(action), code, exitStatus, error,
            !probe && error === "" ? "acknowledged" : "");
        if (probe && state.query === transaction) {
            state.query = null;
            recordCapability(action, value);
            if (error !== "")
                state.queryFailed = true;
            state.queryIndex++;
            Qt.callLater(root.nextQuery);
        } else if (!probe && state.action === transaction) {
            state.action = null;
            const notDispatched = error === "start-failed" && !transaction.started && !transaction.exited;
            if (denied || notDispatched) {
                state.lifecycle = Policy.denied(state.lifecycle);
                state.actionFailure = denied ? "The system denied the power request. Permissions may have changed." : "Could not start the power request. Try again.";
                transitionDeadline.stop();
            } else if (error !== "" && Policy.held(state.lifecycle)) {
                state.actionFailure = "The power request outcome is unknown. It may still be active; login remains paused until its transition ends.";
            }
            // ACK, timeout and disconnection cannot release the lifecycle hold.
            state.dispatchPending = false;
        }
    }

    Timer {
        interval: 30000
        repeat: true
        running: true
        onTriggered: root.refresh()
    }
    Timer {
        id: transitionDeadline
        interval: 10000
        onTriggered: {
            if (state.lifecycle.request !== "") {
                state.actionFailure = "The power transition has not been confirmed. The request may still be active; login remains paused.";
                root.diagnostic("request", "PrepareForShutdown/PrepareForSleep", -1, -1, "transition-unconfirmed");
            }
        }
    }
    Timer {
        id: monitorRetry
        interval: 3000
        onTriggered: root.startMonitor()
    }
    Component.onCompleted: Qt.callLater(root.startMonitor)
    Component.onDestruction: state.stopping = true

    Component {
        id: monitorFactory

        Scope {
            id: listener
            required property string owner
            property bool started: false
            property bool header: false
            property bool ready: false
            property bool failed: false
            property bool retired: false
            property string partial: ""
            property int windowChars: 0

            function start() {
                readinessDeadline.start();
                rateWindow.start();
                monitorWorker.running = true;
            }

            function finish() {
                if (retired) return;
                retired = true;
                readinessDeadline.stop();
                reapDeadline.stop();
                rateWindow.stop();
                monitorWorker.stdout = null;
                monitorWorker.stderr = null;
                if (state.monitor === listener) state.monitor = null;
                if (!state.stopping) monitorRetry.restart();
                listener.destroy();
            }

            function fail(reason, code, exitStatus) {
                if (failed || retired) return;
                failed = true;
                root.monitorUnavailable(reason, code, exitStatus);
                readinessDeadline.stop();
                partial = "";
                monitorWorker.stdout = null;
                monitorWorker.stderr = null;
                if (monitorWorker.running) {
                    if (monitorWorker.processId > 0) monitorWorker.signal(9);
                    reapDeadline.restart();
                } else finish();
            }

            function accept(line) {
                if (failed || retired) return;
                const event = Policy.monitorLine(line, owner);
                if (event.type === "header" && !header && !ready) header = true;
                else if (event.type === "owner" && header && !ready) {
                    // Upstream prints this in the same callback that installs
                    // the owner-filtered subscription. It is not a state snapshot.
                    ready = true;
                    readinessDeadline.stop();
                    root.diagnostic("monitor", "PrepareForShutdown/PrepareForSleep", 0, 0, "");
                    root.inspect("shutdown");
                } else if (event.type === "transition" && ready) {
                    root.observeTransition(event.kind, event.active);
                } else if (event.type !== "ignore") fail("invalid-or-lost-owner", -1, -1);
            }

            function consume(data) {
                if (failed || retired) return;
                // SplitParser's empty delimiter streams chunks, preventing an
                // unbounded internal buffer when a producer omits newlines.
                windowChars += data.length;
                if (windowChars > 65536) {
                    fail("stdout-rate-limit", -1, -1);
                    return;
                }
                let offset = 0;
                while (offset < data.length && !failed && !retired) {
                    const end = data.indexOf("\n", offset);
                    const limit = end < 0 ? data.length : end;
                    if (partial.length + limit - offset > Policy.maxBytes) {
                        fail("stdout-line-limit", -1, -1);
                        return;
                    }
                    partial += data.slice(offset, limit);
                    if (end < 0) return;
                    const line = partial;
                    partial = "";
                    accept(line);
                    offset = end + 1;
                }
            }

            Process {
                id: monitorWorker
                command: Policy.monitorCommand(listener.owner)
                clearEnvironment: true
                onStarted: {
                    listener.started = true;
                    if (listener.failed && processId > 0) monitorWorker.signal(9);
                }
                onRunningChanged: {
                    if (!running && !listener.started && !listener.retired)
                        Qt.callLater(function () {
                            if (!monitorWorker.running && !listener.started)
                                listener.fail("start-failed", -1, -1);
                        });
                }
                stdout: SplitParser {
                    splitMarker: ""
                    onRead: data => listener.consume(data)
                }
                stderr: SplitParser {
                    splitMarker: ""
                    // No legitimate diagnostic is needed for readiness. Fail
                    // closed without retaining or logging arbitrary backend text.
                    onRead: data => {
                        if (data.length > 0) listener.fail("stderr-output", -1, -1);
                    }
                }
                // Quickshell metadata omits QProcess::ExitStatus.
                // qmllint disable signal-handler-parameters
                onExited: (code, exitStatus) => {
                    if (!listener.failed) listener.fail("process-exit", code, exitStatus);
                    listener.finish();
                }
                // qmllint enable signal-handler-parameters
            }
            Timer {
                id: readinessDeadline
                interval: 5000
                onTriggered: listener.fail("readiness-timeout", -1, -1)
            }
            Timer {
                id: reapDeadline
                interval: 1000
                onTriggered: {
                    if (monitorWorker.running && monitorWorker.processId > 0) monitorWorker.signal(9);
                    listener.finish();
                }
            }
            Timer {
                id: rateWindow
                interval: 1000
                repeat: true
                onTriggered: listener.windowChars = 0
            }
        }
    }

    Component {
        id: transactionFactory

        Scope {
            id: transaction
            required property string action
            required property bool probe
            property string owner: ""
            property string inspection: ""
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
                if (retired)
                    return;
                retired = true;
                startDeadline.stop();
                deadline.stop();
                reapDeadline.stop();
                const collected = stdoutDone && stderrDone;
                const output = collected ? stdoutCollector.text : "";
                const denial = collected && error === "process-exit" && exitCode !== 0 && exitStatus === 0
                    && output === "" && Policy.definiteDenial(stderrCollector.text);
                // Detach collectors before deferred destruction, including on overflow.
                worker.stdout = null;
                worker.stderr = null;
                root.completed(transaction, error, exitCode, exitStatus, output, denial);
                transaction.destroy();
            }

            function abort(reason) {
                if (retired || error !== "")
                    return;
                error = reason;
                startDeadline.stop();
                deadline.stop();
                worker.stdout = null;
                worker.stderr = null;
                if (worker.running) {
                    if (worker.processId > 0)
                        worker.signal(9);
                    reapDeadline.start();
                } else
                    finish();
            }

            function complete() {
                if (!exited || retired)
                    return;
                if (error !== "")
                    finish();
                else if (stdoutDone && stderrDone) {
                    if (exitCode !== 0 || exitStatus !== 0)
                        error = "process-exit";
                    finish();
                }
            }

            Process {
                id: worker
                command: transaction.inspection !== "" ? Policy.inspectionCommand(transaction.inspection, transaction.owner)
                    : Policy.command(transaction.action, transaction.probe, transaction.owner)
                // No inherited bus address, loader or systemd environment overrides.
                // Avoid QVariantHash environment bindings, which Qt's lint cannot type.
                clearEnvironment: true
                onStarted: {
                    transaction.started = true;
                    startDeadline.stop();
                    if (transaction.error !== "" && worker.processId > 0)
                        worker.signal(9);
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
                        if (data.byteLength > Policy.maxBytes)
                            transaction.abort("stdout-limit");
                    }
                    onStreamFinished: {
                        transaction.stdoutDone = true;
                        transaction.complete();
                    }
                }
                stderr: StdioCollector {
                    id: stderrCollector
                    waitForEnd: false
                    onDataChanged: {
                        if (data.byteLength > Policy.maxBytes)
                            transaction.abort("stderr-limit");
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
                interval: transaction.probe ? 5000 : 7000
                onTriggered: transaction.abort("deadline")
            }
            Timer {
                id: reapDeadline
                interval: 1000
                onTriggered: {
                    if (worker.running && worker.processId > 0)
                        worker.signal(9);
                    transaction.finish();
                }
            }
        }
    }
}

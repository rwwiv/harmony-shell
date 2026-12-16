pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    readonly property string placementHint: "Touch the fingerprint reader."
    readonly property bool running: state.accepting
    readonly property bool stopping: state.cancelling || state.parked
    readonly property bool ready: running && state.ready
    readonly property string message: state.message
    readonly property bool error: state.error

    signal authenticated
    signal failed(string explanation)

    function start() {
        if (state.awaitingResume) {
            resume(true);
            return;
        }
        if (stopping) {
            state.restartQueued = true;
            return;
        }
        if (running || worker.running)
            return;
        state.message = placementHint;
        state.error = false;
        state.ready = false;
        state.accepting = true;
        startupDeadline.start();
        worker.running = true;
    }
    function cancel() {
        state.restartQueued = false;
        state.parkedResult = null;
        if (state.awaitingResume) {
            state.discardParked = true;
            return;
        }
        stopWorker();
    }
    function park() {
        readerResume.stop();
        state.awaitingResume = true;
        state.restartQueued = false;
        if (state.cancelling)
            cancelDeadline.stop();
        if (!running)
            return;
        state.parked = true;
        state.discardParked = false;
        state.accepting = false;
        startupDeadline.stop();
        diagnostic("suspend", "parked");
    }
    function resume(wantScan) {
        if (!state.awaitingResume)
            return;
        if (wantScan && !state.discardParked && (state.parked || state.parkedResult !== null)) {
            state.awaitingResume = false;
            state.restartQueued = false;
            readerResume.stop();
            const result = state.parkedResult;
            state.parkedResult = null;
            if (result !== null) {
                reportResult(result.code, result.status);
            } else {
                state.parked = false;
                state.accepting = true;
                if (!state.ready)
                    startupDeadline.restart();
                diagnostic("resume", "continuing-scan");
            }
            return;
        }
        if (!wantScan) {
            state.parkedResult = null;
            state.discardParked = true;
        }
        state.restartQueued = wantScan;
        if (!readerResume.running)
            readerResume.start();
    }
    function stopWorker() {
        if (!running && !state.parked)
            return;
        // Revoke authentication before signalling the worker. Its exit can
        // race cancellation but must never unlock a withdrawn request.
        state.cancelling = true;
        state.parked = false;
        state.accepting = false;
        startupDeadline.stop();
        state.ready = false;
        state.error = false;
        cancelDeadline.start();
        if (worker.processId > 0)
            worker.signal(2); // SIGINT, consumed by pam_fprintd.
    }
    function finish(code, exitStatus) {
        startupDeadline.stop();
        cancelDeadline.stop();
        const accepted = state.accepting;
        const cancelled = state.cancelling;
        const parked = state.parked;
        const forced = state.forced;
        state.accepting = false;
        state.cancelling = false;
        state.parked = false;
        state.forced = false;
        state.ready = false;
        state.error = false;

        if (cancelled) {
            diagnostic("cancel", forced ? "forced-exit" : exitStatus === 0 ? "worker-exited" : "worker-interrupted");
            if (state.restartQueued && !state.awaitingResume)
                Qt.callLater(root.finishRestart, forced);
            return;
        }
        if (parked) {
            diagnostic("suspend", "parked-worker-exited");
            if (!state.discardParked)
                state.parkedResult = {code: code, status: exitStatus};
        } else if (accepted) {
            reportResult(code, exitStatus);
        }
    }
    function reportResult(code, exitStatus) {
        if (exitStatus === 0 && code === 0) {
            diagnostic("authenticate", "success");
            authenticated();
        } else if (exitStatus === 0 && code === 1) {
            diagnostic("authenticate", "rejected");
            failed("Fingerprint did not authenticate. Use your password.");
        } else {
            if (exitStatus === 0 && code === 3)
                diagnostic("sleep-check", "unavailable");
            unavailable();
        }
    }
    function finishRestart(forced) {
        if (!state.restartQueued || state.awaitingResume)
            return;
        state.restartQueued = false;
        if (forced)
            unavailable();
        else
            start();
    }
    function diagnostic(operation, outcome) {
        console.info("harmony-lock " + JSON.stringify({
            operation: operation,
            method: "fingerprint",
            result: outcome
        }));
    }
    function unavailable() {
        diagnostic("authenticate", "unavailable");
        cancel();
        failed("Fingerprint unavailable. Use your password.");
    }
    function receive(line) {
        if (!running && (!state.parked || state.discardParked))
            return;
        const frame = /^(info|error) ((?:%[\dA-F]{2})*)$/.exec(line);
        if (!frame) {
            diagnostic("pam-message", "invalid-worker-output");
            return;
        }
        let text;
        try {
            text = decodeURIComponent(frame[2]);
        } catch (_) {
            diagnostic("pam-message", "invalid-worker-encoding");
            return;
        }
        state.error = frame[1] === "error";
        state.message = !text || (!state.error && /^Place your (?:finger|(?:left|right) (?:thumb|(?:index|middle|ring|little) finger)) on the fingerprint reader[.!]?$/.test(text.trim()))
            ? placementHint : text;
        if (running)
            startupDeadline.stop();
        state.ready = true;
    }

    Component.onDestruction: cancel()

    QtObject {
        id: state
        property bool accepting: false
        property bool cancelling: false
        property bool parked: false
        property bool discardParked: false
        property var parkedResult: null
        property bool awaitingResume: false
        property bool forced: false
        property bool restartQueued: false
        property bool ready: false
        property bool error: false
        property string message: ""
    }
    Timer {
        id: readerResume
        // fprintd resumes devices asynchronously; logind's notification
        // does not mean its libfprint resume operation has finished.
        interval: 300
        onTriggered: {
            state.awaitingResume = false;
            state.parkedResult = null;
            if (state.parked) {
                root.diagnostic("resume", "cleanup-parked-worker");
                root.stopWorker();
            } else if (state.cancelling) {
                cancelDeadline.restart();
            } else if (state.restartQueued) {
                root.finishRestart(false);
            }
        }
    }
    Timer {
        id: startupDeadline
        interval: 35000
        onTriggered: {
            root.diagnostic("authenticate", "startup-timeout");
            root.unavailable();
        }
    }
    Timer {
        id: cancelDeadline
        interval: 3000
        onTriggered: {
            state.forced = true;
            root.diagnostic("cancel", "cleanup-timeout");
            if (worker.processId > 0)
                worker.signal(9);
        }
    }
    Process {
        id: worker
        command: [Quickshell.env("HOME") + "/.local/lib/harmony/lock/fingerprint-auth"]
        // The worker takes no user input, honors the installed PAM profile,
        // and connects to the host system bus rather than an env override.
        clearEnvironment: true
        onStarted: {
            if (state.cancelling && processId > 0)
                signal(state.forced ? 9 : 2);
            else
                root.diagnostic("authenticate", "started");
        }
        onRunningChanged: if (!running && (root.running || root.stopping))
            root.finish(-1, 1)
        // Quickshell metadata omits QProcess::ExitStatus.
        // qmllint disable signal-handler-parameters
        onExited: (code, status) => root.finish(code, status)
        // qmllint enable signal-handler-parameters
        stdout: SplitParser {
            onRead: line => root.receive(line)
        }
        stderr: SplitParser {
            onRead: line => root.diagnostic("worker-stderr", "reported")
        }
    }
}

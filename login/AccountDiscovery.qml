pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root
    property bool ready: false
    property var accounts: []
    property bool exited: false
    property bool outputDone: false
    property bool succeeded: false

    function finish(reason) {
        if (ready)
            return;
        if (reason !== "")
            console.warn("harmony-login operation=discover-accounts result=manual-only reason=" + reason);
        ready = true;
        deadline.stop();
    }

    function complete() {
        if (ready || !exited || !outputDone)
            return;
        if (!succeeded) {
            finish("lookup-failed");
            return;
        }
        try {
            const result = JSON.parse(output.text);
            if (!Array.isArray(result)) {
                finish("invalid-reply");
                return;
            }
            accounts = result;
        } catch (_) {
            finish("invalid-reply");
            return;
        }
        finish(accounts.length === 0 ? "empty-roster" : "");
    }

    Process {
        id: worker
        command: ["/usr/bin/python3", "-I", "/usr/lib/harmony/login/discover-accounts"]
        clearEnvironment: true
        running: true
        onStarted: if (root.ready)
            signal(9)
        stdout: StdioCollector {
            id: output
            onStreamFinished: {
                root.outputDone = true;
                root.complete();
            }
        }
        // Quickshell metadata omits QProcess::ExitStatus.
        // qmllint disable signal-handler-parameters
        onExited: (code, status) => {
            root.exited = true;
            root.succeeded = code === 0 && status === 0;
            root.complete();
        }
        // qmllint enable signal-handler-parameters
    }
    Timer {
        id: deadline
        interval: 4000
        running: !root.ready
        onTriggered: {
            if (worker.running && worker.processId > 0)
                worker.signal(9);
            root.finish("deadline");
        }
    }
}

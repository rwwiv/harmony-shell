import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root
    property string helperPath: Quickshell.shellPath("wireless_control.py")
    property var snapshot: ({
            adapters: [],
            entries: []
        })
    property bool ready: false
    property bool unavailable: false
    property string service: ""
    property bool readyThisStart: false
    property bool busy: false
    property bool discovering: false
    property bool scanPending: false
    property int scanRequestId: -1
    property string errorText: ""
    property string errorCode: ""
    property string phase: ""
    property bool codeSent: false
    property int replyRequestId: 0
    property int promptWithdrawal: 0
    property string requestAction: ""
    property string requestOwner: ""
    property var prompt: null
    property bool popupAgentEnabled: false
    property var authorization: null
    property string answeredAuthorization: ""
    property string defaultAgent: ""
    property int requestId: 0
    property int leaseId: 0
    property string lease: ""
    property bool failed: false
    property bool pending: false
    property var powerIntent: null
    property string powerTarget: ""
    property string powerOwner: ""
    property int powerRequestId: -1
    property bool powerRequestValue: false
    property string powerError: ""

    onLeaseChanged: syncPopupAgent()
    onPopupAgentEnabledChanged: syncPopupAgent()

    function syncPopupAgent() {
        authorization = null;
        answeredAuthorization = "";
        defaultAgent = "";
        send({action: "popupAgent", lease: popupAgentEnabled ? lease : ""});
    }
    function authorizeService(id, allow) {
        if (!authorization || !popupAgentEnabled || authorization.lease !== lease || authorization.id !== id)
            return;
        answeredAuthorization = id;
        authorization = null;
        send({action: "authorizeService", lease: lease, promptId: id, value: allow});
    }

    function requestPower(target, value, owner) {
        const adapter = snapshot.adapters.find(item => item.path === target);
        if (!ready || failed || !adapter || typeof adapter.powered !== "boolean" || owner !== lease)
            return;
        powerIntent = value;
        powerTarget = target;
        powerOwner = owner;
        powerError = "";
        flushPower();
    }
    function flushPower() {
        if (powerIntent === null || busy || pending)
            return;
        const adapter = snapshot.adapters.find(item => item.path === powerTarget);
        if (!ready || failed || powerOwner !== lease || !adapter || typeof adapter.powered !== "boolean") {
            powerIntent = null;
            return;
        }
        if (adapter.powered === powerIntent) {
            powerIntent = null;
            return;
        }
        request("power", powerTarget, powerIntent, powerOwner);
        powerRequestId = requestId;
        powerRequestValue = powerIntent;
    }

    function acquire() {
        if (lease)
            release(lease);
        lease = "bluetooth:" + (++leaseId);
        return lease;
    }
    function release(owner) {
        if (!owner || owner !== lease)
            return;
        cancel(owner);
        powerIntent = null;
        prompt = null;
        lease = "";
    }
    function send(value) {
        if (process.running && !failed)
            process.write(JSON.stringify(value) + "\n");
    }
    function request(action, target, value, owner) {
        if (!ready || busy || pending || !owner || owner !== lease)
            return;
        requestAction = action;
        requestOwner = owner;
        const reading = action === "scan";
        if (reading) {
            scanPending = true;
            scanRequestId = requestId + 1;
        } else {
            scanPending = false;
            scanRequestId = -1;
        }
        pending = !reading;
        busy = !reading;
        errorText = "";
        errorCode = "";
        phase = "";
        codeSent = false;
        send({
            action: action,
            target: target,
            value: value,
            lease: owner,
            requestId: ++requestId
        });
        if (!reading)
            deadline.restart();
    }
    function cancel(owner) {
        if (owner !== lease)
            return;
        scanPending = false;
        scanRequestId = -1;
        send({
            action: "cancel",
            lease: owner
        });
        prompt = null;
    }
    function respond(owner, id, value) {
        if (!prompt || owner !== lease || prompt.lease !== owner || prompt.id !== id)
            return;
        send({
            action: "respond",
            lease: owner,
            promptId: id,
            requestId: prompt.requestId,
            value: value
        });
        // Drop display state immediately; credential input belongs only to its field.
        prompt = null;
    }
    function invalidate() {
        phase = "";
        codeSent = false;
        service = "";
        powerIntent = null;
        failed = true;
        scanPending = false;
        ready = false;
        prompt = null;
        authorization = null;
        defaultAgent = "";
        errorText = "Wireless controller interrupted; state not confirmed.";
        if (process.running) {
            process.signal(15);
            killDeadline.restart();
        }
    }
    Process {
        id: process
        command: ["python3", "-B", root.helperPath, "bluetooth"]
        stdinEnabled: true
        running: true
        onStarted: {
            root.failed = false;
            root.readyThisStart = false;
            healthDeadline.restart();
            root.syncPopupAgent();
        }
        onRunningChanged: {
            if (!running) {
                root.phase = "";
                root.codeSent = false;
                if (!root.readyThisStart)
                    root.unavailable = true;
                root.ready = false;
                root.service = "";
                root.powerIntent = null;
                root.busy = false;
                root.pending = false;
                root.prompt = null;
                root.authorization = null;
                root.defaultAgent = "";
                root.discovering = false;
                root.scanPending = false;
                deadline.stop();
                healthDeadline.stop();
                killDeadline.stop();
                root.errorText = "Bluetooth controls unavailable.";
                retry.restart();
            }
        }
        stdout: SplitParser {
            onRead: line => {
                if (root.failed)
                    return;
                try {
                    const value = JSON.parse(line);
                    if (!value.snapshot || !Array.isArray(value.snapshot.adapters) || !Array.isArray(value.snapshot.entries) || typeof value.ready !== "boolean" || typeof value.busy !== "boolean" || typeof value.error !== "string" || !Number.isInteger(value.requestId))
                        throw new Error("Invalid protocol");
                    healthDeadline.restart();
                    root.snapshot = value.snapshot;
                    root.ready = value.ready;
                    root.service = typeof value.service === "string" ? value.service : "";
                    if (value.ready) {
                        root.readyThisStart = true;
                        root.unavailable = false;
                    }
                    root.errorText = value.error;
                    root.errorCode = typeof value.code === "string" ? value.code : "";
                    root.phase = typeof value.phase === "string" ? value.phase : "";
                    root.codeSent = value.codeSent === true;
                    root.replyRequestId = value.requestId;
                    root.promptWithdrawal = Number.isInteger(value.promptWithdrawal) ? value.promptWithdrawal : 0;
                    root.discovering = value.discovering === true;
                    if (value.requestId === root.scanRequestId)
                        root.scanPending = false;
                    if (value.requestId === root.requestId) {
                        root.pending = false;
                        root.busy = value.busy;
                        if (!value.busy)
                            deadline.stop();
                    }
                    root.prompt = value.prompt && value.prompt.lease === root.lease && root.lease ? value.prompt : null;
                    const canAuthorize = root.popupAgentEnabled && !!root.lease && value.defaultAgentLease === root.lease;
                    root.defaultAgent = canAuthorize && typeof value.defaultAgent === "string" ? value.defaultAgent : "";
                    root.authorization = canAuthorize && value.authorization?.lease === root.lease
                            && value.authorization.id !== root.answeredAuthorization ? value.authorization : null;
                    if (value.requestId === root.requestId && !value.busy) {
                        if (value.requestId === root.powerRequestId && value.error) {
                            root.powerError = "Could not turn Bluetooth " + (root.powerRequestValue ? "on." : "off.");
                            root.powerIntent = null;
                        }
                        root.flushPower();
                    }
                    if (value.prompt && !root.prompt)
                        root.send({
                            action: "cancel",
                            lease: value.prompt.lease
                        });
                } catch (error) {
                    root.invalidate();
                    console.warn("harmony-panel: invalid wireless controller response");
                }
            }
        }
        stderr: SplitParser {
            // Never forward helper output: even an unexpected library diagnostic
            // must not cross the credential boundary into Quickshell logs.
            onRead: line => console.warn("harmony-panel: Bluetooth backend error")
        }
    }
    Timer {
        id: healthDeadline
        interval: 115000
        onTriggered: root.invalidate()
    }
    Timer {
        id: deadline
        interval: 115000
        onTriggered: root.invalidate()
    }
    Timer {
        id: killDeadline
        interval: 11000
        onTriggered: {
            if (process.running)
                process.signal(9);
        }
    }
    Timer {
        id: retry
        interval: 5000
        onTriggered: process.running = true
    }
}

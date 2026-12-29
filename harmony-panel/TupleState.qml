pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "components"

Scope {
    id: root
    property bool active: false
    property bool popupOpen: false
    readonly property string searchPath: [Quickshell.env("PATH"), Quickshell.env("HOME") + "/.local/bin", Quickshell.env("HOME") + "/bin"].filter(Boolean).join(":")
    readonly property var executable: ["/usr/bin/env", "PATH=" + searchPath, "tuple"]
    property var snapshot: null
    property bool unavailable: false
    readonly property var call: snapshot?.call ?? null
    readonly property string callId: call?.call_id ?? ""
    property var sharingScreen: null
    property bool lastKnownSharing: false
    readonly property bool shareIndicator: sharingScreen === true || (sharingScreen === null && lastKnownSharing)
    readonly property var account: snapshot?.user?.id ?? null
    readonly property bool connected: active && account !== null && snapshot?.connection.websocket_state === "connected"
    readonly property bool canDial: connected && snapshot.in_call === false && !call && !operation
    readonly property bool canShare: connected && !!callId && sharingScreen !== null && !operation && !shareGate.awaitingExit
    property var contacts: null
    property var rooms: null
    property bool contactsFailed: false
    property bool roomsFailed: false
    readonly property bool readingState: active && initial.running
    readonly property bool checkingState: checking.marked
    readonly property bool readingContacts: people.awaitingExit
    readonly property bool readingRooms: spaces.awaitingExit
    readonly property bool loadingContacts: contactRead.marked
    readonly property bool loadingRooms: roomRead.marked
    readonly property bool refreshing: readingContacts || readingRooms
    property var operation: null
    property bool accepted: false
    property string actionError: ""
    signal shareHandoffRequested()

    function tuple(args) {
        // Resolve Tuple with the child PATH, including common user installs.
        return executable.concat(["--format", "json"], args);
    }

    function observe() {
        if (!active || watch.running)
            return;
        initial.start();
        watch.running = true;
    }

    onActiveChanged: {
        if (active) {
            observe();
        } else {
            retry.stop();
            initial.stop();
            watch.running = false;
            snapshot = null;
            unavailable = false;
            sharingScreen = null;
            lastKnownSharing = false;
            actionError = "";
        }
    }

    onPopupOpenChanged: {
        if (popupOpen)
            refresh();
        else if (operation?.phase === "checkingShare")
            operation = null;
    }
    onCallIdChanged: {
        sharingScreen = null;
        observeSharing();
    }
    onSnapshotChanged: {
        if (snapshot?.in_call === false && !snapshot.call?.call_id) {
            lastKnownSharing = false;
            sharingScreen = null;
        }
    }
    onConnectedChanged: if (connected && popupOpen) refresh()
    onAccountChanged: {
        contacts = null;
        rooms = null;
        contactsFailed = false;
        roomsFailed = false;
        if (popupOpen)
            refresh();
    }

    function refresh() {
        if (!active || account === null)
            return;
        people.read(account, ["contacts", "list"]);
        spaces.read(account, ["rooms", "list", "--limit=-1"]);
    }

    function observeSharing() {
        if (active && callId)
            shareRead.read(callId, ["state", "--raw"]);
    }

    function parseShareSnapshot(success, output) {
        if (success) {
            try {
                return JSON.parse(output);
            } catch (_) {
                console.warn("harmony-panel: invalid Tuple share-state response");
            }
        }
        return null;
    }

    function receiveSharing(id, success, output) {
        if (!active || !callId)
            return;
        if (id !== callId) {
            observeSharing();
            return;
        }
        const current = parseShareSnapshot(success, output)?.current_call;
        // Never let a delayed reading from a different call set the badge.
        const mode = current?.id === id ? current.local?.share_state : null;
        sharingScreen = mode === "screen" ? true : mode === "audio" ? false : null;
        if (sharingScreen !== null)
            lastKnownSharing = sharingScreen;
        settle();
    }

    function requestShare(id, start) {
        if (!popupOpen || !canShare || id !== callId || sharingScreen === start)
            return;
        actionError = "";
        accepted = false;
        operation = {kind: start ? "share" : "unshare", target: id, phase: "checkingShare"};
        shareGate.read(id, ["state", "--raw"]);
    }

    function commitShare(id, success, output) {
        const request = operation;
        if (!request || request.phase !== "checkingShare" || request.target !== id)
            return;
        const state = parseShareSnapshot(success, output);
        const current = state?.current_call;
        if (!popupOpen || !connected || callId !== id || state?.websocket_state !== "connected" || current?.id !== id) {
            actionError = qsTr("Couldn’t verify the current call.");
            operation = null;
            return;
        }
        const mode = current.local?.share_state;
        const starting = request.kind === "share";
        if (mode !== "audio" && mode !== "screen") {
            actionError = qsTr("Couldn’t verify screen sharing.");
            operation = null;
            return;
        }
        if ((mode === "screen") === starting) {
            observeSharing();
            operation = null;
            return;
        }
        operation = {kind: request.kind, target: id};
        // The legacy commands act on Tuple's current call, not an ID. Recheck
        // immediately before dispatch and let Tuple own its native picker.
        if (starting)
            shareHandoffRequested();
        action.begin(executable.concat([request.kind]), starting ? 60 : 8);
    }

    function receive(job, success, output, destination) {
        if (!active || account !== job.owner) {
            if (popupOpen)
                refresh();
            return;
        }
        if (success) {
            try {
                const rows = JSON.parse(output);
                if (!Array.isArray(rows))
                    throw new Error("expected a JSON list");
                root[destination] = rows;
                root[destination + "Failed"] = false;
                return;
            } catch (_) {
                console.warn("harmony-panel: invalid Tuple " + destination + " response");
            }
        }
        root[destination + "Failed"] = true;
    }

    function dial(kind, target) {
        if (!canDial || typeof target !== "string" || target.length === 0)
            return;
        if (kind === "start" && !contactsFailed && contacts?.some(person => person.email === target))
            dispatch(kind, target, ["call", "start", "--", target], 32);
        else if (kind === "join" && !roomsFailed && rooms?.some(room => room.slug === target))
            dispatch(kind, target, ["rooms", "join", "--", target], 12);
    }

    function control(kind, id) {
        if (!connected || operation || !id || id === "current" || id !== call?.call_id)
            return;
        if (kind === "leave" || (kind === "mute" && call.muted === false) || (kind === "unmute" && call.muted === true))
            dispatch(kind, id, ["call", kind, "--call=" + id], 8);
    }

    function dispatch(kind, target, args, seconds) {
        actionError = "";
        operation = {kind, target};
        accepted = false;
        action.begin(tuple(args), seconds);
    }

    function settle() {
        if (!operation || !accepted || !snapshot)
            return;
        const {kind, target} = operation;
        const id = call?.call_id;
        if ((kind === "start" && id) || (kind === "join" && id && call.active_room_slug === target)
            || (kind === "leave" && (id ? id !== target : snapshot.in_call === false))
            || (kind === "unshare" && (id === target ? sharingScreen === false : !!id || snapshot.in_call === false))
            || ((kind === "mute" || kind === "unmute") && id === target && call.muted === (kind === "mute"))) {
            confirmation.stop();
            operation = null;
        }
    }

    function readState(line) {
        if (!active)
            return;
        try {
            const next = JSON.parse(line);
            if (typeof next?.in_call !== "boolean" || typeof next?.connection?.websocket_state !== "string")
                throw new Error("expected a Tuple state summary");
            initial.stop();
            unavailable = false;
            snapshot = next;
            settle();
        } catch (_) {
            console.warn("harmony-panel: invalid Tuple state response");
            snapshot = null;
            unavailable = true;
            watch.running = false;
        }
    }

    Timer {
        id: initial
        interval: 5000
        onTriggered: {
            console.warn("harmony-panel: Tuple state did not publish an initial snapshot");
            root.unavailable = true;
            watch.running = false;
        }
    }
    PopupPending {
        id: checking
        pending: root.readingState
    }
    PopupPending {
        id: contactRead
        pending: root.readingContacts
    }
    PopupPending {
        id: roomRead
        pending: root.readingRooms
    }
    Timer {
        id: retry
        interval: 10000
        onTriggered: root.observe()
    }
    Timer {
        // The bounded state stream omits share_state. Read full state only
        // during a call, and publish only the local share bit.
        interval: 1500
        repeat: true
        running: root.active && !!root.callId
        onTriggered: root.observeSharing()
    }
    Process {
        id: watch
        command: root.tuple(["state", "follow"])
        stdout: SplitParser {
            onRead: line => root.readState(line)
        }
        // Do not log contact, room or account details from CLI output.
        stderr: SplitParser {
            onRead: line => {}
        }
        onRunningChanged: {
            if (!running && root.active) {
                initial.stop();
                root.snapshot = null;
                root.unavailable = true;
                retry.restart();
            }
        }
        // qmllint disable signal-handler-parameters
        onExited: (code, status) => {
            if (root.active)
                console.warn("harmony-panel: Tuple state exited", code, status);
        }
        // qmllint enable signal-handler-parameters
    }

    component Request: Process {
        id: request
        property string label: ""
        property var owner: null
        property bool awaitingExit: false
        property bool started: false
        property bool collect: false
        signal done(bool success, int code, string output)

        function begin(argv: var, seconds: int): void {
            started = false;
            awaitingExit = true;
            command = ["timeout", "--kill-after=1s", seconds + "s"].concat(argv);
            running = true;
        }
        function read(account: var, args: var): void {
            if (awaitingExit || running)
                return;
            owner = account;
            begin(root.tuple(args), 5);
        }

        stdout: StdioCollector { id: output }
        stderr: SplitParser {
            onRead: line => {}
        }
        onStarted: started = true
        onRunningChanged: {
            if (!running && awaitingExit && !started) {
                awaitingExit = false;
                console.warn("harmony-panel: Tuple request failed to start", label);
                done(false, -1, "");
            }
        }
        // qmllint disable signal-handler-parameters
        onExited: (code, status) => {
            awaitingExit = false;
            if (code !== 0 || status !== 0)
                console.warn("harmony-panel: Tuple request failed", label, code, status);
            done(code === 0 && status === 0, code, collect ? output.text : "");
        }
        // qmllint enable signal-handler-parameters
    }

    Request {
        id: people
        label: "contacts"
        collect: true
        onDone: (ok, code, output) => root.receive(people, ok, output, "contacts")
    }
    Request {
        id: spaces
        label: "rooms"
        collect: true
        onDone: (ok, code, output) => root.receive(spaces, ok, output, "rooms")
    }
    Request {
        id: shareRead
        label: "share state"
        collect: true
        onDone: (ok, code, output) => root.receiveSharing(shareRead.owner, ok, output)
    }
    Request {
        id: shareGate
        label: "verify share target"
        collect: true
        onDone: (ok, code, output) => root.commitShare(shareGate.owner, ok, output)
    }
    Request {
        id: action
        label: root.operation?.kind ?? "call"
        onDone: (ok, code) => {
            const kind = root.operation?.kind;
            if (ok) {
                if (kind === "share") {
                    // A successful picker launch isn't a confirmed share.
                    root.operation = null;
                    root.observeSharing();
                    return;
                }
                root.accepted = true;
                confirmation.restart();
                if (kind === "unshare")
                    root.observeSharing();
                root.settle();
                return;
            }
            if (root.active)
                root.actionError = code === 2 && kind === "start" ? qsTr("Call didn’t connect.")
                    : kind === "start" ? qsTr("Couldn’t start the call.")
                    : kind === "join" ? qsTr("Couldn’t join the room.")
                    : kind === "leave" ? qsTr("Couldn’t leave the call.")
                    : kind === "share" ? qsTr("Couldn’t start screen sharing.")
                    : kind === "unshare" ? qsTr("Couldn’t stop screen sharing.")
                    : qsTr("Couldn’t change the microphone state.");
            root.operation = null;
        }
    }
    Timer {
        id: confirmation
        interval: 5000
        onTriggered: {
            console.warn("harmony-panel: Tuple did not confirm action", root.operation?.kind);
            root.actionError = root.active ? qsTr("Couldn’t confirm the change.") : "";
            root.operation = null;
        }
    }
}

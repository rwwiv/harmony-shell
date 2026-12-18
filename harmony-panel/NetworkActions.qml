import QtQuick

Item {
    id: root
    property var controller: null
    property var leaseController: null
    property string owner: ""
    property bool opened: false
    property bool pickerMode: false
    property string adapterPath: ""
    property string page: "overview"
    property bool submitted: false
    property string respondedPromptId: ""
    property bool retrying: false
    property string localError: ""
    readonly property string powerError: ownsLease && controller.powerOwner === owner && controller.powerTarget === adapterPath ? controller.powerError : ""
    readonly property string operation: ownsLease && (controller.busy || controller.pending) ? controller.requestAction : ""
    property var connectionContext: null
    readonly property var adapters: controller && controller.snapshot ? controller.snapshot.adapters : []
    readonly property var adapter: adapters.find(a => a.path === adapterPath) || null
    readonly property var entries: controller && controller.snapshot ? controller.snapshot.entries.filter(e => e.adapter === adapterPath) : []
    readonly property var displayedEntries: connectionContext && validContext() && connectionContext.entry && !entries.some(e => e.path === connectionContext.path) ? entries.concat([connectionContext.entry]) : entries
    readonly property bool ownsLease: !!controller && !!owner && owner === controller.lease
    readonly property bool ready: !!controller && ownsLease && controller.ready && !!adapter
    readonly property bool idle: !!controller && ready && !controller.busy && !controller.pending
    readonly property bool canChoose: ready && (idle || operation === "connect")
    readonly property bool connectionPending: !!connectionContext && ownsLease && !!controller && connectionContext.requestId === controller.requestId && (controller.busy || controller.pending)
    readonly property bool pending: ready && controller.powerIntent !== undefined && controller.powerIntent !== null && controller.powerTarget === adapterPath && controller.powerOwner === owner
    readonly property var shownPower: ready ? pending ? controller.powerIntent : adapter.powered : null
    readonly property bool scanning: ready && adapter.scanning === true
    readonly property var rawPrompt: controller && ownsLease && controller.ready && controller.prompt && controller.prompt.lease === owner ? controller.prompt : null
    readonly property var prompt: rawPrompt && validContext() && rawPrompt.requestId === connectionContext.requestId ? rawPrompt : null
    readonly property string promptKey: prompt ? prompt.lease + ":" + prompt.id + ":" + prompt.kind : ""
    readonly property bool localCredentialPrompt: ready && !!prompt && prompt.requestId === controller.requestId && "localCredentialPrompt" in controller && controller.localCredentialPrompt === true
    readonly property bool canInterruptCredentialPrompt: ready && !!prompt && prompt.requestId === controller.requestId && "canCancelCredentialPrompt" in controller && controller.canCancelCredentialPrompt === true
    readonly property bool canDisconnect: ready && !!adapter.network && adapter.connected === true && (idle || canInterruptCredentialPrompt)
    signal clearSecret
    signal retryPassphrase(string id)
    signal credentialRejected
    signal connectionFailed(int requestId)

    function chooseAdapter() {
        if (adapter)
            return;
        selectAdapter(adapters.length ? adapters[0].path : "");
    }
    function open() {
        close();
        opened = true;
        leaseController = controller;
        owner = controller ? controller.acquire() : "";
        page = "overview";
        localError = "";
        chooseAdapter();
    }
    function openPicker() {
        if (!opened)
            open();
        pickerMode = true;
        navigate("nearby");
    }
    function close() {
        pickerMode = false;
        connectionContext = null;
        submitted = false;
        retrying = false;
        clearSecret();
        if (leaseController && owner)
            leaseController.release(owner);
        owner = "";
        leaseController = null;
        opened = false;
    }
    function navigate(next) {
        localError = "";
        if (rawPrompt || (connectionContext && connectionContext.page !== next))
            cancel();
        page = next;
    }
    function scan() {
        if (page !== "nearby" || !idle || !adapter.powered || scanning)
            return -1;
        const previous = controller.requestId;
        controller.request("scan", adapterPath, null, owner);
        if (controller.requestId !== previous + 1)
            return -1;
        localError = "";
        return controller.requestId;
    }
    function clearConnection() {
        connectionContext = null;
        submitted = false;
        respondedPromptId = "";
        retrying = false;
        clearSecret();
    }
    function cancel() {
        clearConnection();
        if (controller && ownsLease)
            controller.cancel(owner);
    }
    function selectAdapter(path) {
        if (path === adapterPath || (path && !adapters.some(a => a.path === path)))
            return;
        leaveManagement();
        adapterPath = path;
        if (pickerMode)
            page = "nearby";
    }
    function leaveManagement() {
        cancel();
        page = "overview";
    }
    function canConnect(entry) {
        return !!entry && entry.available !== false && !entry.connected && !entry.blocked && (entry.security === "open" || entry.security === "psk" || (entry.security === "8021x" && entry.saved));
    }
    function connectEntry(path) {
        const entry = entries.find(e => e.path === path);
        if (!canChoose || !adapter.powered || !canConnect(entry) || (connectionPending && connectionContext.path === path))
            return;
        localError = "";
        dispatchConnect("connect", entry.path, null, {
            path: entry.path,
            entry: entry,
            page: page
        });
    }
    function validContext() {
        const context = connectionContext;
        return !!controller && !!context && ready && context.owner === owner && context.adapter === adapterPath && (context.requestId === controller.requestId || !!context.outcome) && (!context.path || entries.some(e => e.path === context.path) || controller.busy || controller.pending || rawPrompt || !!context.outcome || !!controller.errorText);
    }
    function validateContext() {
        if (!controller || !opened || !ownsLease)
            return;
        if (submitted && prompt && prompt.id === respondedPromptId && controller.errorText) {
            submitted = false;
            localError = controller.errorText;
            credentialRejected();
        }
        if (connectionContext && connectionContext.outcome && connectionContext.requestId !== controller.requestId)
            return;
        if (rawPrompt && validContext() && (connectionContext.obsoletePrompts || []).indexOf(rawPrompt.requestId) >= 0)
            return;
        if (connectionContext && !controller.busy && !controller.pending && !rawPrompt) {
            const code = controller.errorCode || "";
            if (controller.errorText && code !== "Cancelled" && code !== "Superseded") {
                const firstFailure = !connectionContext.outcome;
                connectionContext = Object.assign({}, connectionContext, {
                    outcome: controller.errorText
                });
                if (firstFailure)
                    connectionFailed(connectionContext.requestId);
            } else {
                connectionContext = null;
                submitted = false;
                clearSecret();
            }
            retrying = false;
            return;
        }
        if ((connectionContext && !validContext()) || (rawPrompt && (!validContext() || rawPrompt.requestId !== connectionContext.requestId))) {
            cancel();
            localError = qsTr("This connection changed. Choose the network again to retry.");
        }
    }
    function refreshContext() {
        const entry = connectionContext ? entries.find(e => e.path === connectionContext.path) : null;
        if (connectionContext && !connectionPending && (!entry || entry.connected || entry.blocked)) {
            clearConnection();
            return;
        }
        if (entry && entry !== connectionContext.entry)
            connectionContext = Object.assign({}, connectionContext, {
                entry: entry
            });
        validateContext();
    }
    function dispatchConnect(action, target, value, context) {
        const previous = controller.requestId;
        const obsoletePrompts = connectionPending ? (connectionContext.obsoletePrompts || []).concat([connectionContext.requestId]) : [];
        const keptDraft = submitted && connectionContext && context.path === connectionContext.path;
        if (!keptDraft)
            clearSecret();
        controller.request(action, target, value, owner);
        // The controller returns undefined; only its incremented request ID acknowledges dispatch.
        if (controller.requestId !== previous + 1)
            return;
        submitted = !!keptDraft;
        retrying = !!keptDraft;
        connectionContext = Object.assign({}, context, {
            owner: owner,
            adapter: adapterPath,
            requestId: controller.requestId,
            obsoletePrompts: obsoletePrompts
        });
        // Admission can reject without ever changing busy or pending.
        if (idle && controller.replyRequestId === connectionContext.requestId)
            validateContext();
    }
    function forget(path) {
        if (!idle || !entries.some(e => e.saved && e.known === path))
            return;
        clearConnection();
        controller.request("forget", path, null, owner);
    }
    function disconnect() {
        if (!canDisconnect)
            return;
        const target = adapter.network;
        const selectedAdapter = adapterPath;
        const lease = owner;
        if (canInterruptCredentialPrompt)
            cancel();
        // Cancellation can publish a fresh observation; never act on the held
        // connection presentation or an adapter that has since changed state.
        if (!idle || owner !== lease || adapterPath !== selectedAdapter || adapter.network !== target || adapter.connected !== true)
            return;
        clearConnection();
        controller.request("disconnect", selectedAdapter, target, lease);
    }
    function power(path) {
        const target = adapters.find(a => a.path === (path || adapterPath));
        if (ready && target && typeof target.powered === "boolean") {
            if (!connectionPending)
                clearConnection();
            controller.requestPower(target.path, !(pending && target.path === adapterPath ? shownPower : target.powered), owner);
        }
    }
    function respond(id, value) {
        if (!prompt || prompt.id !== id || prompt.kind !== "RequestPassphrase") {
            clearSecret();
            return;
        }
        submitted = true;
        respondedPromptId = id;
        localError = "";
        controller.respond(owner, id, value);
    }
    function joinDraft() {
        if (submitted && connectionContext && idle)
            connectEntry(connectionContext.path);
    }
    onControllerChanged: {
        if (opened)
            close();
    }
    onAdaptersChanged: chooseAdapter()
    onEntriesChanged: Qt.callLater(refreshContext)
    onRawPromptChanged: Qt.callLater(validateContext)
    onIdleChanged: {
        if (idle)
            Qt.callLater(validateContext);
    }
    onOwnsLeaseChanged: {
        if (!ownsLease) {
            connectionContext = null;
            submitted = false;
            retrying = false;
            clearSecret();
        }
    }
    onReadyChanged: if (!ready)
        cancel()
    onPromptKeyChanged: {
        if (prompt && retrying) {
            retrying = false;
            retryPassphrase(prompt.id);
        } else if (prompt && prompt.id !== respondedPromptId) {
            submitted = false;
            clearSecret();
        } else if (!submitted)
            clearSecret();
    }
    Component.onDestruction: close()
}

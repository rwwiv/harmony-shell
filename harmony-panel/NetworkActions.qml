import QtQuick

Item {
    id: root
    property var controller: null
    property var leaseController: null
    property string owner: ""
    property bool opened: false
    property bool pickerMode: false
    property string adapterPath: ""
    property string preferredInterface: ""
    property string page: "overview"
    property string selectedPath: ""
    property string selectedKnown: ""
    property var queued: null
    property var hiddenProposal: null
    property bool scanOwned: false
    property int scanTimeoutMs: 18000
    property string localError: ""
    property string operation: ""
    property var connectionContext: null
    readonly property var adapters: controller && controller.snapshot ? controller.snapshot.adapters : []
    readonly property var adapter: adapters.find(a => a.path === adapterPath) || null
    readonly property var entries: controller && controller.snapshot ? controller.snapshot.entries.filter(e => e.adapter === adapterPath) : []
    readonly property var selected: entries.find(e => e.path === selectedPath && e.known === selectedKnown) || null
    readonly property bool ownsLease: !!controller && !!owner && owner === controller.lease
    readonly property bool ready: !!controller && ownsLease && controller.ready && !!adapter
    readonly property bool idle: !!controller && ready && !controller.busy && !controller.pending
    readonly property var rawPrompt: controller && ownsLease && controller.ready && controller.prompt && controller.prompt.lease === owner ? controller.prompt : null
    readonly property var prompt: rawPrompt && validContext() && rawPrompt.requestId === connectionContext.requestId ? rawPrompt : null
    readonly property string promptKey: prompt ? prompt.lease + ":" + prompt.id + ":" + prompt.kind : ""
    signal clearSecret

    function chooseAdapter() {
        if (adapter)
            return;
        queued = null;
        selectAdapter(adapters.length ? adapters[0].path : "");
    }
    function open() {
        close();
        opened = true;
        leaseController = controller;
        owner = controller ? controller.acquire() : "";
        page = "overview";
        localError = "";
        operation = "";
        chooseAdapter();
    }
    function openPicker() {
        if (!opened)
            open();
        pickerMode = true;
        navigate("nearby");
    }
    function selectPickerAdapter(path) {
        if (!opened || !adapters.some(a => a.path === path))
            return;
        selectAdapter(path);
        localError = "";
    }
    function close() {
        pickerMode = false;
        connectionContext = null;
        queued = null;
        hiddenProposal = null;
        scanOwned = false;
        scanDeadline.stop();
        clearSecret();
        if (leaseController && owner)
            leaseController.release(owner);
        owner = "";
        leaseController = null;
        opened = false;
    }
    function navigate(next) {
        queued = null;
        if (next !== "confirm-hidden")
            hiddenProposal = null;
        localError = "";
        if (page === "nearby" && next !== "nearby")
            stopScan();
        if (rawPrompt || (connectionContext && connectionContext.page !== next))
            cancel();
        page = next;
        if (next === "nearby")
            scan();
    }
    function stopScan() {
        scanDeadline.stop();
        if (controller && scanOwned && ownsLease)
            controller.cancel(owner);
        scanOwned = false;
    }
    function scan() {
        if (page !== "nearby" || !idle || !adapter.powered || queued)
            return;
        const previous = controller.requestId;
        controller.request("scan", adapterPath, null, owner);
        if (controller.requestId !== previous + 1)
            return;
        localError = "";
        scanOwned = true;
        operation = "scan";
        scanDeadline.restart();
    }
    function cancel() {
        queued = null;
        connectionContext = null;
        operation = "";
        clearSecret();
        if (controller && ownsLease)
            controller.cancel(owner);
    }
    function selectAdapter(path) {
        if (path === adapterPath)
            return;
        leaveManagement();
        adapterPath = path;
        if (pickerMode)
            page = "nearby";
    }
    function leaveManagement() {
        stopScan();
        cancel();
        selectedPath = "";
        selectedKnown = "";
        hiddenProposal = null;
        page = "overview";
    }
    function navigateAdapter(path, next) {
        if (!opened || !ownsLease || !controller.ready || (next !== "overview" && next !== "nearby" && next !== "saved"))
            return;
        const target = adapters.find(a => a.path === path);
        if (!target || (next === "nearby" && !target.powered))
            return;
        selectAdapter(path);
        if (ready && adapterPath === path)
            navigate(next);
    }
    function canConnect(entry) {
        return !!entry && entry.available !== false && !entry.connected && !entry.blocked && (entry.security === "open" || entry.security === "psk" || (entry.security === "8021x" && entry.saved));
    }
    function connectEntry(path) {
        const entry = entries.find(e => e.path === path);
        if (!ready || !adapter.powered || !canConnect(entry))
            return;
        if (!idle && !scanOwned)
            return;
        localError = "";
        queued = {
            path: path,
            adapter: adapterPath,
            owner: owner,
            page: page,
            known: entry.known
        };
        if (scanOwned)
            stopScan();
        flush();
    }
    function flush() {
        if (!queued || !idle)
            return;
        const q = queued;
        queued = null;
        const entry = entries.find(e => e.path === q.path && e.known === q.known);
        if (q.owner !== owner || q.adapter !== adapterPath || q.page !== page || !adapter.powered || !canConnect(entry))
            return;
        dispatchConnect("connect", entry.path, null, {
            path: entry.path,
            known: entry.known,
            page: page
        });
    }
    function validContext() {
        const context = connectionContext;
        return !!controller && !!context && ready && context.owner === owner && context.adapter === adapterPath && context.requestId === controller.requestId && (!context.path || entries.some(e => e.path === context.path && e.known === context.known && e.available !== false));
    }
    function validateContext() {
        if (!controller || !opened || !ownsLease)
            return;
        if (connectionContext && !controller.busy && !controller.pending && !rawPrompt) {
            connectionContext = null;
            return;
        }
        if ((connectionContext && !validContext()) || (rawPrompt && (!validContext() || rawPrompt.requestId !== connectionContext.requestId))) {
            cancel();
            localError = qsTr("This connection changed. Choose the network again to retry.");
        }
    }
    function dispatchConnect(action, target, value, context) {
        const previous = controller.requestId;
        operation = "connect";
        controller.request(action, target, value, owner);
        // The controller returns undefined; only its incremented request ID acknowledges dispatch.
        if (controller.requestId !== previous + 1)
            return;
        connectionContext = Object.assign({}, context, {
            owner: owner,
            adapter: adapterPath,
            requestId: controller.requestId
        });
    }
    function manage(entry) {
        selectedPath = entry.path;
        selectedKnown = entry.known;
        navigate("saved-entry");
    }
    function forget() {
        if (!idle || !selected || !selected.saved)
            return;
        operation = "forget";
        controller.request("forget", selected.path, null, owner);
        navigate("saved");
    }
    function validSsid(value) {
        if (!value || /[\u0000-\u001f\u007f]/.test(value))
            return false;
        try {
            return unescape(encodeURIComponent(value)).length <= 32;
        } catch (_) {
            return false;
        }
    }
    function manual(ssid, security) {
        if (!idle || !adapter.powered || !validSsid(ssid) || (security !== "open" && security !== "psk"))
            return;
        dispatchConnect("connect-hidden", adapterPath, {
            ssid: ssid,
            security: security
        }, {
            ssid: ssid,
            page: "manual"
        });
    }
    function prepareHidden(ssid) {
        if (!idle || !adapter.powered || !validSsid(ssid))
            return;
        const proposal = {
            ssid: ssid,
            adapter: adapterPath,
            owner: owner
        };
        navigate("confirm-hidden");
        hiddenProposal = proposal;
    }
    function confirmHidden() {
        const proposal = hiddenProposal;
        if (!idle || !adapter.powered || !proposal || proposal.adapter !== adapterPath || proposal.owner !== owner || !validSsid(proposal.ssid))
            return;
        hiddenProposal = null;
        dispatchConnect("connect-hidden", adapterPath, {
            ssid: proposal.ssid,
            security: "auto",
            allowUnsecured: true
        }, {
            ssid: proposal.ssid,
            page: "manual"
        });
        navigate("manual");
    }
    function power(path) {
        const target = adapters.find(a => a.path === (path || adapterPath));
        if (idle && target) {
            operation = "power";
            controller.request("power", target.path, !target.powered, owner);
        }
    }
    function respond(id, value) {
        if (!prompt || prompt.id !== id || prompt.kind !== "RequestPassphrase") {
            clearSecret();
            return;
        }
        controller.respond(owner, id, value);
        clearSecret();
    }
    onControllerChanged: {
        if (opened)
            close();
    }
    onAdaptersChanged: chooseAdapter()
    onEntriesChanged: Qt.callLater(validateContext)
    onRawPromptChanged: Qt.callLater(validateContext)
    onIdleChanged: {
        if (idle) {
            operation = "";
            scanOwned = false;
            scanDeadline.stop();
            Qt.callLater(() => {
                if (root) {
                    validateContext();
                    flush();
                }
            });
        }
    }
    onOwnsLeaseChanged: {
        if (!ownsLease) {
            connectionContext = null;
            queued = null;
            hiddenProposal = null;
            stopScan();
            clearSecret();
        }
    }
    onReadyChanged: {
        if (!ready) {
            connectionContext = null;
            queued = null;
            hiddenProposal = null;
            stopScan();
            clearSecret();
        }
    }
    onPromptKeyChanged: clearSecret()
    Component.onDestruction: close()
    Timer {
        id: scanDeadline
        interval: root.scanTimeoutMs
        onTriggered: {
            root.queued = null;
            root.stopScan();
            root.localError = qsTr("Scan timed out. Try again.");
        }
    }
}

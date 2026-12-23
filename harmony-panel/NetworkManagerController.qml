pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Networking

// Native 0.3.2 NetworkManager adapter for NetworkActions.
// No helper process or credential store. Discovery and activation require UI actions.
Scope {
    id: root
    property var networking: Networking
    property bool active: true
    readonly property string kind: "wifi"
    readonly property string powerScope: "global"
    readonly property string powerLabel: qsTr("Wi-Fi (all adapters)")
    property int requestDeadlineMs: 45000
    property int scanActivationDeadlineMs: 15000

    property var snapshot: ({
            adapters: [],
            entries: []
        })
    property bool ready: false
    property bool unavailable: true
    property string service: ""
    property bool readyThisStart: false
    property bool failed: false
    readonly property bool unobserved: active && observation.available && !ready && !readyThisStart && !failed
    property bool busy: false
    property bool pending: false
    property bool scanPending: false
    property var scanReply: null
    property string errorText: ""
    property string errorCode: ""
    property string phase: ""
    property bool codeSent: false
    property int replyRequestId: 0
    property int promptWithdrawal: 0
    property bool passphraseSent: false
    property string requestAction: ""
    property string requestOwner: ""
    property var prompt: null
    property int requestId: 0
    property int leaseId: 0
    property string lease: ""
    property var powerIntent: null
    property int powerRevision: 0
    property string powerTarget: ""
    property string powerOwner: ""
    property int powerRequestId: -1
    property bool powerRequestValue: false
    property string powerError: ""

    property int generation: 0
    property int promptSequence: 0
    property var devices: []
    property var networks: []
    property var operation: null
    readonly property bool localCredentialPrompt: !!operation && operation.action === "connect" && !operation.dispatched && !!prompt
    readonly property bool canCancelCredentialPrompt: !!operation && operation.action === "connect" && !!prompt && !pending && !!operation.network && !operation.network.stateChanging
    property var scan: null
    // Native failure signals carry no request identifier. Do not reuse an
    // abandoned, unresolved network object for another credential transaction.
    property var abandoned: []
    readonly property var observation: observe()

    function observe() {
        if (!active || !networking)
            return {
                available: false,
                devices: []
            };
        const supported = networking.backend === NetworkBackendType.NetworkManager;
        const result = [];
        for (const device of networking.devices.values) {
            if (device.type !== DeviceType.Wifi || !device.nmManaged || !device.name)
                continue;
            // Access-point, ad-hoc and mesh management remain external.
            if (device.mode !== WifiDeviceMode.Station && device.mode !== WifiDeviceMode.Unknown)
                continue;
            const entries = [];
            for (const network of device.networks.values) {
                if (network.device !== device)
                    continue;
                entries.push({
                    object: network,
                    name: network.name,
                    security: network.security,
                    known: network.known,
                    connected: network.connected,
                    state: network.state,
                    changing: network.stateChanging,
                    strength: network.signalStrength
                });
            }
            result.push({
                object: device,
                name: device.name,
                connected: device.connected,
                state: device.state,
                scanning: device.scannerEnabled,
                entries: entries
            });
        }
        return {
            available: supported,
            enabled: networking.wifiEnabled,
            hardware: networking.wifiHardwareEnabled,
            devices: result
        };
    }

    function securityName(value) {
        switch (value) {
        case WifiSecurityType.Open:
            return "open";
        case WifiSecurityType.WpaPsk:
        case WifiSecurityType.Wpa2Psk:
        case WifiSecurityType.Sae:
            return "psk";
        case WifiSecurityType.WpaEap:
        case WifiSecurityType.Wpa2Eap:
        case WifiSecurityType.Wpa3SuiteB192:
            return "8021x";
        case WifiSecurityType.Owe:
            // Native connect() supports OWE without a PSK. The existing picker
            // omits this distinct marker rather than labeling it unsecured.
            return "owe";
        // WEP, LEAP and unknown types are intentionally blocked.
        default:
            return "unsupported";
        }
    }

    function refresh() {
        const value = observation;
        const nextDevices = [];
        const nextNetworks = [];
        const adapters = [];
        const entries = [];
        if (value.available) {
            for (const item of value.devices) {
                let record = devices.find(d => d.object === item.object && d.name === item.name);
                if (!record)
                    record = {
                        object: item.object,
                        name: item.name,
                        path: "nm-device:" + encodeURIComponent(item.name) + ":" + (++generation)
                    };
                nextDevices.push(record);
                let current = "";
                for (const entry of item.entries) {
                    let network = networks.find(n => n.object === entry.object && n.device === record.object && n.name === entry.name && n.security === entry.security);
                    if (!network)
                        network = {
                            object: entry.object,
                            device: record.object,
                            name: entry.name,
                            security: entry.security,
                            path: record.path + "/network:" + (++generation)
                        };
                    nextNetworks.push(network);
                    if (entry.connected || entry.state === ConnectionState.Connecting)
                        current = network.path;
                    const security = securityName(entry.security);
                    entries.push({
                        path: network.path,
                        adapter: record.path,
                        name: entry.name,
                        security: security,
                        saved: entry.known,
                        known: entry.known ? network.path : "",
                        connected: entry.connected,
                        available: true,
                        blocked: security === "unsupported" || !entry.connected && abandoned.includes(entry.object),
                        signal: Math.round(Math.max(0, Math.min(1, entry.strength)) * 100)
                    });
                }
                adapters.push({
                    path: record.path,
                    name: item.name,
                    label: powerLabel,
                    powered: value.enabled,
                    powerScope: powerScope,
                    blocked: value.hardware ? null : "hard",
                    connected: item.connected,
                    state: item.state === ConnectionState.Connecting ? "connecting" : item.connected ? "connected" : "disconnected",
                    network: current,
                    scanning: item.scanning
                });
            }
        }
        devices = nextDevices;
        networks = nextNetworks;
        const unresolved = abandoned.filter(n => n && networks.some(r => r.object === n) && !n.connected);
        if (unresolved.length !== abandoned.length)
            abandoned = unresolved;
        const live = active && value.available && adapters.length > 0;
        // Publish the failure before ready changes: consumers cancel their lease
        // on loss, which must not turn an unconfirmed write into plain Cancelled.
        if (operation && (!live || !targetPresent(operation)))
            finish("TargetChanged", qsTr("Network changed; state not confirmed."));
        snapshot = {
            adapters: adapters,
            entries: entries
        };
        // backend is constant even when NM is absent. A managed Wi-Fi device
        // is the only liveness evidence exposed by this API; absence is unknown,
        // never proof that the daemon is absent or that there is no Wi-Fi card.
        ready = live;
        unavailable = !ready;
        service = ready ? "NetworkManager" : "";
        if (ready) {
            readyThisStart = true;
            failed = false;
        }
        if (scan && (!ready || !value.enabled || !value.hardware || !devices.some(d => d.object === scan.device)))
            stopScan(true);
        acknowledgeScanner();
        if (!operation)
            return;
        const op = operation;
        if (!validOperation(op)) {
            finish("TargetChanged", qsTr("Network changed; state not confirmed."));
            return;
        }
        if (op.action === "power") {
            if (networking.wifiEnabled === op.value)
                finish("", "");
        } else if (op.action === "connect") {
            if (op.network.connected && op.network.state === ConnectionState.Connected)
                finish(op.dispatched ? "" : "Superseded", "");
        } else if (op.action === "disconnect") {
            if (!op.device.connected && !op.network.connected && op.device.state === ConnectionState.Disconnected && op.network.state === ConnectionState.Disconnected)
                finish("", "");
        } else if (op.action === "forget" && !op.network.known) {
            finish("", "");
        }
    }

    function targetPresent(op) {
        // Read the actual object models here, not only the deferred snapshot.
        // A response in the same event turn as removal must never receive a PSK.
        return !!op && active && !!networking && networking.backend === NetworkBackendType.NetworkManager && networking.devices.values.includes(op.device) && op.device.nmManaged && op.device.type === DeviceType.Wifi && (op.device.mode === WifiDeviceMode.Station || op.device.mode === WifiDeviceMode.Unknown) && devices.some(d => d.object === op.device && d.path === op.adapter && d.name === op.device.name) && (!op.network || op.device.networks.values.includes(op.network) && op.network.device === op.device && op.network.name === op.name && op.network.security === op.security && networks.some(n => n.object === op.network && n.path === op.target && n.device === op.device));
    }

    function validOperation(op) {
        return !!op && operation === op && ready && op.owner === lease && !!lease && targetPresent(op) && (op.action !== "connect" || networking.wifiEnabled && networking.wifiHardwareEnabled);
    }

    function acquire() {
        if (lease)
            release(lease);
        lease = "wifi:" + (++leaseId);
        return lease;
    }

    function release(owner) {
        if (!owner || owner !== lease)
            return;
        cancel(owner);
        stopScan(false);
        lease = "";
    }

    function withdrawPrompt() {
        if (prompt)
            promptWithdrawal++;
        prompt = null;
    }

    function finish(code, message) {
        const op = operation;
        if (!op)
            return;
        if (["TargetChanged", "BackendError", "Timeout", "Cancelled", "Superseded"].includes(code) && op.action === "connect" && op.dispatched && !prompt && op.network && !op.network.connected) {
            abandoned = abandoned.concat([op.network]);
            Qt.callLater(refresh);
        }
        deadline.stop();
        operation = null;
        withdrawPrompt();
        errorCode = code;
        errorText = message;
        replyRequestId = op.id;
        phase = "";
        if (op.action === "power" && op.powerRevision === powerRevision) {
            powerError = message;
            powerIntent = null;
        }
        busy = false;
        pending = false;
        Qt.callLater(flushPower);
    }

    function cancel(owner) {
        if (!owner || owner !== lease)
            return;
        powerIntent = null;
        // Native 0.3.2 hides unsaved networks when the scanner stops. The
        // popup lease owns discovery; cancelling credentials must retain it.
        finish("Cancelled", "");
        withdrawPrompt();
        // Closing the popup cancels ownership, not a connection. There is no
        // cancellable native connect handle; never call disconnect() here.
    }

    function requestPower(target, value, owner) {
        if (!ready || owner !== lease || !owner || typeof value !== "boolean" || !devices.some(d => d.path === target))
            return;
        powerRevision++;
        powerTarget = target;
        powerOwner = owner;
        powerError = "";
        powerIntent = value;
        flushPower();
    }

    function flushPower() {
        if (powerIntent === null || busy || pending)
            return;
        if (!ready || powerOwner !== lease || !devices.some(d => d.path === powerTarget)) {
            powerIntent = null;
            return;
        }
        if (networking.wifiEnabled === powerIntent) {
            powerIntent = null;
            return;
        }
        request("power", powerTarget, powerIntent, powerOwner);
    }

    function request(action, target, value, owner) {
        if (!ready || !owner || owner !== lease)
            return;
        const supersedes = action === "connect" && operation && operation.action === "connect";
        if ((busy || pending) && !supersedes)
            return;
        if (supersedes)
            finish("Superseded", "");
        requestId++;
        requestAction = action;
        requestOwner = owner;
        if (action === "power") {
            powerRequestId = requestId;
            powerRequestValue = value === true;
        }
        errorCode = "";
        errorText = "";
        passphraseSent = false;
        const device = devices.find(d => d.path === target);
        let network = networks.find(n => n.path === target);
        if (action === "disconnect")
            network = networks.find(n => n.path === value && device && n.device === device.object);
        const adapter = device || (network ? devices.find(d => d.object === network.device) : null);
        if (action === "scan") {
            startScan(adapter, target, owner);
            return;
        }
        if (!["power", "connect", "disconnect", "forget"].includes(action)) {
            reject("Unsupported", qsTr("This Wi-Fi operation is not supported."));
            return;
        }
        if (!adapter || (action !== "power" && !network)) {
            reject("TargetChanged", qsTr("Network is no longer available."));
            return;
        }
        const object = network ? network.object : null;
        const security = object ? securityName(object.security) : "";
        const shown = network ? snapshot.entries.find(entry => entry.path === target) : null;
        if (action === "connect" && (!shown || shown.name !== object.name || shown.security !== security)) {
            reject("TargetChanged", qsTr("Network changed; choose the network again."));
            return;
        }
        if (action === "connect" && (security === "unsupported" || security === "8021x" && !object.known || abandoned.includes(object) || object.stateChanging)) {
            reject("Unsupported", qsTr("This network cannot be joined right now."));
            return;
        }
        if (action === "connect" && (!networking.wifiEnabled || !networking.wifiHardwareEnabled) || action === "disconnect" && (!object.connected || !adapter.object.connected) || action === "forget" && !object.known || action === "power" && (typeof value !== "boolean" || value && !networking.wifiHardwareEnabled)) {
            reject("InvalidState", qsTr("Wi-Fi state changed; request not sent."));
            return;
        }
        operation = {
            id: requestId,
            owner: owner,
            action: action,
            powerRevision: powerRevision,
            adapter: adapter.path,
            device: adapter.object,
            target: network ? network.path : target,
            network: object,
            name: object ? object.name : "",
            security: object ? object.security : null,
            dispatched: false,
            value: value
        };
        busy = true;
        pending = true;
        phase = action === "connect" ? "connecting" : action;
        deadline.restart();
        if (!validOperation(operation)) {
            finish("TargetChanged", qsTr("Network changed; request not sent."));
            return;
        }
        if (action === "connect" && security === "psk" && !object.known) {
            // No profile creation or activation until the user submits Join.
            deadline.stop();
            requestPassphrase(operation);
            return;
        }
        try {
            if (action === "power")
                networking.wifiEnabled = value;
            else if (action === "connect") {
                operation.dispatched = true;
                object.connect();
            } else if (action === "disconnect")
                object.disconnect();
            else
                object.forget();
        } catch (_) {
            // Do not forward backend exception text across the secret boundary.
            finish("BackendError", qsTr("Network request failed; state not confirmed."));
        }
        Qt.callLater(refresh);
    }

    function reject(code, message) {
        errorCode = code;
        errorText = message;
        replyRequestId = requestId;
        if (requestAction === "power") {
            powerIntent = null;
            powerError = message;
        }
    }

    function requestPassphrase(op) {
        if (!prompt) {
            prompt = {
                id: String(++promptSequence),
                kind: "RequestPassphrase",
                lease: op.owner,
                requestId: op.id,
                target: op.target
            };
            phase = "credentials";
            pending = false;
        }
    }
    function connectionFailed(reason) {
        const op = operation;
        if (!validOperation(op) || op.action !== "connect" || !op.dispatched)
            return;
        if (reason === ConnectionFailReason.NoSecrets && securityName(op.security) === "psk" && !passphraseSent) {
            requestPassphrase(op);
            return;
        }
        finish(reason === ConnectionFailReason.NoSecrets ? "NoSecrets" : "ConnectionFailed", reason === ConnectionFailReason.NoSecrets ? qsTr("Credentials rejected; choose the network to retry.") : qsTr("Could not connect to this network."));
    }

    function respond(owner, id, value) {
        const op = operation;
        if (!validOperation(op) || !prompt || owner !== lease || prompt.lease !== owner || prompt.id !== id || prompt.requestId !== op.id || typeof value !== "string" || securityName(op.security) !== "psk")
            return;
        withdrawPrompt();
        passphraseSent = true;
        op.dispatched = true;
        pending = true;
        phase = "connecting";
        deadline.restart();
        try {
            // The argument is passed directly, never retained in controller state.
            op.network.connectWithPsk(value);
        } catch (_) {
            finish("BackendError", qsTr("Network request failed; state not confirmed."));
        }
    }

    function startScan(adapter, target, owner) {
        if (!adapter || !networking.wifiEnabled || !networking.wifiHardwareEnabled || networking.backend !== NetworkBackendType.NetworkManager || !networking.devices.values.includes(adapter.object) || !adapter.object.nmManaged) {
            scanReply = {id: requestId, owner: owner, target: target, error: qsTr("Wi-Fi is not available for scanning.")};
            return;
        }
        stopScan(false);
        scan = {
            device: adapter.object,
            target: target,
            owner: owner,
            id: requestId,
            owned: !adapter.object.scannerEnabled
        };
        scanPending = true;
        try {
            if (scan.owned)
                scan.device.scannerEnabled = true;
            scanDeadline.restart();
            Qt.callLater(refresh);
        } catch (_) {
            stopScan(true);
        }
    }

    function acknowledgeScanner() {
        if (!scanPending || !scan || !snapshot.adapters.some(adapter => adapter.path === scan.target && adapter.scanning))
            return;
        // Quickshell exposes scanner activation, not per-scan completion.
        // Keep it enabled for this lease so nearby networks remain available.
        scanPending = false;
        scanDeadline.stop();
        scanReply = {id: scan.id, owner: scan.owner, target: scan.target, error: ""};
    }

    function stopScan(failedScan) {
        const previous = scan;
        scan = null;
        scanDeadline.stop();
        scanPending = false;
        if (!previous)
            return;
        if (failedScan)
            scanReply = {id: previous.id, owner: previous.owner, target: previous.target, error: qsTr("Could not search for networks.")};
        try {
            if (previous.owned && previous.device)
                previous.device.scannerEnabled = false;
        } catch (_) {
            console.warn("harmony-panel: could not stop NetworkManager scanner");
        }
    }

    function invalidate() {
        cancel(lease);
        stopScan(false);
        failed = true;
        ready = false;
        unavailable = true;
        service = "";
        errorCode = "Unavailable";
        errorText = qsTr("Network controller unavailable.");
    }

    onObservationChanged: Qt.callLater(refresh)
    onNetworkingChanged: {
        cancel(lease);
        if (scan)
            stopScan(false);
        devices = [];
        networks = [];
        Qt.callLater(refresh);
    }
    Component.onCompleted: refresh()
    Component.onDestruction: release(lease)

    // A late native failure releases only its own object, never the current join.
    Instantiator {
        model: root.abandoned
        delegate: Connections {
            required property var modelData
            target: modelData
            function onConnectionFailed(reason) {
                root.abandoned = root.abandoned.filter(network => network !== modelData);
                Qt.callLater(root.refresh);
            }
        }
    }
    Connections {
        target: root.operation ? root.operation.network : null
        function onConnectionFailed(reason) {
            root.connectionFailed(reason);
        }
    }
    Timer {
        id: deadline
        interval: root.requestDeadlineMs
        onTriggered: {
            if (root.operation && root.operation.action === "connect" && !root.operation.dispatched)
                return;
            root.finish("Timeout", qsTr("Network request timed out; state not confirmed."));
        }
    }
    Timer {
        id: scanDeadline
        interval: root.scanActivationDeadlineMs
        onTriggered: if (root.scanPending)
            root.stopScan(true)
    }
}

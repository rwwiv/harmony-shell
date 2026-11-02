import QtQuick
import ".."
import "../components"

Item {
    id: fixture
    width: 360
    height: menuPanel.implicitHeight + 32
    property alias panel: menuPanel
    property alias backend: backend
    QtObject {
        id: backend
        property bool ready: true
        property bool unavailable: false
        property bool busy: false
        property bool pending: false
        property bool discovering: false
        property string errorText: ""
        property string errorCode: ""
        property bool passphraseSent: false
        property string requestAction: ""
        property string phase: ""
        property int replyRequestId: -1
        property var powerIntent: null
        property string powerTarget: ""
        property string powerOwner: ""
        property int powerRequestId: -1
        property var prompt: null
        property int requestId: 0
        property int leaseId: 0
        property string lease: ""
        property var calls: []
        property int cancels: 0
        property int responses: 0
        property var snapshot: ({
                adapters: [
                    {
                        path: "/adapter/one",
                        name: "wlan0",
                        powered: true,
                        connected: true,
                        state: "connected",
                        network: "/network/studio",
                        blocked: null,
                        scanning: false
                    }
                ],
                entries: [
                    {
                        path: "/network/studio",
                        adapter: "/adapter/one",
                        name: "Studio",
                        connected: true,
                        saved: true,
                        available: true,
                        known: "/known/studio",
                        security: "psk",
                        signal: 82
                    },
                    {
                        path: "/network/guest",
                        adapter: "/adapter/one",
                        name: "Guest",
                        connected: false,
                        saved: false,
                        available: true,
                        known: "",
                        security: "open",
                        signal: 60
                    },
                    {
                        path: "/known/travel",
                        adapter: "/adapter/one",
                        name: "Travel",
                        connected: false,
                        saved: true,
                        available: false,
                        known: "/known/travel",
                        security: "psk",
                        signal: 0
                    }
                ]
            })
        function acquire() {
            if (lease)
                release(lease);
            lease = "fixture:" + (++leaseId);
            return lease;
        }
        function release(owner) {
            if (owner === lease) {
                cancel(owner);
                powerIntent = null;
                lease = "";
            }
        }
        function cancel(owner) {
            if (owner === lease) {
                cancels++;
                prompt = null;
            }
        }
        function request(action, target, value, owner) {
            const supersedes = action === "connect" && requestAction === "connect" && owner === lease;
            if (owner !== lease || ((busy || pending) && !supersedes) || !ready)
                return;
            requestAction = action;
            pending = action !== "scan";
            busy = action !== "scan";
            errorText = "";
            errorCode = "";
            passphraseSent = false;
            requestId++;
            calls = calls.concat([
                {
                    action: action,
                    target: target,
                    value: value,
                    owner: owner
                }
            ]);
        }
        function ack() {
            replyRequestId = requestId;
            pending = false;
            busy = false;
            if (requestId === powerRequestId && errorText)
                powerIntent = null;
            flushPower();
        }
        function completeScan(tuple) {
            snapshot = Object.assign({}, snapshot, {
                scanCompleted: tuple || {lease: lease, requestId: requestId, target: snapshot.adapters[0].path}
            });
        }
        function requestPower(target, value, owner) {
            const adapter = snapshot.adapters.find(a => a.path === target);
            if (!ready || owner !== lease || !adapter || typeof adapter.powered !== "boolean")
                return;
            powerIntent = value;
            powerTarget = target;
            powerOwner = owner;
            flushPower();
        }
        function flushPower() {
            if (powerIntent === null || busy || pending)
                return;
            const adapter = snapshot.adapters.find(a => a.path === powerTarget);
            if (!ready || powerOwner !== lease || !adapter || typeof adapter.powered !== "boolean" || adapter.powered === powerIntent) {
                powerIntent = null;
                return;
            }
            request("power", powerTarget, powerIntent, powerOwner);
            powerRequestId = requestId;
        }
        function promptFor(id, name) {
            return {
                id: id,
                name: name,
                lease: lease,
                requestId: requestId,
                kind: "RequestPassphrase"
            };
        }
        function respond(owner, id, value) {
            if (owner === lease && prompt && prompt.id === id && value.length) {
                const length = unescape(encodeURIComponent(value)).length;
                if (length < 8 || length > 63 || value.indexOf("\u0000") >= 0) {
                    const rejected = prompt;
                    prompt = null;
                    Qt.callLater(() => {
                        errorText = "Invalid credential length or format.";
                        prompt = rejected;
                    });
                    return;
                }
                responses++;
                passphraseSent = true;
                errorText = "";
                prompt = null;
            }
        }
    }
    PopupSurface {
        anchors.fill: parent
        radius: menuPanel.popupRadius
    }
    NetworkMenu {
        id: menuPanel
        x: 16
        y: 16
        width: parent.width - 32
        controller: backend
        networkState: ({
                available: true,
                connected: true,
                kind: "ethernet",
                signal: null,
                primaryInterface: "enp1s0",
                connections: [
                    {
                        interface: "enp1s0",
                        kind: "ethernet",
                        ipv4: ["192.0.2.10/24"],
                        linkSpeedMbps: 1000,
                        primary: true,
                        primaryFamilies: [4, 6]
                    },
                    {
                        interface: "wlan0",
                        kind: "wifi",
                        ssid: "Studio",
                        ipv4: ["198.51.100.8/24"],
                        signal: 82,
                        frequencyMHz: 5180,
                        txBitrateMbps: 866.7,
                        rxBitrateMbps: 780,
                        primary: false,
                        primaryFamilies: []
                    }
                ]
            })
    }
}

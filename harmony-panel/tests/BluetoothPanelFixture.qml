import QtQuick
import ".."
import "../components"

Item {
    id: fixture
    width: 360
    height: menuPanel.implicitHeight + 32
    property alias panel: menuPanel
    property alias backend: backend
    property int handoffs: 0
    property bool cleanHandoff: false
    property var observer: ({
            available: true,
            power: "on",
            connected: true,
            devices: [
                {
                    name: "Observer headphones",
                    state: "connected",
                    status: "Connected · 74%",
                    battery: 74
                }
            ]
        })
    QtObject {
        id: backend
        property bool ready: true
        property bool unavailable: false
        property string service: ""
        property bool busy: false
        property bool pending: false
        property bool discovering: false
        property bool scanPending: false
        property string errorText: ""
        property string errorCode: ""
        property string phase: ""
        property bool codeSent: false
        property int replyRequestId: requestId
        property int promptWithdrawal: 0
        property var powerIntent: null
        property string powerTarget: ""
        property string powerOwner: ""
        property string powerError: ""
        property var prompt: null
        property int requestId: 0
        property int leaseId: 0
        property string lease: ""
        property var calls: []
        property int cancels: 0
        property int releases: 0
        property int responses: 0
        property var lastResponse: null
        property var snapshot: ({
                adapters: [
                    {
                        path: "/adapter/one",
                        name: "Bluetooth adapter",
                        powered: true,
                        powerState: "on",
                        scanning: false
                    }
                ],
                entries: [
                    {
                        path: "/device/headphones",
                        adapter: "/adapter/one",
                        name: "Studio headphones",
                        connected: true,
                        saved: true,
                        trusted: true,
                        blocked: false
                    },
                    {
                        path: "/device/keyboard",
                        adapter: "/adapter/one",
                        name: "Desk keyboard",
                        connected: false,
                        saved: true,
                        trusted: true,
                        blocked: false
                    },
                    {
                        path: "/device/nearby",
                        adapter: "/adapter/one",
                        name: "Travel keyboard",
                        connected: false,
                        saved: false,
                        trusted: false,
                        blocked: false
                    }
                ]
            })
        function acquire() {
            lease = "bluetooth-fixture:" + (++leaseId);
            return lease;
        }
        function release(owner) {
            if (owner === lease) {
                releases++;
                cancel(owner);
                lease = "";
            }
        }
        function cancel(owner) {
            if (owner !== lease)
                return;
            cancels++;
            prompt = null;
            discovering = false;
            scanPending = false;
            pending = false;
            busy = false;
        }
        function request(action, target, value, owner) {
            if (owner !== lease || busy || pending || !ready)
                return;
            errorText = "";
            errorCode = "";
            phase = action === "pair" ? "pairing" : "";
            codeSent = false;
            pending = action !== "scan";
            scanPending = action === "scan";
            busy = action !== "scan";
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
        function requestPower(target, value, owner) {
            powerIntent = value;
            powerTarget = target;
            powerOwner = owner;
            if (!busy && !pending)
                request("power", target, value, owner);
        }
        function ack() {
            scanPending = false;
            const last = calls[calls.length - 1];
            if (last && last.action === "power") {
                snapshot = Object.assign({}, snapshot, {
                    adapters: snapshot.adapters.map(item => Object.assign({}, item, {
                            powered: last.value,
                            powerState: last.value ? "on" : "off"
                        }))
                });
            }
            pending = false;
            busy = false;
            if (powerIntent !== null) {
                if (snapshot.adapters.find(item => item.path === powerTarget).powered === powerIntent)
                    powerIntent = null;
                else
                    request("power", powerTarget, powerIntent, powerOwner);
            }
        }
        function promptFor(kind, id = "pairing-one") {
            return {
                id: id,
                lease: lease,
                requestId: requestId,
                kind: kind,
                display: false,
                code: kind === "RequestConfirmation" ? "123456" : ""
            };
        }
        function respond(owner, id, value) {
            if (owner !== lease || !prompt || prompt.id !== id || prompt.requestId !== requestId)
                return;
            responses++;
            lastResponse = value;
            if (["RequestPinCode", "RequestPasskey"].includes(prompt.kind))
                codeSent = true;
            prompt = null;
        }
    }
    PopupSurface {
        anchors.fill: parent
        radius: menuPanel.popupRadius
    }
    BluetoothMenu {
        id: menuPanel
        x: 16
        y: 16
        width: parent.width - 32
        controller: backend
        animationsEnabled: false
        iconProfile: "ripple"
        bluetoothState: fixture.observer
        onActionRequested: {
            fixture.handoffs++;
            fixture.cleanHandoff = !backend.lease && !backend.prompt && !backend.discovering;
        }
    }
}

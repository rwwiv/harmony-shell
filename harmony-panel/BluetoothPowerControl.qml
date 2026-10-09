import QtQuick

// Service-free request/readback state machine. BluetoothState owns all I/O.
QtObject {
    id: root
    property var snapshot: null
    property var enabled: null
    property bool actionBusy: false
    property bool transportBusy: false
    property string errorText: ""
    property string requestedAdapter: ""
    property bool requestedEnabled: false
    property bool delivered: false
    property int confirmationTimeout: 6000
    readonly property var adapters: snapshot && snapshot.adapters ? snapshot.adapters : []
    readonly property bool canToggle: adapters.length === 1 && ["on", "off"].includes(adapters[0].state) && !actionBusy && !transportBusy
    signal powerRequested(string adapter, bool powered)
    onAdaptersChanged: observe()
    function fail(message) {
        deadline.stop();
        actionBusy = false;
        errorText = message;
        console.warn("harmony-panel Bluetooth power:", requestedAdapter, message);
    }
    function observe() {
        const states = adapters.map(adapter => adapter.state);
        if (states.includes("on"))
            enabled = true;
        else if (states.length && states.every(state => ["off", "blocked"].includes(state)))
            enabled = false;
        else if (!states.length || states.includes("unknown"))
            enabled = null;
        // Transitional state does not replace the last confirmed selection.
        if (!actionBusy)
            return;
        const adapter = adapters.find(adapter => adapter.id === requestedAdapter);
        if (!adapter) {
            fail("Adapter disappeared before power change was confirmed.");
        } else if (adapter.state === "blocked") {
            fail("Bluetooth is blocked. Unblock it in Bluetooth controls.");
        } else if (delivered && adapter.state === (requestedEnabled ? "on" : "off")) {
            deadline.stop();
            actionBusy = false;
        }
    }
    function toggle() {
        if (!canToggle)
            return;
        requestedAdapter = adapters[0].id;
        requestedEnabled = adapters[0].state !== "on";
        delivered = false;
        errorText = "";
        actionBusy = true;
        deadline.restart();
        powerRequested(requestedAdapter, requestedEnabled);
    }
    function requestFinished(error) {
        if (!actionBusy)
            return;
        if (error) {
            fail(error);
            return;
        }
        delivered = true;
        observe();
    }
    property Timer deadline: Timer {
        interval: root.confirmationTimeout
        onTriggered: root.fail("Power change was not confirmed. Check Bluetooth details before retrying.")
    }
}

import QtQuick
import ".."
import "TailscaleFixture.js" as Tailscale
import "../Vpn.js" as Vpn

Item {
    id: root
    property var snapshot: Tailscale.snapshot()
    property bool available: true
    property bool actionBusy: false
    property string actionError: ""
    property string errorText: ""
    property var calls: []
    property var shownValues: ({})
    property string statusCode: ""
    property var inFlight: null
    property bool disconnecting: false
    readonly property string statusWord: pending("enabled") ? (shownValue("enabled") ? "Connecting…" : "Disconnecting…") : Vpn.statusWord(available ? snapshot : null, statusCode)
    onSnapshotChanged: shownValues = ({})
    onActionErrorChanged: if (actionError) shownValues = ({})
    readonly property alias exitSelection: selection
    VpnExitSelection {
        id: selection
        snapshot: root.snapshot
        available: root.available
        busy: root.actionBusy
        blocked: root.disconnecting
        shownRouting: !root.available ? null : !!root.shownValue("exit-node")
        onRequested: (address, identity) => root.request("exit-node", address)
    }
    function request(action, value) {
        calls = calls.concat([[action, value]]);
        shownValues = Object.assign({}, shownValues, {[action]: value});
    }
    function pending(action) { return Object.prototype.hasOwnProperty.call(shownValues, action); }
    function shownValue(action) { return action !== "switch" && pending(action) ? shownValues[action] : Vpn.confirmedValue(snapshot, action); }
    function toggle() {
        request("enabled", !shownValue("enabled"));
    }
}

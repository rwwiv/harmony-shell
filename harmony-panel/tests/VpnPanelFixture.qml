import QtQuick
import ".."
import "TailscaleFixture.js" as Tailscale

Item {
    id: root
    property var snapshot: Tailscale.snapshot()
    property bool available: true
    property bool actionBusy: false
    property string actionError: ""
    property string errorText: ""
    property var calls: []
    readonly property alias exitSelection: selection
    VpnExitSelection {
        id: selection
        snapshot: root.snapshot
        available: root.available
        busy: root.actionBusy
        onRequested: (address, identity) => root.request("exit-node", address)
    }
    function request(action, value) {
        calls = calls.concat([[action, value]]);
    }
    function toggle() {
        request("enabled", snapshot.tailscale !== "connected");
    }
}

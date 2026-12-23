import QtQuick

QtObject {
    required property var controller
    required property string lease
    required property string adapterPath
    required property var adapters
    required property var entries
    required property bool flatBluetooth
    required property var observedPower
    required property bool backendActionable
    required property var credentialEntry
    required property bool powerReady
    required property var shownPower
    required property bool searchObserved

    readonly property bool actionable: backendActionable && !credentialEntry
    property bool cancelRequested: false
    property string operationTarget: ""
    property string operationAction: ""
    property int operationRequestId: -1
    property var retainedEntry: null
    property bool ownSearch: false
    property bool showAvailable: false
    property bool entryScanRequested: false
    readonly property bool scanReady: actionable && !!adapterPath && observedPower === true
    signal preparing(string target, bool credentialRetry)

    onSearchObservedChanged: if (!searchObserved && controller && !controller.scanPending)
        ownSearch = false
    onScanReadyChanged: if (scanReady && entryScanRequested)
        Qt.callLater(flushDiscovery)

    function queueDiscovery(active) {
        entryScanRequested = active;
        if (active && scanReady)
            Qt.callLater(flushDiscovery);
    }
    function flushDiscovery() {
        if (!entryScanRequested || !scanReady)
            return;
        entryScanRequested = false;
        // A scan would replace the controller's pairing error and its row.
        if (operationAction === "pair" && controller.requestId === operationRequestId && controller.errorText)
            return;
        // The observed scan may belong to the previous popup or another
        // BlueZ client. Acquire a reference for this opening either way.
        request("scan", adapterPath, null, false, true);
    }

    function request(action, target, value, credentialRetry = false, entryScan = false) {
        const ownedRetry = credentialRetry && backendActionable && credentialEntry && credentialEntry.path === target && credentialEntry.adapter === adapterPath && action === "pair";
        if (!actionable && !ownedRetry)
            return;
        const entry = entries.find(item => item.path === target);
        if (!entry && !ownedRetry && !adapters.some(item => item.path === target))
            return;
        if (flatBluetooth && action === "scan" && (observedPower !== true || target !== adapterPath
                || controller.scanPending || (!entryScan && (searchObserved || controller.discovering))))
            return;
        preparing(target, credentialRetry);
        cancelRequested = false;
        retainedEntry = entry || (ownedRetry ? credentialEntry : null);
        operationTarget = target;
        operationAction = action;
        controller.request(action, target, value, lease);
        operationRequestId = controller.requestId;
        if (flatBluetooth && action === "scan")
            ownSearch = !searchObserved;
        // BlueZ pairing releases our discovery reference. Resume once the
        // pairing write finishes, unless this popup has closed.
        if (flatBluetooth && action === "pair")
            queueDiscovery(true);
    }
    function togglePower() {
        if (powerReady)
            controller.requestPower(adapterPath, !shownPower, lease);
    }
}

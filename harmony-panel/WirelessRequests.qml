import QtQuick

QtObject {
    required property var controller
    required property string lease
    required property string adapterPath
    required property var adapters
    required property var entries
    required property var partialEntries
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
    property bool navigationScanRequested: false
    signal preparing(string target, bool credentialRetry)

    onSearchObservedChanged: if (!searchObserved && controller && !controller.scanPending)
        ownSearch = false
    onActionableChanged: if (actionable && navigationScanRequested)
        Qt.callLater(flushDiscovery)

    function navigationChanged() {
        navigationScanRequested = showAvailable;
        if (navigationScanRequested)
            flushDiscovery();
    }
    function flushDiscovery() {
        if (!navigationScanRequested || !showAvailable || !actionable || observedPower !== true)
            return;
        navigationScanRequested = false;
        request("scan", adapterPath, null);
    }

    function request(action, target, value, credentialRetry = false) {
        const heldConnect = flatBluetooth && showAvailable && action === "connect" && partialEntries.some(item => item.path === target);
        const ownedRetry = credentialRetry && backendActionable && credentialEntry && credentialEntry.path === target && credentialEntry.adapter === adapterPath && action === "pair";
        if (!actionable && !ownedRetry)
            return;
        const entry = entries.find(item => item.path === target);
        if (!entry && !heldConnect && !ownedRetry && !adapters.some(item => item.path === target))
            return;
        preparing(target, credentialRetry);
        cancelRequested = false;
        retainedEntry = entry || (ownedRetry ? credentialEntry : null);
        operationTarget = target;
        operationAction = action;
        controller.request(action, target, value, lease);
        operationRequestId = controller.requestId;
        if (flatBluetooth && showAvailable && action === "scan")
            ownSearch = !searchObserved;
    }
    function togglePower() {
        if (powerReady)
            controller.requestPower(adapterPath, !shownPower, lease);
    }
}

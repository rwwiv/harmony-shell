import QtQuick

// Only shell presentation facts cross the process boundary, never notifications.
QtObject {
    id: root
    property var hosts: []
    // A restarted service must not expose cards over an in-flight capture.
    // Only fresh shell context can confirm that capture is inactive.
    property bool captureActive: true
    property bool screenshotActive: false
    property bool exclusiveActive: false
    property bool historyOpen: false
    property int historyOpening: -1
    property bool historyMapped: false
    property int leaseMs: 6000
    property string token: ""
    property int serial: -1
    property string lastToken: ""
    property int lastSerial: -1
    property var retiredTokens: []
    property var lease: Timer {
        interval: root.leaseMs
        onTriggered: root.clear()
    }

    function clear() {
        hosts = [];
        // Popup ownership expires, but an active capture hold fails closed.
        exclusiveActive = false;
        historyOpen = false;
        historyOpening = -1;
        historyMapped = false;
        screenshotActive = false;
        token = "";
        serial = -1;
    }
    function update(text, epoch, historyRevision) {
        if (text.length > 16384)
            return false;
        let value;
        try {
            value = JSON.parse(text);
        } catch (error) {
            return false;
        }
        if (!value || value.epoch !== epoch || typeof value.token !== "string" || !value.token.length || value.token.length > 128 || !Number.isInteger(value.serial) || value.serial < 0 || value.serial > 2147483647 || !Array.isArray(value.hosts) || value.hosts.length > 64)
            return false;
        if (["captureActive", "exclusiveActive"].some(key => typeof value[key] !== "boolean"))
            return false;
        if (["historyOpen", "historyMapped"].some(key => value[key] !== undefined && typeof value[key] !== "boolean"))
            return false;
        if (value.screenshotActive !== undefined && typeof value.screenshotActive !== "boolean")
            return false;
        if (value.hosts.some(host => !host || typeof host.screenName !== "string" || host.screenName.length > 256 || typeof host.popupVisible !== "boolean" || !Number.isFinite(host.reservedHeight) || host.reservedHeight < 0 || host.reservedHeight > 1000 || !Number.isFinite(host.edgeOffset) || host.edgeOffset < 0 || host.edgeOffset > 1000))
            return false;
        if (retiredTokens.includes(value.token) || value.token === lastToken && value.serial < lastSerial)
            return false;
        if (lastToken && value.token !== lastToken)
            retiredTokens = retiredTokens.concat([lastToken]).slice(-16);
        lastToken = value.token;
        lastSerial = value.serial;
        // A quick reopen can coalesce away the intervening closed context.
        const opening = Number.isInteger(value.historyOpening) ? value.historyOpening : -1;
        if (token !== value.token || opening !== historyOpening) {
            historyOpen = false;
            historyMapped = false;
        }
        historyOpening = opening;
        token = value.token;
        serial = value.serial;
        hosts = value.hosts;
        screenshotActive = value.screenshotActive === true;
        captureActive = value.captureActive;
        exclusiveActive = value.exclusiveActive;
        historyOpen = value.historyOpen === true && !exclusiveActive && !captureActive;
        // A newer arrival can win the race between frame swap and IPC.
        // Once mapped, the open list already observes subsequent arrivals.
        historyMapped = historyOpen && (historyMapped || value.historyMapped === true
            && Number.isInteger(value.historyMappedRevision) && value.historyMappedRevision === historyRevision);
        lease.restart();
        return true;
    }
}

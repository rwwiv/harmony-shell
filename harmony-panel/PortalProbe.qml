import QtQuick
import Quickshell
import Quickshell.Io
import "PortalProbe.js" as Probe

Scope {
    id: root
    property var network: null
    property var settings: null
    property var helper: process
    property string helperPath: Quickshell.shellPath("captive_probe.py")
    property int retryMs: 15000
    property int reopenMs: 10000
    property int termMs: 7000
    property int killMs: 1000
    readonly property bool enabled: settings?.snapshot?.network?.captivePortalCheck === true
    readonly property var snapshot: network?.snapshot || null
    readonly property string state: !enabled ? "off" : status
    property string networkInterface: ""
    property int association: 0
    property string status: "idle"
    property string identity: ""
    property var associations: Object.create(null)
    property int selectedAssociation: -1
    property double retryAt: 0
    property bool attempted: false
    property bool retried: false
    property bool retryWanted: false
    property bool flight: false
    property bool cancelled: false
    property bool terminated: false
    property int flightAssociation: -1
    property string flightInterface: ""
    property var reply: null
    property double lastMs: 0
    property bool helperChecked: false
    property bool helperPresent: false
    property var launcher: url => Qt.openUrlExternally(url)
    property var vpnState: null
    property var noticeHelper: noticeProcess
    property string noticeHelperPath: Quickshell.shellPath("portal_notice.py")
    property string noticeIconDirectory: Quickshell.shellPath("assets/icons")
    property string noticeLockPath: Quickshell.env("XDG_RUNTIME_DIR") + "/harmony-portal-notice.lock"
    property int postedMs: 5000
    property int acquiringMs: 6000
    property var followUpMs: [20000, 60000, 180000]
    readonly property bool exitNodeActive: !!vpnState && vpnState.available && !!vpnState.snapshot?.exitNode && ["connected", "connecting"].includes(vpnState.snapshot.tailscale)
    property var notified: ({})
    property bool noticeActive: false
    property bool noticeStopping: false
    property bool noticeReady: false
    property bool noticeCloseLogged: false
    property int noticeAssociation: -1
    property int noticeId: 0
    property bool noticeExitNode: false
    property string noticeName: ""
    property int followAssociation: -1
    property int followIndex: 0
    property double followStartedAt: 0
    property bool followWanted: false

    onStateChanged: Qt.callLater(syncNotice)
    onAssociationsChanged: Qt.callLater(syncNotice)
    onSelectedAssociationChanged: Qt.callLater(syncNotice)
    onExitNodeActiveChanged: Qt.callLater(syncNotice)

    function associationRecord(id) {
        return Object.values(associations).find(record => record.id === id) || null;
    }
    function associationStatus(id) {
        return id === selectedAssociation ? state : associationRecord(id)?.status;
    }
    function openSignIn(id = selectedAssociation) {
        if (!enabled || associationStatus(id) !== "portal")
            return false;
        const started = launcher("http://ping.archlinux.org/nm-check.txt");
        if (!started)
            console.warn("harmony-panel portal: browser launch failed");
        else {
            followAssociation = id;
            followIndex = 0;
            followStartedAt = Date.now();
            followWanted = false;
            scheduleFollowUp();
        }
        return started;
    }

    function scheduleFollowUp() {
        followUp.stop();
        if (followIndex < followUpMs.length && followAssociation >= 0) {
            followUp.interval = Math.max(1, followStartedAt + followUpMs[followIndex] - Date.now());
            followUp.start();
        }
    }
    function stopFollowUps() {
        followAssociation = -1;
        followWanted = false;
        followUp.stop();
    }
    function noticeLog(event, reason = "") {
        console.info("harmony-panel portal-notice: " + noticeAssociation + " " + event + (reason === "" ? "" : " " + reason));
    }
    function stopNotice() {
        if (!noticeActive || noticeStopping)
            return;
        noticeStopping = true;
        acquisitionDeadline.stop();
        postedDeadline.stop();
        noticeHelper.signal(15);
        noticeKill.restart();
    }
    function writeNotice() {
        if (!noticeActive || noticeStopping || !noticeReady)
            return;
        noticeExitNode = exitNodeActive;
        const body = noticeName + (noticeExitNode ? "\nTurn off Tailscale's exit node to sign in." : "");
        const heavy = settings?.snapshot?.appearance?.heavy === true;
        postedDeadline.restart();
        noticeHelper.write(JSON.stringify({
            summary: "Wi-Fi needs sign-in",
            body: body,
            icon: noticeIconDirectory + (heavy ? "/notice-wifi-heavy.svg" : "/notice-wifi.svg"),
            action: !noticeExitNode,
            replaces: noticeId
        }) + "\n");
    }
    function syncNotice() {
        if (!enabled || !associationRecord(followAssociation) || associationStatus(followAssociation) === "online")
            stopFollowUps();
        if (noticeActive) {
            if (!enabled || !associationRecord(noticeAssociation) || associationStatus(noticeAssociation) === "online" || state === "portal" && selectedAssociation !== noticeAssociation && !notified[selectedAssociation])
                stopNotice();
            else if (!noticeStopping && noticeId && noticeExitNode !== exitNodeActive)
                writeNotice();
            return;
        }
        const record = associationRecord(selectedAssociation);
        if (!enabled || state !== "portal" || !record || notified[selectedAssociation] || noticeHelper.running || noticeKill.running)
            return;
        notified[selectedAssociation] = true;
        noticeAssociation = selectedAssociation;
        noticeName = record.name;
        noticeId = 0;
        noticeStopping = false;
        noticeReady = false;
        noticeCloseLogged = false;
        noticeActive = true;
        noticeHelper.command = ["python3", "-B", noticeHelperPath, "--lock", noticeLockPath];
        acquisitionDeadline.restart();
        noticeHelper.running = true;
    }
    function receiveNotice(line) {
        if (!noticeActive)
            return;
        let value;
        try {
            value = JSON.parse(line);
            if (!value || typeof value !== "object")
                throw new Error("invalid reply");
        } catch (_) {
            console.warn("harmony-panel portal-notice: invalid helper reply");
            stopNotice();
            return;
        }
        if (value.event === "ready") {
            // Readiness may arrive before the deferred association/key update.
            syncNotice();
            if (!noticeStopping && !noticeReady) {
                acquisitionDeadline.stop();
                noticeReady = true;
                writeNotice();
            }
        } else if (value.event === "posted" && noticeReady && Number.isInteger(value.id) && value.id > 0 && value.id <= 4294967295) {
            noticeId = value.id;
            postedDeadline.stop();
            noticeLog("posted");
            if (!noticeStopping && noticeExitNode !== exitNodeActive)
                writeNotice();
        } else if (value.event === "action" && value.key === "default") {
            if (!noticeStopping && !exitNodeActive) {
                noticeLog("action");
                openSignIn(noticeAssociation);
            }
        } else if (value.event === "closed" && Number.isInteger(value.reason) && value.reason >= 1 && value.reason <= 4) {
            noticeLog(value.reason === 2 ? "dismissed" : "closed", value.reason);
            noticeCloseLogged = value.reason !== 2;
            noticeId = 0;
            stopNotice();
        } else {
            console.warn("harmony-panel portal-notice: invalid helper reply");
            stopNotice();
        }
    }
    function noticeFinished() {
        if (!noticeActive)
            return;
        if (!noticeStopping)
            console.warn("harmony-panel portal-notice: helper exited before close");
        if (!noticeCloseLogged)
            noticeLog("closed", "helper-exit");
        acquisitionDeadline.stop();
        postedDeadline.stop();
        noticeKill.stop();
        noticeActive = false;
        noticeName = "";
        noticeId = 0;
        Qt.callLater(syncNotice);
    }

    onEnabledChanged: refresh()
    onSnapshotChanged: refresh()
    Component.onCompleted: refresh()

    function cancel() {
        if (!flight || cancelled)
            return;
        cancelled = true;
        attempted = false;
        if (status === "probing")
            status = "idle";
        watchdog.stop();
        helper.signal(15);
        killDeadline.restart();
    }

    function refresh() {
        // A failed monitor read cannot prove that the association ended.
        if (snapshot?.available === true) {
            const inventory = Probe.associationRecords(snapshot);
            const known = Object.create(null);
            for (const item of inventory) {
                const previous = associations[item.interface];
                known[item.interface] = previous && previous.name === item.name ? previous : {
                    name: item.name,
                    id: ++association,
                    attempted: false,
                    retried: false,
                    retryWanted: false,
                    retryAt: 0,
                    status: "idle",
                    lastMs: 0
                };
            }
            const record = Probe.candidate(snapshot, true) || inventory.find(item => item.interface === networkInterface) || inventory[0];
            const selected = record ? known[record.interface] : null;
            const key = selected ? JSON.stringify([record.interface, selected.id]) : "";
            if (key !== identity) {
                cancel();
                retry.stop();
                const old = known[networkInterface];
                if (old && old.id === selectedAssociation) {
                    old.attempted = attempted;
                    old.retried = retried;
                    old.retryWanted = retryWanted;
                    old.retryAt = retryAt;
                    old.status = status;
                    old.lastMs = lastMs;
                }
                identity = key;
                networkInterface = record ? record.interface : "";
                selectedAssociation = selected ? selected.id : -1;
                attempted = selected ? selected.attempted : false;
                retried = selected ? selected.retried : false;
                retryWanted = selected ? selected.retryWanted : false;
                retryAt = selected ? selected.retryAt : 0;
                status = selected ? selected.status : "idle";
                lastMs = selected ? selected.lastMs : 0;
                if (retryAt && !retried) {
                    if (retryAt <= Date.now()) {
                        retried = true;
                        retryWanted = true;
                    } else {
                        retry.interval = Math.max(1, retryAt - Date.now());
                        retry.restart();
                    }
                }
            }
            associations = known;
        }
        const eligible = Probe.candidate(snapshot, enabled);
        if (!eligible) {
            cancel();
            if (!enabled) {
                retry.stop();
                attempted = false;
                retried = false;
                retryWanted = false;
                retryAt = 0;
                status = "idle";
                for (const key of Object.keys(associations)) {
                    const entry = associations[key];
                    entry.attempted = false;
                    entry.retried = false;
                    entry.retryWanted = false;
                    entry.retryAt = 0;
                    entry.status = "idle";
                }
            }
            return;
        }
        if (!attempted || retryWanted || followWanted && followAssociation === selectedAssociation)
            start();
    }

    function opened() {
        if (status === "portal" && Probe.reopenDue(lastMs, Date.now(), reopenMs))
            start();
    }

    function start() {
        const record = Probe.candidate(snapshot, enabled);
        if (!record || record.interface !== networkInterface || flight || helper.running || (helper === process && !helperChecked))
            return;
        attempted = true;
        retryWanted = false;
        followWanted = false;
        lastMs = Date.now();
        flightAssociation = selectedAssociation;
        flightInterface = record.interface;
        if (helper === process && !helperPresent) {
            accept({
                result: "unknown",
                code: "helper-missing",
                elapsedMs: 0
            });
            return;
        }
        flight = true;
        cancelled = false;
        terminated = false;
        reply = null;
        if (status !== "portal")
            status = "probing";
        helper.command = ["python3", "-B", helperPath, "--interface", record.interface];
        helper.running = true;
        watchdog.restart();
    }

    function receive(line) {
        if (flight && !cancelled && !terminated)
            reply = reply === null ? Probe.classify(line) : Probe.classify("");
    }

    function accept(value) {
        status = value.result;
        const message = "harmony-panel portal: probe " + flightAssociation + " " + flightInterface + " " + value.result + " " + value.code + " " + value.elapsedMs + "ms";
        if (["bind-refused", "resolver-absent", "helper-missing"].includes(value.code))
            console.error(message);
        else if (value.result === "unknown")
            console.warn(message);
        else
            console.info(message);
        if (value.result === "unknown" && !retried) {
            retryAt = Date.now() + retryMs;
            retry.interval = retryMs;
            retry.restart();
        }
    }

    function finished() {
        if (!flight)
            return;
        watchdog.stop();
        killDeadline.stop();
        const eligible = Probe.candidate(snapshot, enabled);
        const current = !cancelled && flightAssociation === selectedAssociation && eligible && eligible.interface === flightInterface;
        flight = false;
        if (current)
            accept(terminated ? {
                result: "unknown",
                code: "killed",
                elapsedMs: termMs
            } : reply || Probe.classify(""));
        Qt.callLater(refresh);
    }

    FileView {
        path: root.helperPath
        printErrors: false
        onLoaded: {
            root.helperPresent = true;
            root.helperChecked = true;
            root.refresh();
        }
        onLoadFailed: {
            root.helperPresent = false;
            root.helperChecked = true;
            root.refresh();
        }
    }
    Process {
        id: process
        stdout: SplitParser {
            onRead: line => root.receive(line)
        }
        stderr: SplitParser {
            onRead: line => {
                // Only forward the closed, sanitized protocol, never interpreter output.
                try {
                    const value = JSON.parse(line);
                    const parsed = Probe.classify(JSON.stringify({
                        result: "unknown",
                        code: value.code,
                        elapsedMs: 0
                    }));
                    console.warn("harmony-panel portal:", JSON.stringify({
                        level: "warning",
                        operation: ["input", "interface", "resolve", "bind", "connect", "read"].includes(value.operation) ? value.operation : "probe",
                        error: "probe failed",
                        code: parsed.code
                    }));
                } catch (_) {
                    console.warn("harmony-panel portal: invalid helper diagnostic");
                }
            }
        }
    }
    Connections {
        target: root.helper
        function onRunningChanged() {
            if (!root.helper.running)
                Qt.callLater(() => {
                    if (!root.helper.running)
                        root.finished();
                });
        }
        function onExited(exitCode, exitStatus) {
            root.finished();
        }
    }
    Timer {
        id: followUp
        onTriggered: {
            root.followIndex++;
            if (root.enabled && root.followAssociation === root.selectedAssociation && Probe.candidate(root.snapshot, root.enabled)) {
                root.followWanted = true;
                root.refresh();
            }
            root.scheduleFollowUp();
        }
    }
    Process {
        id: noticeProcess
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => root.receiveNotice(line)
        }
        stderr: SplitParser {
            onRead: line => {
                try {
                    const value = JSON.parse(line);
                    if (["connect", "notify", "close", "input"].includes(value.operation) && ["bus-unavailable", "notify-timeout", "notify-failed", "close-failed", "bad-input"].includes(value.code))
                        console.warn("harmony-panel portal-notice:", JSON.stringify({
                            level: "warning",
                            operation: value.operation,
                            error: "notice failed",
                            code: value.code
                        }));
                    else
                        console.warn("harmony-panel portal-notice: invalid helper diagnostic");
                } catch (_) {
                    console.warn("harmony-panel portal-notice: invalid helper diagnostic");
                }
            }
        }
    }
    Connections {
        target: root.noticeHelper
        function onRunningChanged() {
            if (!root.noticeHelper.running)
                Qt.callLater(() => {
                    if (!root.noticeHelper.running)
                        root.noticeFinished();
                });
        }
        function onExited(exitCode, exitStatus) {
            root.noticeFinished();
        }
    }
    Timer {
        id: acquisitionDeadline
        interval: root.acquiringMs
        onTriggered: {
            console.warn("harmony-panel portal-notice: acquisition deadline");
            root.stopNotice();
        }
    }
    Timer {
        id: postedDeadline
        interval: root.postedMs
        onTriggered: {
            console.warn("harmony-panel portal-notice: posted deadline");
            root.stopNotice();
        }
    }
    Timer {
        id: noticeKill
        interval: root.killMs
        onTriggered: {
            if (root.noticeHelper.running)
                root.noticeHelper.signal(9);
        }
    }
    Timer {
        id: retry
        interval: root.retryMs
        onTriggered: {
            root.retried = true;
            root.retryAt = 0;
            root.retryWanted = true;
            root.refresh();
        }
    }
    Timer {
        id: watchdog
        interval: root.termMs
        onTriggered: {
            root.terminated = true;
            root.helper.signal(15);
            killDeadline.restart();
        }
    }
    Timer {
        id: killDeadline
        interval: root.killMs
        onTriggered: {
            if (root.flight)
                root.helper.signal(9);
        }
    }
}

pragma ComponentBehavior: Bound
import QtQuick
import QtQml.Models

QtObject {
    id: root

    required property var backend
    required property var users
    required property var sessionModel
    property bool allowOtherUsers: false

    signal stateWillChange(bool animated)

    property int revision: 0
    property string phase: "prompt"
    property string account: ""
    property string manualUsername: ""
    property string session: ""
    property var accounts: []
    property var sessions: []
    property string feedback: ""

    readonly property string requestKey: String(revision)
    readonly property bool isGreeter: true
    readonly property bool pending: phase === "pending"
    readonly property bool startup: phase === "starting"
    readonly property bool available: sessions.length > 0 && phase !== "timed-out"
    readonly property bool showCredential: available && !startup
    readonly property bool usernameEntry: account === "" && manualUsername === ""
    readonly property bool echoResponse: usernameEntry
    readonly property bool otherAccountAvailable: available && !pending && !startup
        && ((allowOtherUsers && account !== "") || manualUsername !== "")
    readonly property string prompt: usernameEntry ? "Username" : "Password"
    readonly property string message: feedback || (sessions.length === 0 ? "No login sessions are available." : "")
    readonly property bool error: message !== ""
    readonly property bool missingArt: false
    readonly property bool capsLock: false
    readonly property bool methodInstructionWaiting: false
    readonly property bool compactMethodInstruction: false
    readonly property bool layoutAvailable: false
    readonly property var layouts: []
    readonly property string layout: ""
    readonly property string layoutLabel: ""
    readonly property bool powerAvailable: available && !pending && !startup
        && (restartAvailable || shutdownAvailable || suspendAvailable)
    readonly property bool restartAvailable: backend.canReboot
    readonly property bool shutdownAvailable: backend.canPowerOff
    readonly property bool suspendAvailable: backend.canSuspend
    readonly property bool powerPending: false
    readonly property string powerStatus: ""
    readonly property string powerFailure: ""
    readonly property string powerActionFailure: ""

    property Instantiator accountRows: Instantiator {
        model: root.users
        delegate: QtObject {
            required property string name
            required property string realName
        }
        onObjectAdded: Qt.callLater(root.refreshAccounts)
        onObjectRemoved: Qt.callLater(root.refreshAccounts)
    }

    property Instantiator sessionRows: Instantiator {
        model: root.sessionModel
        delegate: QtObject {
            required property int index
            required property string name
        }
        onObjectAdded: Qt.callLater(root.refreshSessions)
        onObjectRemoved: Qt.callLater(root.refreshSessions)
    }

    property Connections backendSignals: Connections {
        target: root.backend
        function onLoginFailed() {
            if (!root.pending && root.phase !== "timed-out")
                return;
            root.deadline.stop();
            root.stateWillChange(true);
            root.revision++;
            root.phase = "prompt";
            root.feedback = "Authentication failed. Try again.";
            console.info("harmony-sddm operation=login result=rejected");
        }
        function onLoginSucceeded() {
            if (!root.pending && root.phase !== "timed-out")
                return;
            root.deadline.stop();
            root.stateWillChange(true);
            root.revision++;
            root.phase = "starting";
            root.feedback = "";
        }
    }

    property Timer deadline: Timer {
        interval: 30000
        onTriggered: {
            // The theme cannot cancel an SDDM login. Wait for a real reply
            // rather than admitting another request after a local timeout.
            root.stateWillChange(false);
            root.revision++;
            root.phase = "timed-out";
            root.feedback = "Still waiting for the login service.";
            console.warn("harmony-sddm operation=login result=timeout");
        }
    }

    Component.onCompleted: {
        refreshAccounts();
        refreshSessions();
        if (accounts.length > 0)
            account = accounts.some(option => option.value === users.lastUser) ? users.lastUser : accounts[0].value;
    }

    function refreshAccounts() {
        const options = [];
        for (let i = 0; i < accountRows.count; ++i) {
            const entry = accountRows.objectAt(i);
            if (entry && entry.name)
                options.push({ label: entry.realName || entry.name, value: entry.name, detail: entry.realName ? entry.name : "" });
        }
        accounts = options;
        if (account !== "" && !accounts.some(option => option.value === account))
            resetAccount("");
    }

    function refreshSessions() {
        const options = [];
        for (let i = 0; i < sessionRows.count; ++i) {
            const entry = sessionRows.objectAt(i);
            if (entry && entry.name)
                options.push({ label: entry.name, value: String(entry.index) });
        }
        sessions = options;
        if (!sessions.some(option => option.value === session))
            session = sessions.some(option => option.value === String(sessionModel.lastIndex))
                ? String(sessionModel.lastIndex) : sessions[0]?.value ?? "";
    }

    function resetAccount(value) {
        stateWillChange(true);
        revision++;
        account = value;
        manualUsername = "";
        if (phase === "prompt")
            feedback = "";
    }

    function chooseAccount(value) {
        if (phase === "prompt" && value !== account && accounts.some(option => option.value === value))
            resetAccount(value);
    }

    function chooseOtherAccount() {
        if (otherAccountAvailable)
            resetAccount("");
    }

    function chooseSession(value) {
        if (phase === "prompt" && sessions.some(option => option.value === value))
            session = value;
    }

    function submit(response) {
        if (!available || phase !== "prompt" || typeof response !== "string")
            return;
        if (usernameEntry) {
            stateWillChange(true);
            revision++;
            if (!response.length || response.length > 256 || response.trim() !== response || /[\x00-\x1f\x7f]/.test(response)) {
                feedback = "Enter a valid username.";
                return;
            }
            manualUsername = response;
            feedback = "";
            return;
        }
        const index = Number(session);
        if (session === "" || !Number.isInteger(index) || index < 0 || index >= sessionModel.count) {
            revision++;
            feedback = "Select a login session.";
            console.warn("harmony-sddm operation=login result=invalid-session");
            return;
        }
        stateWillChange(true);
        phase = "pending";
        feedback = "";
        deadline.restart();
        try {
            backend.login(account || manualUsername, response, index);
        } catch (error) {
            deadline.stop();
            revision++;
            phase = "prompt";
            feedback = "Could not contact the login service.";
            console.warn("harmony-sddm operation=login result=dispatch-failed");
        } finally {
            response = "";
        }
    }

    function requestPower(action) {
        if (!powerAvailable)
            return false;
        if (action === "restart" && restartAvailable)
            backend.reboot();
        else if (action === "shutdown" && shutdownAvailable)
            backend.powerOff();
        else if (action === "suspend" && suspendAvailable)
            backend.suspend();
        else
            return false;
        return true;
    }
}

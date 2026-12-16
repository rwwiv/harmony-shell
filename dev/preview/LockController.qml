import QtQuick

// UI specimen only. No PAM, lock protocol, D-Bus or subprocesses.
QtObject {
    id: root

    readonly property string account: ""
    readonly property var accounts: []
    readonly property bool available: scenario !== "unavailable"
    readonly property bool capsLock: false
    readonly property bool echoResponse: false
    readonly property bool error: ["retry", "unavailable"].includes(scenario)
    readonly property bool isGreeter: false
    readonly property string layout: ""
    readonly property bool layoutAvailable: false
    readonly property string layoutLabel: ""
    readonly property var layouts: []
    readonly property string fingerprintHint: readerActive ? "Touch the fingerprint reader." : ""
    readonly property bool fingerprintHintError: false
    readonly property string message: scenario === "retry" ? "Authentication failed. Try again." : scenario === "unavailable" ? "Password authentication failed to run. The session remains locked." : ""
    readonly property bool methodInstructionWaiting: false
    readonly property bool missingArt: false
    readonly property bool passwordAvailable: false
    readonly property bool pending: scenario === "pending"
    readonly property bool powerAvailable: false
    readonly property string powerFailure: ""
    readonly property bool powerPending: false
    readonly property string powerStatus: ""
    readonly property string prompt: "Password"
    property bool readerActive: true
    readonly property string requestKey: String(revision)
    readonly property bool restartAvailable: false
    readonly property bool retryAvailable: scenario === "unavailable"
    property int revision: 0
    property string scenario: "fingerprint"
    readonly property string session: ""
    readonly property var sessions: []
    readonly property bool showCredential: available
    readonly property bool shutdownAvailable: false
    readonly property bool startup: false
    readonly property bool submitReady: available && scenario !== "preparing" && !pending
    readonly property bool suspendAvailable: false

    signal stateWillChange(bool animated)

    function retryPassword() {
        selectScenario("password");
    }
    function selectScenario(value) {
        if (scenario === value)
            return;
        stateWillChange(value !== "unavailable" && scenario !== "unavailable" && value !== "preparing" && scenario !== "preparing");
        if (!(scenario === "preparing" && (value === "password" || value === "fingerprint")))
            revision++;
        readerActive = value === "fingerprint" || value === "retry";
        scenario = value;
    }
    function submit(response) {
        if (!submitReady)
            return;
        // Never store the dummy response or pretend it authenticated.
        stateWillChange(true);
        scenario = "pending";
    }
}

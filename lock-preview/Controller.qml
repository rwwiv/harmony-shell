import QtQuick

// UI specimen only. No PAM, lock protocol, D-Bus or subprocesses.
QtObject {
    id: root

    readonly property string account: ""
    readonly property var accounts: []
    readonly property bool available: scenario !== "unavailable"
    readonly property bool capsLock: false
    readonly property bool echoResponse: false
    readonly property bool error: ["retry", "fingerprint-exhausted", "unavailable"].includes(scenario)
    readonly property bool isGreeter: false
    readonly property string layout: ""
    readonly property bool layoutAvailable: false
    readonly property string layoutLabel: ""
    readonly property var layouts: []
    readonly property string message: scenario === "fingerprint" ? "Touch the fingerprint reader." : scenario === "retry" ? "Authentication failed. Try again." : scenario === "fingerprint-exhausted" ? "Fingerprint did not authenticate. Use your password." : scenario === "unavailable" ? "Password authentication failed to run. The session remains locked." : ""
    readonly property bool methodInstructionWaiting: scenario === "fingerprint"
    readonly property bool missingArt: false
    readonly property bool passwordAvailable: scenario === "fingerprint"
    readonly property bool pending: scenario === "pending"
    readonly property bool powerAvailable: false
    readonly property string powerFailure: ""
    readonly property bool powerPending: false
    readonly property string powerStatus: ""
    readonly property string prompt: "Password"
    readonly property string requestKey: String(revision)
    readonly property bool restartAvailable: false
    readonly property bool retryAvailable: scenario === "unavailable"
    property int revision: 0
    property string scenario: "fingerprint"
    readonly property string session: ""
    readonly property var sessions: []
    readonly property bool showCredential: available && scenario !== "fingerprint"
    readonly property bool shutdownAvailable: false
    readonly property bool startup: false
    readonly property bool suspendAvailable: false

    signal stateWillChange(bool animated)

    function retryPassword() {
        selectScenario("password");
    }
    function selectScenario(value) {
        if (scenario === value)
            return;
        stateWillChange(value !== "unavailable" && scenario !== "unavailable");
        revision++;
        scenario = value;
    }
    function submit(response) {
        // Never store the dummy response or pretend it authenticated.
        stateWillChange(true);
        scenario = "pending";
    }
    function usePassword() {
        selectScenario("password");
    }
}

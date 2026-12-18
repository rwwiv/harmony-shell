import QtQuick

// Demonstration state only. No service connection, process launch or persistence.
QtObject {
    id: root

    property string scenario: "greeter"
    property int revision: 0
    property bool capsLock: false
    property bool missingArt: false
    property string layout: "us"
    property string account: "alex"
    property string session: "hyprland"
    property string powerFailure: ""
    readonly property string powerActionFailure: powerFailure
    readonly property bool powerAvailable: true
    readonly property bool restartAvailable: true
    readonly property bool shutdownAvailable: true
    readonly property bool powerPending: false
    readonly property string powerStatus: ""
    readonly property bool suspendAvailable: true
    readonly property bool layoutAvailable: true
    signal stateWillChange(bool animated)
    readonly property string requestKey: String(revision)
    readonly property bool isGreeter: true
    readonly property bool pending: scenario === "greeter-pending"
    readonly property bool startup: scenario === "session-starting"
    readonly property bool methodInstructionWaiting: scenario === "pam-info" || scenario === "greeter-fingerprint"
    readonly property bool compactMethodInstruction: scenario === "greeter-fingerprint"
    readonly property bool available: scenario !== "unavailable" && scenario !== "withdrawn"
    readonly property bool showCredential: available && !startup && !methodInstructionWaiting
    readonly property bool usernameEntry: scenario === "username"
    readonly property bool echoResponse: scenario === "pam" || usernameEntry
    readonly property bool otherAccountAvailable: available && !startup && !usernameEntry
    readonly property bool error: scenario === "greeter-retry" || scenario === "unavailable"
    readonly property string prompt: usernameEntry ? "Username" : scenario === "pam" ? "Verification code" : "Password"
    readonly property string message: ({
            "greeter-retry": "Authentication failed. Try again.",
            "greeter-fingerprint": "Touch the fingerprint reader to log in",
            "pam-info": "Touch your security key to continue.",
            "withdrawn": "This request is no longer active.",
            "unavailable": "The login service is unavailable."
        })[scenario] || ""
    readonly property var scenarios: [
        {
            "label": "Greeter",
            "value": "greeter"
        },
        {
            "label": "Session startup",
            "value": "session-starting"
        },
        {
            "label": "Greeter fingerprint",
            "value": "greeter-fingerprint"
        },
        {
            "label": "Greeter retry",
            "value": "greeter-retry"
        },
        {
            "label": "Verifying login",
            "value": "greeter-pending"
        },
        {
            "label": "Visible PAM response",
            "value": "pam"
        },
        {
            "label": "Security-key instruction",
            "value": "pam-info"
        },
        {
            "label": "Request withdrawn / expired",
            "value": "withdrawn"
        },
        {
            "label": "Backend unavailable",
            "value": "unavailable"
        }
    ]
    readonly property var layouts: [
        {
            "label": "English (US)",
            "value": "us",
            "detail": "US"
        },
        {
            "label": "English (US, Colemak)",
            "value": "colemak",
            "detail": "US · Colemak"
        },
        {
            "label": "Deutsch",
            "value": "de",
            "detail": "DE"
        }
    ]
    readonly property var accounts: [
        {
            "label": "Alex",
            "value": "alex",
            "detail": "Example account"
        },
        {
            "label": "Guest",
            "value": "guest",
            "detail": "Example account"
        }
    ]
    readonly property var sessions: [
        {
            "label": "Hyprland",
            "value": "hyprland"
        },
        {
            "label": "Other session",
            "value": "other"
        }
    ]
    readonly property string layoutLabel: layout === "colemak" ? "US · Colemak" : layout === "de" ? "DE" : "US"

    function selectScenario(value, preserveRequest = false) {
        if (scenario !== value)
            stateWillChange(value !== "unavailable" && value !== "withdrawn" && scenario !== "unavailable" && scenario !== "withdrawn");
        if (!preserveRequest)
            revision++;
        powerFailure = "";
        scenario = value;
    }

    function submit(response) {
        // Ignore the demonstration response; never store it in preview state.
        if (usernameEntry)
            selectScenario("greeter");
        else
            selectScenario("greeter-pending", true);
    }

    function chooseSession(value) {
        if (sessions.some(candidate => candidate.value === value))
            session = value;
    }
    function chooseLayout(value) {
        if (layouts.some(candidate => candidate.value === value))
            layout = value;
    }

    function reject() {
        selectScenario("greeter-retry");
    }

    function advance() {
        selectScenario("session-starting");
    }

    function chooseAccount(value) {
        account = value;
        selectScenario("greeter");
    }

    function chooseOtherAccount() {
        account = "";
        selectScenario("username");
    }

    function requestPower(action) {
        if (!["restart", "shutdown", "suspend"].includes(action))
            return;
        powerFailure = "";
        const label = ({
                restart: "Restart",
                shutdown: "Shut down",
                suspend: "Sleep"
            })[action];
        powerFailure = "Preview only. " + label + " was not requested.";
    }
}

import QtQuick
import Quickshell.Services.Greetd

QtObject {
    id: root

    // The loader owns validation and freezing. Never read launch policy from UI input.
    required property var configuration
    required property var discoveredAccounts
    property bool configured: false
    property string configurationError: ""
    property var powerController: null

    signal stateWillChange(bool animated)
    signal fatalError(string reason)

    readonly property string requestKey: String(internal.revision)
    readonly property bool isGreeter: true
    readonly property bool transportAvailable: Greetd.available
    property bool pending: false
    property bool startup: false
    readonly property bool available: internal.initialized && !internal.failed
    property bool showCredential: false
    property bool echoResponse: false
    property bool error: false
    property string prompt: "Password"
    property string message: ""
    readonly property bool missingArt: false
    readonly property bool capsLock: false
    property bool methodInstructionWaiting: false
    readonly property string fingerprintPlacement: "Touch the fingerprint reader to log in"
    readonly property bool compactMethodInstruction: !error && message === fingerprintPlacement
    readonly property var accounts: accountOptions(discoveredAccounts)
    readonly property var sessions: internal.policy ? internal.policy.sessions.map(option) : []
    readonly property string account: internal.account
    readonly property bool usernameEntry: showCredential && internal.targetUsername === ""
    readonly property bool otherAccountAvailable: canChangeAccount && internal.targetUsername !== ""
    readonly property bool canChangeAccount: available && !internal.powerHeld && !powerPending && !startup
        && !internal.launchRequested && Greetd.state !== GreetdState.ReadyToLaunch
        && Greetd.state !== GreetdState.Launching && Greetd.state !== GreetdState.Launched
    readonly property string session: internal.session
    readonly property var layouts: []
    readonly property string layout: ""
    readonly property string layoutLabel: ""
    readonly property bool layoutAvailable: false
    readonly property bool powerAvailable: powerController !== null && powerController.available
    readonly property bool powerAllowed: configured && available && !startup && !internal.launchRequested
    readonly property bool restartAvailable: powerAllowed && powerController !== null && powerController.restartAvailable
    readonly property bool shutdownAvailable: powerAllowed && powerController !== null && powerController.shutdownAvailable
    readonly property bool suspendAvailable: powerAllowed && powerController !== null && powerController.suspendAvailable
    readonly property bool powerPending: powerController !== null && powerController.pending
    readonly property string powerFailure: powerController !== null ? powerController.failure : ""
    readonly property string powerActionFailure: powerController !== null ? powerController.actionFailure : ""
    readonly property string powerStatus: powerController !== null ? powerController.status : ""

    property QtObject privateState: QtObject {
        id: internal
        property var policy: null
        property var authPolicy: null
        property string account: ""
        property string session: ""
        property string targetUsername: ""
        property string username: ""
        property int revision: 0
        property int generation: 0
        property bool initialized: false
        property bool failed: false
        property bool active: false
        property bool cancelling: false
        property bool restartRequested: false
        property bool responseRequired: false
        property bool launchRequested: false
        property bool powerHeld: false
        property string operation: ""
        property string failureMessage: ""
    }

    property Timer operationDeadline: Timer {
        interval: internal.policy ? internal.policy.operationTimeoutMs : 30000
        onTriggered: root.fail("operation-timeout", "The login service did not respond.")
    }

    property Timer startupDeadline: Timer {
        interval: 8000
        onTriggered: root.fail("startup-timeout", "The login service did not become ready.")
    }

    property Connections serviceConnection: Connections {
        target: Greetd

        function onAuthMessage(message: string, error: bool, responseRequired: bool, echoResponse: bool) {
            root.receiveMessage(message, error, responseRequired, echoResponse);
        }

        function onAuthFailure(message: string) {
            root.authenticationFailed(message);
        }

        function onError(error: string) {
            // Transport diagnostics may contain arbitrary backend text.
            if (internal.initialized && !internal.failed)
                root.fail("greetd-error", "The login service encountered an error.");
        }

        function onStateChanged() {
            root.observeState();
        }

        function onReadyToLaunch() {
            root.launchSession();
        }

        function onLaunched() {
            if (!internal.launchRequested || internal.failed)
                return;
            root.stopDeadlines();
            root.stateWillChange(false);
            internal.revision++;
            root.pending = false;
            root.showCredential = false;
            root.methodInstructionWaiting = false;
        }
    }
    property Connections powerConnection: Connections {
        target: root.powerController
        function onPendingChanged() {
            if (root.powerPending) {
                root.withdrawForPower();
            } else if (internal.powerHeld) {
                internal.powerHeld = false;
                if (internal.initialized && !internal.failed && root.configured) {
                    if (internal.cancelling) {
                        root.startOperation("power-cancel");
                        root.queueInactiveCheck();
                    } else {
                        root.queueBegin();
                    }
                }
            }
        }
    }

    function option(value) {
        return {
            label: value.label,
            value: value.id
        };
    }

    function accountOptions(values) {
        const counts = new Map();
        for (const account of values)
            counts.set(account.label, (counts.get(account.label) || 0) + 1);
        return values.map(account => {
            const entry = option(account);
            if (counts.get(account.label) > 1) {
                entry.detail = account.id;
                // Keep the distinguishing username first if the footer elides.
                entry.selectedLabel = account.id + " (" + account.label + ")";
            }
            return entry;
        });
    }

    function find(values, id) {
        for (let i = 0; i < values.length; ++i) {
            if (values[i].id === id)
                return values[i];
        }
        return null;
    }

    function log(event) {
        console.info(JSON.stringify({
            component: "greeter",
            event: event,
            accountSource: account !== "" ? "discovered" : "manual",
            session: session
        }));
    }

    function stopDeadlines() {
        operationDeadline.stop();
        startupDeadline.stop();
        internal.operation = "";
    }

    function startOperation(operation) {
        internal.operation = operation;
        operationDeadline.restart();
    }

    function fail(reason, explanation) {
        if (internal.failed)
            return;
        const operation = internal.operation || "startup";
        stopDeadlines();
        stateWillChange(false);
        internal.failed = true;
        internal.generation++;
        internal.restartRequested = false;
        internal.responseRequired = false;
        internal.revision++;
        pending = false;
        startup = false;
        showCredential = false;
        methodInstructionWaiting = false;
        error = true;
        message = explanation;
        console.error(JSON.stringify({
            component: "greeter",
            event: "fatal",
            reason: reason,
            operation: operation,
            accountSource: account !== "" ? "discovered" : "manual",
            session: session
        }));
        fatalError(explanation);
    }

    function initialize() {
        if (!configured || internal.initialized || internal.failed)
            return;
        startupDeadline.start();
        if (configurationError !== "" || !configuration) {
            fail("configuration-error", "The login configuration is unavailable.");
            return;
        }
        stateWillChange(false);
        internal.policy = configuration;
        internal.account = discoveredAccounts.length > 0 ? discoveredAccounts[0].id : "";
        internal.targetUsername = internal.account;
        internal.session = internal.policy.defaultSession;
        internal.initialized = true;
        if (!Greetd.available) {
            fail("greetd-unavailable", "The login service is unavailable.");
            return;
        }
        if (Greetd.state !== GreetdState.Inactive) {
            fail("unexpected-initial-session", "The login service already has an active session.");
            return;
        }
        if (powerPending || internal.powerHeld) {
            withdrawForPower();
            return;
        }
        queueBegin();
    }

    function queueBegin() {
        const token = ++internal.generation;
        Qt.callLater(function () {
            if (token === internal.generation && configured && !internal.failed && !internal.powerHeld)
                root.beginSession();
        });
    }

    function beginSession() {
        if (!internal.initialized || internal.active || internal.cancelling || internal.powerHeld || powerPending || Greetd.state !== GreetdState.Inactive)
            return;
        if (!Greetd.available) {
            fail("greetd-unavailable", "The login service is unavailable.");
            return;
        }
        internal.restartRequested = false;
        if (internal.targetUsername === "") {
            stopDeadlines();
            stateWillChange(true);
            internal.revision++;
            prompt = "Username";
            echoResponse = true;
            showCredential = true;
            return;
        }
        internal.authPolicy = internal.policy;
        internal.username = internal.targetUsername;
        internal.active = true;
        internal.launchRequested = false;
        startOperation("create");
        log("create-session");
        Greetd.createSession(internal.username);
    }

    function ownsSession() {
        if (!configured || internal.failed || internal.powerHeld || !internal.active || internal.cancelling || internal.restartRequested)
            return false;
        return internal.targetUsername !== "" && internal.targetUsername === internal.username && Greetd.user === internal.username;
    }

    function instructionLabel(text, isError) {
        // Presentation only: never infer authentication state or capabilities
        // from PAM text. Preserve errors, swipe directions and unknown/localized
        // instructions instead of discarding information needed to sign in.
        if (!isError && /^Place your (?:finger|(?:left|right) (?:thumb|(?:index|middle|ring|little) finger)) on the fingerprint reader[.!]?$/.test(text.trim()))
            return fingerprintPlacement;
        return text;
    }

    function receiveMessage(text, isError, responseRequired, echo) {
        if (!ownsSession() || Greetd.state !== GreetdState.Authenticating)
            return;
        stopDeadlines();
        stateWillChange(true);
        // Info messages withdraw the old input too; verification never does.
        internal.revision++;
        internal.responseRequired = responseRequired;
        pending = false;
        startup = false;
        showCredential = responseRequired;
        echoResponse = echo;
        error = isError || (responseRequired && internal.failureMessage !== "");
        methodInstructionWaiting = !responseRequired;
        prompt = responseRequired ? (/^\s*password\s*:\s*$/i.test(text) || /^password$/i.test(text) ? "Password" : text) : "Password";
        message = responseRequired ? internal.failureMessage : instructionLabel(text, isError);
        log(responseRequired ? "challenge" : "method-instruction");
    }

    function submit(response) {
        if (usernameEntry) {
            submitUsername(response);
            return;
        }
        if (typeof response !== "string" || !ownsSession() || !internal.responseRequired || pending || Greetd.state !== GreetdState.Authenticating)
            return;
        stateWillChange(true);
        internal.responseRequired = false;
        pending = true;
        internal.failureMessage = "";
        error = false;
        message = "";
        startOperation("respond");
        // No response property, history, diagnostic or deferred closure.
        try {
            Greetd.respond(response);
        } finally {
            response = "";
        }
    }

    function submitUsername(username) {
        if (!canChangeAccount || !usernameEntry || internal.active || internal.cancelling
                || Greetd.state !== GreetdState.Inactive)
            return;
        if (typeof username !== "string" || username.length === 0 || username.length > 256
                || username.trim() !== username || /[\x00-\x1f\x7f]/.test(username)) {
            internal.revision++;
            error = true;
            message = "Enter a valid username.";
            return;
        }
        changeAccount("", username);
    }

    function authenticationFailed(text) {
        if (!ownsSession())
            return;
        stopDeadlines();
        stateWillChange(true);
        internal.revision++;
        internal.responseRequired = false;
        internal.restartRequested = true;
        internal.failureMessage = text || "Authentication failed. Try again.";
        pending = false;
        startup = false;
        showCredential = false;
        methodInstructionWaiting = false;
        error = true;
        message = internal.failureMessage;
        log("authentication-failed");
        // Greetd cancels after emitting authFailure. Do not re-enter its handler.
        startOperation("failure-reset");
        queueInactiveCheck();
    }

    function queueInactiveCheck() {
        const token = internal.generation;
        Qt.callLater(function () {
            if (token === internal.generation && !internal.failed)
                root.observeState();
        });
    }

    function observeState() {
        if (!internal.initialized || internal.failed || internal.powerHeld || !configured || Greetd.state !== GreetdState.Inactive)
            return;
        if (internal.cancelling || internal.restartRequested) {
            operationDeadline.stop();
            internal.operation = "";
            internal.active = false;
            internal.cancelling = false;
            queueBegin();
        } else if (internal.active) {
            // Defer: some backends report Inactive before their terminal signal.
            const token = internal.generation;
            Qt.callLater(function () {
                if (token === internal.generation && internal.active && !internal.failed && !internal.restartRequested && !internal.cancelling && Greetd.state === GreetdState.Inactive)
                    root.fail("session-withdrawn", "This login request is no longer active.");
            });
        }
    }

    function chooseAccount(id) {
        if (canChangeAccount && id !== account && find(discoveredAccounts, id))
            changeAccount(id, id);
    }

    function chooseOtherAccount() {
        if (otherAccountAvailable)
            changeAccount("", "");
    }

    function changeAccount(id, username) {
        stateWillChange(true);
        showCredential = false;
        internal.account = id;
        internal.targetUsername = username;
        internal.failureMessage = "";
        internal.revision++;
        internal.generation++;
        internal.responseRequired = false;
        internal.restartRequested = true;
        pending = false;
        methodInstructionWaiting = false;
        error = false;
        message = "";
        if (internal.cancelling)
            return;
        if (!internal.active && Greetd.state === GreetdState.Inactive) {
            queueBegin();
            return;
        }
        internal.cancelling = true;
        startOperation("cancel");
        log("cancel-session");
        Greetd.cancelSession();
        // Also handles implementations which leave an already-inactive state unchanged.
        queueInactiveCheck();
    }

    function chooseSession(id) {
        if (!internal.initialized || internal.failed || internal.powerHeld || internal.launchRequested || startup || Greetd.state === GreetdState.ReadyToLaunch || Greetd.state === GreetdState.Launching || Greetd.state === GreetdState.Launched || !find(internal.policy.sessions, id) || id === session)
            return;
        stateWillChange(false);
        internal.session = id;
    }

    function launchSession() {
        if (!ownsSession() || internal.launchRequested || Greetd.state !== GreetdState.ReadyToLaunch)
            return;
        stopDeadlines();
        const selected = find(internal.authPolicy.sessions, session);
        if (!selected) {
            fail("invalid-session", "The selected login session is unavailable.");
            return;
        }
        stateWillChange(true);
        internal.launchRequested = true;
        internal.responseRequired = false;
        internal.revision++;
        pending = false;
        startup = true;
        showCredential = false;
        methodInstructionWaiting = false;
        error = false;
        message = "";
        startOperation("launch");
        log("launch-session");
        const command = ["/usr/bin/systemd-cat", "--identifier=harmony-session", "--priority=info", "--stderr-priority=err", "--"].concat(selected.command);
        Greetd.launch(command, ["XDG_SESSION_TYPE=wayland", "XDG_CURRENT_DESKTOP=" + selected.desktop, "XDG_SESSION_DESKTOP=" + selected.desktop]);
    }

    function requestPower(action) {
        if (!powerAllowed || internal.powerHeld || powerController === null || !powerController.canRequest(action) || Greetd.state === GreetdState.ReadyToLaunch || Greetd.state === GreetdState.Launching || Greetd.state === GreetdState.Launched)
            return false;
        // The provider defers its process launch until this stack has unwound.
        if (!powerController.request(action))
            return false;
        withdrawForPower();
        log("power-request");
        return true;
    }

    function withdrawForPower() {
        if (internal.failed || internal.launchRequested)
            return;
        stopDeadlines();
        if (internal.powerHeld)
            return;
        stateWillChange(false);
        internal.powerHeld = true;
        internal.generation++;
        internal.revision++;
        internal.active = false;
        internal.cancelling = false;
        internal.restartRequested = false;
        internal.responseRequired = false;
        pending = false;
        showCredential = false;
        methodInstructionWaiting = false;
        error = false;
        internal.failureMessage = "";
        message = "";
        if (Greetd.state !== GreetdState.Inactive) {
            internal.cancelling = true;
            Greetd.cancelSession();
        }
    }

    onConfiguredChanged: {
        if (configured)
            Qt.callLater(root.initialize);
        else if (internal.initialized)
            fail("configuration-withdrawn", "The login configuration is no longer available.");
    }
    onConfigurationErrorChanged: {
        if (configured && configurationError !== "")
            fail("configuration-error", "The login configuration is unavailable.");
    }
    Component.onCompleted: Qt.callLater(root.initialize)
}

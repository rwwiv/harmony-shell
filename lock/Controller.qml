pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.Pam

// Reauthentication only. No greetd connection, account picker or session launch.
Scope {
    id: root

    readonly property string account: ""
    readonly property var accounts: []
    readonly property bool available: enabled && !state.failed
    readonly property bool capsLock: false
    readonly property bool echoResponse: state.echo
    property bool enabled: false
    readonly property bool error: state.failed || (passwordAvailable ? fingerprint.error : state.error)
    readonly property string fingerprintHint: parallelAuth && enabled && fingerprint.ready ? fingerprint.message : ""
    readonly property bool fingerprintHintError: fingerprint.error
    property string holdMessage: "Securing session…"
    readonly property bool isGreeter: false
    readonly property string layout: ""
    readonly property bool layoutAvailable: false
    readonly property string layoutLabel: ""
    readonly property var layouts: []
    readonly property string message: !enabled ? holdMessage : passwordAvailable ? fingerprint.message : state.message
    readonly property bool methodInstructionWaiting: available && !showCredential
    readonly property bool missingArt: false
    readonly property bool parallelAuth: Quickshell.env("HARMONY_LOCK_PARALLEL_AUTH") !== "0"
    readonly property bool passwordAvailable: enabled && !parallelAuth && fingerprint.running
    readonly property bool pending: state.submitted && state.context !== null
    readonly property bool powerAvailable: false
    readonly property string powerFailure: ""
    readonly property bool powerPending: false
    readonly property string powerStatus: ""
    readonly property string prompt: state.prompt || "Password"
    readonly property string requestKey: String(state.revision)
    readonly property bool restartAvailable: false
    readonly property bool retryAvailable: enabled && state.failed
    readonly property string session: ""
    readonly property var sessions: []
    readonly property bool showCredential: available && (state.responseRequired || pending)
    readonly property bool shutdownAvailable: false
    readonly property bool startup: false
    readonly property bool suspendAvailable: false

    signal authenticated
    signal stateWillChange(bool animated)

    function activate() {
        if (state.accepted)
            return;
        if (parallelAuth) {
            beginPassword("", false);
            if (enabled && !state.accepted)
                fingerprint.start();
        } else {
            fingerprint.start();
        }
    }
    function beginPassword(explanation = "", animate = true) {
        if (!enabled || state.accepted)
            return;
        stateWillChange(animate);
        cancelPassword();
        state.failed = false;
        state.error = explanation !== "";
        state.prompt = "";
        state.feedback = explanation;
        state.message = explanation || "Connecting to password authentication…";
        const context = conversation.createObject(root, {
            generation: state.generation,
            firstMessageIsInitial: !animate
        }) as PamContext;
        if (!context) {
            unavailable("Could not create the authentication conversation.");
            return;
        }
        state.context = context;
        // Bound startup until PAM speaks. A password prompt has no idle deadline.
        conversationDeadline.restart();
        diagnostic("authenticate", "started");
        if (!context.start() && owns(context))
            unavailable("Could not start authentication. Check the Harmony PAM service.");
    }
    function cancelPassword() {
        state.generation++;
        const previous = state.context;
        state.context = null;
        conversationDeadline.stop();
        state.responseRequired = false;
        state.submitted = false;
        state.echo = false;
        state.revision++;
        if (previous) {
            // Invalidate before abort: late completions cannot unlock a new attempt.
            previous.abort();
            previous.destroy();
        }
    }
    function accept() {
        if (!enabled || state.accepted)
            return;
        state.accepted = true;
        fingerprint.cancel();
        cancelPassword();
        authenticated();
    }
    function completed(context, result) {
        if (!owns(context))
            return;
        diagnostic("authenticate", PamResult.toString(result));
        if (result === PamResult.Success) {
            accept();
            return;
        }
        stateWillChange(result === PamResult.Failed);
        cancelPassword();
        if (result === PamResult.Failed) {
            // A fresh conversation preserves PAM's own faillock/rate-limit policy.
            const generation = state.generation;
            Qt.callLater(function () {
                if (generation === state.generation && root.enabled && state.context === null && !state.failed)
                    root.beginPassword("Authentication failed. Try again.");
            });
        } else {
            state.failed = true;
            state.message = result === PamResult.MaxTries ? "Password authentication is temporarily unavailable. The session remains locked." : "Password authentication failed to run. The session remains locked.";
        }
    }
    function diagnostic(operation, outcome) {
        // Never log responses, PAM message contents or wallpaper paths.
        console.info("harmony-lock " + JSON.stringify({
            operation: operation,
            method: "password",
            attempt: state.generation,
            result: outcome
        }));
    }
    function owns(context) {
        return enabled && !state.accepted && state.context === context && context.generation === state.generation;
    }
    function receive(context) {
        if (!owns(context))
            return;
        const text = context.message;
        const nextPrompt = !text || /^\s*password\s*:?\s*$/i.test(text) ? "Password" : text;
        const nextMessage = context.responseRequired ? state.feedback : text || "Verifying…";
        if (state.responseRequired !== context.responseRequired || state.message !== nextMessage || (context.responseRequired && (state.prompt !== nextPrompt || state.submitted || state.echo !== context.responseVisible)))
            stateWillChange(!context.firstMessageIsInitial);
        context.firstMessageIsInitial = false;
        const hadPrompt = state.responseRequired;
        state.responseRequired = context.responseRequired;
        state.error = context.messageIsError;
        if (context.responseRequired) {
            state.submitted = false;
            state.responseRequired = true;
            state.echo = context.responseVisible;
            state.prompt = nextPrompt;
            state.message = state.feedback;
            state.error = state.feedback !== "";
            state.revision++;
            conversationDeadline.stop();
        } else {
            if (hadPrompt && !state.submitted)
                state.revision++;
            state.echo = false;
            if (!conversationDeadline.running)
                conversationDeadline.restart();
            // Instructions are plain text in the view, never interpreted as commands.
            state.message = nextMessage;
        }
    }
    function reset() {
        stateWillChange(false);
        fingerprint.cancel();
        cancelPassword();
        state.accepted = false;
        state.failed = false;
        state.error = false;
        state.message = "";
    }
    function retryPassword() {
        if (retryAvailable)
            beginPassword();
    }
    function submit(response) {
        const context = state.context;
        if (typeof response !== "string" || !context || !owns(context) || !state.responseRequired || state.submitted || !context.responseRequired)
            return;
        stateWillChange(true);
        state.responseRequired = false;
        state.submitted = true;
        state.feedback = "";
        state.message = "";
        state.error = false;
        conversationDeadline.restart();
        try {
            context.respond(response);
        } finally {
            response = "";
        }
    }
    function unavailable(explanation) {
        stateWillChange(false);
        diagnostic("authenticate", "unavailable");
        cancelPassword();
        if (!enabled)
            return;
        state.failed = true;
        state.message = explanation;
    }
    function usePassword() {
        if (!passwordAvailable)
            return;
        fingerprint.cancel();
        beginPassword();
    }

    Component.onCompleted: {
        state.ready = true;
        if (enabled)
            activate();
    }
    Component.onDestruction: cancelPassword()
    onEnabledChanged: {
        if (!state.ready)
            return;
        if (enabled)
            activate();
        else {
            stateWillChange(false);
            fingerprint.cancel();
            cancelPassword();
        }
    }

    FingerprintAuth {
        id: fingerprint

        onAuthenticated: root.accept()
        onFailed: explanation => {
            if (!root.parallelAuth)
                root.beginPassword(explanation);
        }
    }
    QtObject {
        id: state

        property bool accepted: false
        property var context: null
        property bool echo: false
        property bool error: false
        property bool failed: false
        property string feedback: ""
        property int generation: 0
        property string message: ""
        property string prompt: ""
        property bool ready: false
        property bool responseRequired: false
        property int revision: 0
        property bool submitted: false
    }
    Timer {
        id: conversationDeadline

        interval: 35000

        onTriggered: root.unavailable("Authentication timed out. The session remains locked.")
    }
    Component {
        id: conversation

        PamContext {
            id: context

            required property int generation
            required property bool firstMessageIsInitial

            config: "harmony-lock"
            configDirectory: "/etc/pam.d"

            onCompleted: result => root.completed(context, result)
            onError: error => {
                if (root.owns(context))
                    root.diagnostic("pam-error", PamError.toString(error));
            }
            // An unset user authenticates the process's actual UID, not UI input.
            onPamMessage: root.receive(context)
        }
    }
}

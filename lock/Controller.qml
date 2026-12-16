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
    property string authenticationState: "withdrawn"
    readonly property bool enabled: authenticationState === "ready"
    readonly property bool initialPromptPending: state.initialPromptPending
    readonly property bool error: state.failed || (passwordAvailable ? fingerprint.error : state.error)
    readonly property string fingerprintHint: parallelAuth && enabled && fingerprint.ready ? fingerprint.message : ""
    readonly property bool fingerprintHintError: fingerprint.error
    readonly property bool fingerprintStopping: fingerprint.stopping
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
    readonly property bool passwordAvailable: enabled && !parallelAuth && fingerprint.running && !state.openingPassword && state.context === null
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
    readonly property bool showCredential: available && !state.accepted && (state.openingPassword || state.responseRequired || pending)
    readonly property bool shutdownAvailable: false
    readonly property bool startup: false
    readonly property bool submitReady: available && !state.accepted && state.context !== null && state.responseRequired && !state.submitted
    readonly property bool suspendAvailable: false

    signal authenticated
    signal stateWillChange(bool animated)

    function activate() {
        if (authenticationState !== "ready" || state.accepted)
            return;
        state.suspended = false;
        if (parallelAuth) {
            beginPassword("", false);
            if (enabled && !state.accepted)
                fingerprint.start();
        } else {
            fingerprint.start();
            if (fingerprint.stopping && enabled && !state.accepted)
                beginPassword("", false);
        }
        state.initialPromptPending = false;
    }
    function beginPassword(explanation = "", animate = true) {
        if (!enabled || state.accepted)
            return;
        stateWillChange(animate);
        cancelPassword(true);
        state.failed = false;
        state.error = explanation !== "";
        state.prompt = "";
        state.feedback = explanation;
        state.message = explanation;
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
    function cancelPassword(keepField = false) {
        state.generation++;
        // A retry replaces the conversation, not the password field.
        state.openingPassword = keepField;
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
        const retry = result === PamResult.Failed;
        stateWillChange(false);
        cancelPassword(retry);
        if (retry) {
            state.error = true;
            state.message = "Authentication failed. Try again.";
            // A fresh conversation preserves PAM's own faillock/rate-limit policy.
            const generation = state.generation;
            Qt.callLater(function () {
                if (generation === state.generation && root.enabled && state.context === null && !state.failed)
                    root.beginPassword(state.message, false);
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
        const standardPassword = /^\s*password\s*:?\s*$/i.test(text);
        const keepEarlyDraft = state.openingPassword && standardPassword && !context.responseVisible;
        const nextPrompt = !text || standardPassword ? "Password" : text;
        const nextMessage = context.responseRequired ? state.feedback : text || (state.openingPassword ? state.feedback : "");
        if (state.responseRequired !== context.responseRequired || state.message !== nextMessage || (context.responseRequired && (state.prompt !== nextPrompt || state.submitted || state.echo !== context.responseVisible)))
            stateWillChange(!context.firstMessageIsInitial && !keepEarlyDraft
                && !(!context.responseRequired && (state.openingPassword || state.submitted)));
        context.firstMessageIsInitial = false;
        const hadPrompt = state.responseRequired;
        state.error = context.messageIsError;
        if (context.responseRequired) {
            // An early masked draft belongs only to the first standard password
            // prompt. Clear it before switching to any other challenge or echo mode.
            if (!keepEarlyDraft)
                state.revision++;
            if (!context.promptSeen) {
                context.promptSeen = true;
                diagnostic("authenticate", "prompt-ready");
            }
            state.echo = context.responseVisible;
            state.prompt = nextPrompt;
            state.message = state.feedback;
            state.error = state.feedback !== "";
            state.submitted = false;
            state.responseRequired = true;
            state.openingPassword = false;
            conversationDeadline.stop();
        } else {
            state.responseRequired = false;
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
        state.initialPromptPending = true;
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
        stateWillChange(false);
        state.submitted = true;
        state.responseRequired = false;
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
    onAuthenticationStateChanged: {
        if (!state.ready)
            return;
        if (authenticationState === "ready")
            Qt.callLater(root.activate);
        else {
            stateWillChange(false);
            if (authenticationState === "suspended") {
                state.suspended = true;
                fingerprint.park();
            } else if (state.suspended) {
                state.suspended = false;
                fingerprint.resume(false);
            } else {
                fingerprint.cancel();
            }
            cancelPassword();
        }
    }

    FingerprintAuth {
        id: fingerprint

        onAuthenticated: root.accept()
        onFailed: explanation => {
            if (!root.parallelAuth && state.context === null && !state.openingPassword)
                root.beginPassword(explanation);
        }
    }
    QtObject {
        id: state

        property bool accepted: false
        property bool initialPromptPending: true
        property var context: null
        property bool echo: false
        property bool error: false
        property bool failed: false
        property string feedback: ""
        property int generation: 0
        property string message: ""
        property bool openingPassword: false
        property string prompt: ""
        property bool ready: false
        property bool responseRequired: false
        property int revision: 0
        property bool submitted: false
        property bool suspended: false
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
            property bool promptSeen: false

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

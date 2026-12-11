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
    readonly property bool error: state.failed || state.error
    readonly property string fingerprintPlacement: "Touch the fingerprint reader."
    property string holdMessage: "Securing session…"
    readonly property bool isGreeter: false
    readonly property string layout: ""
    readonly property bool layoutAvailable: false
    readonly property string layoutLabel: ""
    readonly property var layouts: []
    readonly property string message: !enabled ? holdMessage : state.message
    readonly property bool methodInstructionWaiting: available && !showCredential
    readonly property bool missingArt: false
    readonly property bool passwordAvailable: enabled && state.method === "fingerprint"
    readonly property bool pending: state.submitted && state.context !== null
    readonly property bool powerAvailable: false
    readonly property string powerFailure: ""
    readonly property bool powerPending: false
    readonly property string powerStatus: ""
    readonly property string prompt: state.prompt || "Password"
    readonly property string requestKey: String(state.revision)
    readonly property bool restartAvailable: false
    readonly property bool retryAvailable: enabled && state.failed && state.method === "password"
    readonly property string session: ""
    readonly property var sessions: []
    readonly property bool showCredential: available && state.method === "password" && (state.responseRequired || pending)
    readonly property bool shutdownAvailable: false
    readonly property bool startup: false
    readonly property bool suspendAvailable: false

    signal authenticated
    signal stateWillChange(bool animated)

    function begin(method, explanation = "", animate = true) {
        stateWillChange(enabled && animate);
        cancel();
        if (!enabled)
            return;
        state.method = method;
        state.failed = false;
        state.error = explanation !== "";
        state.prompt = "";
        state.feedback = explanation;
        state.message = explanation || (method === "fingerprint" ? fingerprintPlacement : "Connecting to password authentication…");
        const context = conversation.createObject(root, {
            generation: state.generation,
            firstMessageIsInitial: !animate,
            config: method === "fingerprint" ? "harmony-lock-fingerprint" : "harmony-lock"
        });
        if (!context) {
            unavailable("Could not create the authentication conversation.");
            return;
        }
        state.context = context;
        // Bound startup until PAM speaks. An established fingerprint wait has
        // no idle deadline; its scan budget is enforced by pam_fprintd.
        conversationDeadline.restart();
        diagnostic("authenticate", "started");
        if (!state.context.start() && owns(context))
            unavailable("Could not start authentication. Check the Harmony PAM service.");
    }
    function cancel() {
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
    function completed(context, result) {
        if (!owns(context))
            return;
        diagnostic("authenticate", PamResult.toString(result));
        stateWillChange(result === PamResult.Failed || state.method === "fingerprint");
        const method = state.method;
        cancel();
        if (result === PamResult.Success) {
            authenticated();
        } else if (method === "fingerprint") {
            state.passwordChosen = true;
            begin("password", "Fingerprint did not authenticate. Use your password.");
        } else if (result === PamResult.Failed) {
            // A fresh conversation preserves PAM's own faillock/rate-limit policy.
            const generation = state.generation;
            Qt.callLater(function () {
                if (generation === state.generation && root.enabled && state.context === null && !state.failed)
                    root.begin("password", "Authentication failed. Try again.");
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
            method: state.method,
            attempt: state.generation,
            result: outcome
        }));
    }
    function owns(context) {
        return enabled && state.context === context && context.generation === state.generation;
    }
    function instructionLabel(text, isError) {
        if (state.method !== "fingerprint")
            return text || "Verifying…";
        // Normalize only placement hints; preserve PAM errors and corrective instructions.
        if (!text || (!isError && /^Place your (?:finger|(?:left|right) (?:thumb|(?:index|middle|ring|little) finger)) on the fingerprint reader[.!]?$/.test(text.trim())))
            return fingerprintPlacement;
        return text;
    }
    function receive(context) {
        if (!owns(context))
            return;
        const text = context.message;
        const nextPrompt = !text || /^\s*password\s*:?\s*$/i.test(text) ? "Password" : text;
        const nextMessage = context.responseRequired ? state.feedback : instructionLabel(text, context.messageIsError);
        if (state.responseRequired !== context.responseRequired || state.message !== nextMessage || (context.responseRequired && (state.prompt !== nextPrompt || state.submitted || state.echo !== context.responseVisible)))
            stateWillChange(!context.firstMessageIsInitial);
        context.firstMessageIsInitial = false;
        const hadPrompt = state.responseRequired;
        state.responseRequired = context.responseRequired;
        state.error = context.messageIsError;
        if (context.responseRequired) {
            if (state.method !== "password") {
                unavailable("Fingerprint requested unsupported text input.");
                return;
            }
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
            if (state.method === "fingerprint")
                conversationDeadline.stop();
            else if (!conversationDeadline.running)
                conversationDeadline.restart();
            // Instructions are plain text in the view, never interpreted as commands.
            state.message = nextMessage;
        }
    }
    // New lock requests reset the method; suspend/resume does not re-enable a
    // fingerprint method the user explicitly left or already exhausted.
    function reset() {
        stateWillChange(false);
        cancel();
        state.passwordChosen = false;
        state.method = "fingerprint";
        state.failed = false;
        state.error = false;
        state.message = "";
    }
    function retryPassword() {
        if (retryAvailable)
            begin("password");
    }
    function submit(response) {
        const context = state.context;
        if (typeof response !== "string" || !context || !owns(context) || state.method !== "password" || !state.responseRequired || state.submitted || !context.responseRequired)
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
        const wasFingerprint = state.method === "fingerprint";
        stateWillChange(enabled && wasFingerprint);
        diagnostic("authenticate", "unavailable");
        cancel();
        if (!enabled)
            return;
        if (wasFingerprint) {
            state.passwordChosen = true;
            begin("password", "Fingerprint unavailable. Use your password.");
        } else {
            state.failed = true;
            state.message = explanation;
        }
    }
    function usePassword() {
        if (!passwordAvailable)
            return;
        state.passwordChosen = true;
        begin("password");
    }

    Component.onCompleted: if (enabled)
        begin("fingerprint", "", false)
    Component.onDestruction: cancel()
    onEnabledChanged: {
        if (enabled)
            begin(state.passwordChosen ? "password" : "fingerprint", "", false);
        else {
            stateWillChange(false);
            // A suspended/withdrawn fingerprint conversation must not reset the
            // scan budget by automatically starting another one in this lock.
            if (state.context !== null && state.method === "fingerprint")
                state.passwordChosen = true;
            cancel();
        }
    }

    QtObject {
        id: state

        property var context: null
        property bool echo: false
        property bool error: false
        property bool failed: false
        property string feedback: ""
        property int generation: 0
        property string message: ""
        property string method: "fingerprint"
        property bool passwordChosen: false
        property string prompt: ""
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

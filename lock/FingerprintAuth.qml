pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.Pam

Scope {
    id: root

    readonly property string placementHint: "Touch the fingerprint reader."
    readonly property bool running: state.context !== null
    readonly property bool ready: running && state.ready
    readonly property string message: state.message
    readonly property bool error: state.error

    signal authenticated
    signal failed(string explanation)

    function start() {
        if (running)
            return;
        state.message = placementHint;
        const context = conversation.createObject(root) as PamContext;
        if (!context) {
            unavailable();
            return;
        }
        state.context = context;
        startupDeadline.start();
        diagnostic("authenticate", "started");
        if (!context.start() && state.context === context)
            unavailable();
    }
    function cancel() {
        const previous = state.context;
        // Revoke ownership before aborting; late signals are ignored.
        state.context = null;
        startupDeadline.stop();
        state.ready = false;
        state.error = false;
        if (previous) {
            previous.abort();
            previous.destroy();
        }
    }
    function diagnostic(operation, outcome) {
        console.info("harmony-lock " + JSON.stringify({
            operation: operation,
            method: "fingerprint",
            result: outcome
        }));
    }
    function unavailable() {
        diagnostic("authenticate", "unavailable");
        cancel();
        failed("Fingerprint unavailable. Use your password.");
    }
    function receive(context) {
        if (state.context !== context)
            return;
        if (context.responseRequired) {
            diagnostic("pam-message", "unsupported-text-input");
            unavailable();
            return;
        }
        const text = context.message;
        state.message = !text || (!context.messageIsError && /^Place your (?:finger|(?:left|right) (?:thumb|(?:index|middle|ring|little) finger)) on the fingerprint reader[.!]?$/.test(text.trim()))
            ? placementHint : text;
        state.error = context.messageIsError;
        startupDeadline.stop();
        state.ready = true;
    }

    Component.onDestruction: cancel()

    QtObject {
        id: state
        property var context: null
        property bool ready: false
        property bool error: false
        property string message: ""
    }
    Timer {
        id: startupDeadline
        interval: 35000
        onTriggered: {
            root.diagnostic("authenticate", "startup-timeout");
            root.unavailable();
        }
    }
    Component {
        id: conversation

        PamContext {
            id: context
            config: "harmony-lock-fingerprint"
            configDirectory: "/etc/pam.d"

            onPamMessage: root.receive(context)
            onError: error => {
                if (state.context === context)
                    root.diagnostic("pam-error", PamError.toString(error));
            }
            onCompleted: result => {
                if (state.context !== context)
                    return;
                root.diagnostic("authenticate", PamResult.toString(result));
                root.cancel();
                if (result === PamResult.Success)
                    root.authenticated();
                else
                    root.failed("Fingerprint did not authenticate. Use your password.");
            }
        }
    }
}

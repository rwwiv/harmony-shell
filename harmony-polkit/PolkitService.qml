pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Polkit
import "../harmony-panel" as Panel
import "../harmony-panel/components"
import "../harmony-panel/components/scheme"
import "../harmony-panel/components/motion"
import "../harmony-panel/components/PopupPalette.js" as PopupPalette

Scope {
    id: root
    // Quickshell 0.3.2's metadata declares flow as unqualified AuthFlow, but
    // exports qs::service::polkit::AuthFlow. The runtime property is available.
    // qmllint disable unresolved-type
    readonly property var authFlow: agent.flow
    // qmllint enable unresolved-type

    Panel.PanelSettings {
        id: settings
    }
    Binding {
        target: PopupStyle
        property: "roundedCorners"
        value: settings.snapshot.appearance.roundedCorners
    }
    Binding {
        target: PopupStyle
        property: "palette"
        value: PopupPalette.resolve(settings.snapshot.appearance.popup, ColorScheme.light, DynamicAccent.tones)
    }

    PolkitAgent {
        id: agent
        path: "/org/harmony/PolkitAgent"
        onIsRegisteredChanged: console.info("harmony-polkit registered=" + isRegistered)
    }
    Timer {
        interval: 8000
        running: !agent.isRegistered
        onTriggered: {
            console.error("harmony-polkit registration unavailable; refusing to run without an agent registration");
            Qt.exit(1);
        }
    }
    Connections {
        target: root.authFlow
        function onAuthenticationFailed() {
            console.warn("harmony-polkit result=failed action=" + JSON.stringify(root.authFlow?.actionId));
        }
        function onAuthenticationSucceeded() {
            console.info("harmony-polkit result=authenticated");
        }
        function onAuthenticationRequestCancelled() {
            console.info("harmony-polkit result=cancelled-by-authority");
        }
    }

    // Create the UI only for an active request; never retain a credential draft.
    Loader {
        id: host
        readonly property var window: item
        active: agent.isActive
        sourceComponent: PolkitWindow {
            flow: root.authFlow
            animationsEnabled: MotionPreference.animationsEnabled
        }
    }
    // Read-only diagnostics. Never expose messages, identities or responses.
    IpcHandler {
        target: "polkit"
        function state(): string {
            return JSON.stringify({
                registered: agent.isRegistered,
                requestActive: agent.isActive,
                host: host.window ? host.window.diagnostics() : null
            });
        }
    }
}

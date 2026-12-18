pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import "../components/auth" as Auth

// Loaded only after validating and freezing the system login policy.
Scope {
    id: root
    required property var configuration
    signal failed(string reason)
    Auth.AuthStyle {
        id: appearance
        // The greeter runs before the user's portal exists.
        motionEnabled: Quickshell.env("HARMONY_REDUCED_MOTION") !== "1"
        fieldWidth: 284
    }
    Auth.PowerController {
        id: power
    }
    OutputRefresh {
        id: outputs
        enabled: root.configuration.maximumRefresh || root.configuration.scaling.owner === "compositor"
        maximumRefresh: root.configuration.maximumRefresh
        scaling: root.configuration.scaling.owner === "compositor" ? root.configuration.scaling : null
    }
    AccountDiscovery {
        id: discovery
    }
    GreeterController {
        id: greeter
        configuration: root.configuration
        discoveredAccounts: discovery.accounts
        configured: discovery.ready
        powerController: power
        onFatalError: reason => root.failed(reason)
    }
    SurfaceHost {
        style: appearance
        controller: greeter
        enabled: greeter.transportAvailable && outputs.initialSettled
        preferredOutput: root.configuration.preferredOutput
        scaling: root.configuration.scaling
        unifiedPrompt: true
        usernameEntry: greeter.usernameEntry
        otherAccountAvailable: greeter.otherAccountAvailable
    }
}

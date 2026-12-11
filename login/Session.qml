pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import "../authui" as Auth

// Loaded only after validating and freezing the system login policy.
Scope {
    id: root
    required property var configuration
    signal failed(string reason)
    Auth.AuthStyle {
        id: appearance
        motionEnabled: true
        fieldWidth: 284
        credentialGap: 30
    }
    PowerController {
        id: power
    }
    OutputRefresh {
        id: outputs
        enabled: greeter.transportAvailable
            && (root.configuration.maximumRefresh || root.configuration.scaling.owner === "compositor")
        maximumRefresh: root.configuration.maximumRefresh
        scaling: root.configuration.scaling.owner === "compositor" ? root.configuration.scaling : null
    }
    GreeterController {
        id: greeter
        configuration: root.configuration
        configured: true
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
    }
}

pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import "../../components/auth" as Auth
import "../../login" as Login
import "../../login/Config.js" as LoginConfig

Scope {
    id: root
    property bool unifiedPrompt: true
    readonly property bool physicalPreview: Quickshell.env("HARMONY_PREVIEW_NATIVE") === "1"
    readonly property var scalingPolicy: LoginConfig.scaling({
        owner: physicalPreview ? Quickshell.env("HARMONY_PREVIEW_SCALE_OWNER") || "content" : "content",
        mode: Quickshell.env("HARMONY_NESTED_SCALING") || "physical",
        factor: Number(Quickshell.env("HARMONY_NESTED_FACTOR") || "1")
    })
    Auth.AuthStyle {
        id: appearance
        fieldWidth: root.unifiedPrompt ? 284 : 264
    }
    // A source reload would discard rejected targets for connected outputs.
    Component.onCompleted: {
        if (physicalPreview)
            Quickshell.watchFiles = false;
    }
    Login.OutputRefresh {
        id: outputs
        enabled: Quickshell.env("HARMONY_PREVIEW_REFRESH") === "maximum" || (root.physicalPreview && root.scalingPolicy?.owner === "compositor")
        maximumRefresh: Quickshell.env("HARMONY_PREVIEW_REFRESH") === "maximum"
        scaling: root.physicalPreview && root.scalingPolicy?.owner === "compositor" ? root.scalingPolicy : null
    }
    PreviewController {
        id: preview
    }
    // Same layer-shell and output/focus path as production, no Settings or greetd.
    Login.SurfaceHost {
        id: surfaces
        style: appearance
        controller: preview
        enabled: outputs.initialSettled
        scaling: root.scalingPolicy
        developmentControls: keyboardControls
        unifiedPrompt: root.unifiedPrompt
        usernameEntry: preview.usernameEntry
        otherAccountAvailable: preview.otherAccountAvailable
    }
    IpcHandler {
        id: controls
        target: "preview"
        function scenario(value: string): bool {
            if (!preview.scenarios.some(option => option.value === value))
                return false;
            preview.selectScenario(value);
            return true;
        }
        function retry(): void {
            preview.reject();
        }
        function advance(): void {
            preview.advance();
        }
        function light(): void {
            appearance.light = !appearance.light;
        }
        function caps(): void {
            preview.capsLock = !preview.capsLock;
        }
        function primary(): void {
            if (root.physicalPreview) {
                surfaces.preferredOutput = surfaces.preferredOutput === "external" ? "internal" : "external";
            } else {
                // Virtual outputs are all external; cycle connectors to exercise focus.
                const screens = Quickshell.screens.slice().sort((a, b) => a.name.localeCompare(b.name));
                if (!screens.length)
                    return;
                const index = screens.findIndex(screen => screen.name === surfaces.activeScreen?.name);
                surfaces.preferredOutput = screens[(index + 1) % screens.length].name;
            }
            preview.selectScenario("greeter");
        }
    }
    Component {
        id: keyboardControls
        Item {
            Shortcut {
                sequence: "F2"
                context: Qt.ApplicationShortcut
                onActivated: controls.scenario("greeter")
            }
            Shortcut {
                sequence: "F3"
                context: Qt.ApplicationShortcut
                onActivated: controls.advance()
            }
            Shortcut {
                sequence: "F4"
                context: Qt.ApplicationShortcut
                onActivated: controls.retry()
            }
            Shortcut {
                sequence: "F5"
                context: Qt.ApplicationShortcut
                onActivated: controls.light()
            }
            Shortcut {
                sequence: "F6"
                context: Qt.ApplicationShortcut
                onActivated: controls.caps()
            }
            Shortcut {
                sequence: "F7"
                context: Qt.ApplicationShortcut
                onActivated: controls.scenario("pam")
            }
            Shortcut {
                sequence: "F8"
                context: Qt.ApplicationShortcut
                onActivated: controls.scenario("pam-info")
            }
            Shortcut {
                sequence: "F9"
                context: Qt.ApplicationShortcut
                onActivated: controls.scenario("unavailable")
            }
            Shortcut {
                sequence: "F10"
                context: Qt.ApplicationShortcut
                onActivated: controls.primary()
            }
            Shortcut {
                sequence: "F11"
                context: Qt.ApplicationShortcut
                onActivated: controls.scenario("greeter-fingerprint")
            }
            Shortcut {
                sequence: "F12"
                context: Qt.ApplicationShortcut
                onActivated: root.unifiedPrompt = !root.unifiedPrompt
            }
        }
    }
}

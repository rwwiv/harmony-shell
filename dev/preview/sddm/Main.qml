pragma ComponentBehavior: Bound
import QtQuick
import "../../../components/auth" as Auth
import ".." as Preview

// Source-only SDDM theme sample. Never calls SDDM's authentication or power API.
Auth.AuthScene {
    id: scene
    focus: true
    unifiedPrompt: true
    style: Auth.AuthStyle {
        fieldWidth: 284
    }
    controller: Preview.PreviewController {
        id: preview
    }

    Auth.AuthClock {
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        color: scene.style.foreground
        live: true
    }
    Timer {
        interval: 700
        running: preview.pending
        onTriggered: preview.reject()
    }
    Shortcut {
        sequence: "F2"
        onActivated: preview.selectScenario("greeter")
    }
    Shortcut {
        sequence: "F3"
        onActivated: preview.advance()
    }
}

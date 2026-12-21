pragma ComponentBehavior: Bound
import QtQuick
import "components/auth" as Auth

Item {
    id: root
    readonly property var sddmSessions: sessionModel

    Auth.AuthStyle {
        id: appearance
        fieldWidth: 284
    }
    Rectangle {
        anchors.fill: parent
        color: appearance.background
    }
    // SDDM makes a separate view per output. Only one may submit a login.
    Loader {
        anchors.fill: parent
        active: primaryScreen
        focus: true
        sourceComponent: Auth.AuthScene {
            focus: true
            backgroundVisible: false
            style: appearance
            controller: SddmController {
                backend: sddm
                users: userModel
                sessionModel: root.sddmSessions
                allowOtherUsers: config.boolValue("allowOtherUsers")
            }
            unifiedPrompt: true
            usernameEntry: controller.usernameEntry
            otherAccountAvailable: controller.otherAccountAvailable
            accountPickerVisible: controller.accounts.length > 1
            accountChoiceEnabled: controller.available && !controller.pending
        }
    }
    Auth.AuthClock {
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        color: appearance.foreground
        live: true
    }
}

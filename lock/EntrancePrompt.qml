pragma ComponentBehavior: Bound
import QtQuick
import "../components/auth" as Auth

// Reuse the lock layout without a password editor or an auth backend.
Auth.AuthScene {
    backgroundVisible: false
    credentialDisplayOnly: true
    credentialSubmitReady: false
    enabled: false
    Accessible.ignored: true

    controller: QtObject {
        readonly property var accounts: []
        readonly property var layouts: []
        readonly property var sessions: []
        readonly property string account: ""
        readonly property string layout: ""
        readonly property string layoutLabel: ""
        readonly property string session: ""
        readonly property bool available: false
        readonly property bool capsLock: false
        readonly property bool echoResponse: false
        readonly property bool error: false
        readonly property bool isGreeter: false
        readonly property bool layoutAvailable: false
        readonly property bool methodInstructionWaiting: false
        readonly property bool missingArt: false
        readonly property bool pending: false
        readonly property bool powerAvailable: false
        readonly property bool powerPending: false
        readonly property bool restartAvailable: false
        readonly property bool shutdownAvailable: false
        readonly property bool showCredential: true
        readonly property bool startup: false
        readonly property bool suspendAvailable: false
        readonly property string message: ""
        readonly property string powerFailure: ""
        readonly property string powerStatus: ""
        readonly property string prompt: "Password"
        readonly property string requestKey: ""
        signal stateWillChange(bool animated)
    }
}

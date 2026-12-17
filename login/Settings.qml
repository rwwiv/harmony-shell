pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import "Config.js" as Config

Scope {
    id: root
    property string path: "/etc/harmony/login.json"
    readonly property bool ready: state.ready
    readonly property var configuration: state.configuration
    readonly property string errorText: state.errorText
    signal failed(string reason)

    function reject(reason) {
        if (state.finished)
            return;
        state.finished = true;
        state.errorText = reason;
        deadline.stop();
        failed(reason);
    }
    QtObject {
        id: state
        property bool finished: false
        property bool ready: false
        property var configuration: null
        property string errorText: ""
    }
    FileView {
        id: file
        path: root.path
        preload: true
        watchChanges: false
        printErrors: false
        onLoaded: {
            if (state.finished)
                return;
            let result;
            try {
                const contents = text();
                if (contents.length > 65536) {
                    root.reject("Login configuration is too large");
                    return;
                }
                result = Config.validate(JSON.parse(contents));
            } catch (_) {
                root.reject("Invalid login configuration");
                return;
            }
            if (!result.ok) {
                root.reject(result.error);
                return;
            }
            if (result.ignoredKeyCount > 0)
                console.warn("harmony-login operation=load-policy result=ignored-unknown-keys count=" + result.ignoredKeyCount);
            state.configuration = result.value;
            state.finished = true;
            state.ready = true;
            deadline.stop();
        }
        onLoadFailed: root.reject("Cannot read login configuration")
    }
    Timer {
        id: deadline
        interval: 5000
        running: !state.finished
        onTriggered: root.reject("Login configuration load timed out")
    }
}

import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root
    required property string helperPath
    required property int lowPercent
    required property int recoverPercent
    readonly property string thresholds: lowPercent + ":" + recoverPercent
    property bool initialized: false

    Component.onCompleted: initialized = true
    onThresholdsChanged: {
        if (initialized && worker.running)
            worker.running = false;
    }

    Process {
        id: worker
        command: ["python3", "-B", root.helperPath, String(root.lowPercent), String(root.recoverPercent)]
        running: true
        stderr: SplitParser {
            onRead: line => console.info(line)
        }
        onExited: (code, status) => {
            if (code !== 0 || status !== 0)
                console.warn("harmony power: policy worker stopped", code, status);
            retry.restart();
        }
    }
    Timer {
        id: retry
        interval: 5000
        onTriggered: worker.running = true
    }
}

import QtQuick
import Quickshell
import Quickshell.Io
import "purePowerProfiles.js" as Profiles

Scope {
    id: root

    required property string profilePath
    property string previous: ""
    property bool initialized: false
    property bool reading: true
    property bool readFailed: false
    signal profileChangedByKey(string profile)

    function readProfile() {
        if (reading || !deadline.running)
            return;
        reading = true;
        current.reload();
    }

    function receive(line) {
        // ThinkPad platform-profile toggle, not generic DYTC completion (6032).
        if (!/^ibm\/hotkey\s+\S+\s+00000080\s+0000(?:131f|1401)$/i.test(line.trim()))
            return;
        deadline.restart();
        readProfile();
    }

    FileView {
        id: current
        path: root.profilePath
        printErrors: false
        onLoaded: {
            root.reading = false;
            root.readFailed = false;
            const profile = Profiles.fromPlatformProfile(text().trim());
            if (!root.initialized) {
                root.initialized = true;
                root.previous = profile;
                deadline.stop();
            } else if (deadline.running && profile && root.previous !== profile) {
                root.previous = profile;
                deadline.stop();
                reread.stop();
                root.profileChangedByKey(profile);
            } else if (deadline.running) {
                reread.restart();
            }
        }
        onLoadFailed: error => {
            root.reading = false;
            if (!root.readFailed)
                console.warn("harmony-osd: operation=platform_profile reason=" + FileViewError.toString(error));
            root.readFailed = true;
            deadline.stop();
        }
    }

    Process {
        id: events
        // Keep stdout line-buffered on a pipe. No process starts on a key press.
        command: ["stdbuf", "-oL", "acpi_listen"]
        running: true
        onExited: (code, status) => {
            console.warn("harmony-osd: operation=acpi_listen reason=worker_exited exit=" + code + " status=" + status);
            reconnect.restart();
        }
        stdout: SplitParser {
            onRead: line => root.receive(line)
        }
        stderr: SplitParser {
            onRead: line => console.warn("harmony-osd acpi_listen:", line)
        }
    }

    Timer {
        id: deadline
        interval: 180
        onTriggered: reread.stop()
    }
    Timer {
        id: reread
        interval: 20
        onTriggered: root.readProfile()
    }
    Timer {
        id: reconnect
        interval: 5000
        onTriggered: events.running = true
    }
}

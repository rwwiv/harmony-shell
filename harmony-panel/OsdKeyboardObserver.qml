import QtQuick
import Quickshell
import Quickshell.Io

// Firmware hotkeys need no compositor binding; show the observed mode or level.
Scope {
    id: root
    required property var controller
    required property string helperPath
    property bool active: false

    function observe(line) {
        let reading;
        try {
            reading = JSON.parse(line);
        } catch (error) {
            console.warn("harmony-osd: operation=keyboard reason=invalid_json");
            return false;
        }
        const auto = reading?.current === null;
        if (!reading || !Number.isInteger(reading.maximum) || reading.maximum <= 0
                || (!auto && (!Number.isInteger(reading.current) || reading.current < 0 || reading.current > reading.maximum))
                || typeof reading.changed !== "boolean") {
            console.warn("harmony-osd: operation=keyboard reason=invalid_readback");
            return false;
        }
        // Only the ticketed reply can present a command. The independent
        // firmware stream has neither a request id nor an admission screen.
        if (!reading.changed || commandPending || controller.keyboardWriting)
            return true;
        const screen = controller.screenFor("");
        if (!screen)
            return false;
        if (controller.pending)
            controller.cancelAudio(controller.pending.serial);
        controller.sequence++;
        return controller.display({kind: "keyboard", level: auto ? -1 : reading.current / reading.maximum,
            current: reading.current, maximum: reading.maximum, muted: false, text: auto ? "Auto" : ""}, screen);
    }

    property bool commandPending: false
    onActiveChanged: {
        retry.stop();
        monitor.running = active;
    }
    Component.onCompleted: monitor.running = active

    Process {
        id: monitor
        command: ["/usr/bin/python3", "-B", root.helperPath]
        stdout: SplitParser {
            onRead: line => root.observe(line)
        }
        stderr: SplitParser {
            onRead: line => console.warn("harmony-osd:", line)
        }
        onExited: (code, status) => {
            if (root.active) {
                console.warn("harmony-osd: operation=keyboard reason=observer_exit exit=" + code + " status=" + status + " retry_seconds=30");
                retry.restart();
            }
        }
    }
    Timer {
        id: retry
        interval: 30000
        onTriggered: if (root.active)
            monitor.running = true
    }
}

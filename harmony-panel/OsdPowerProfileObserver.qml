pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    required property var controller
    required property string helperPath
    property bool acpiEnabled: false
    property string platformProfilePath: "/sys/firmware/acpi/platform_profile"
    property var echoes: []

    function receive(line) {
        try {
            if (line.length > 4096)
                throw new Error("oversized frame");
            const event = JSON.parse(line);
            if (event?.version !== 1 || typeof event.profile !== "string"
                    || !event.profile.trim() || event.profile.length > 160)
                throw new Error("invalid profile event");
            const index = echoes.indexOf(event.profile);
            if (index !== -1) {
                // PPD can skip intermediate profiles during rapid key cycles.
                echoes = echoes.slice(index + 1);
                return;
            }
            echoes = [];
            const observer = acpi.item as AcpiPowerProfileObserver;
            if (observer)
                observer.previous = event.profile;
            controller.presentProfile(event.profile);
        } catch (error) {
            console.warn("harmony-osd: operation=power_profile reason=" + error.message);
        }
    }

    Loader {
        id: acpi
        active: root.acpiEnabled
        sourceComponent: AcpiPowerProfileObserver {
            profilePath: root.platformProfilePath
            onProfileChangedByKey: profile => {
                if (root.controller.presentProfile(profile)) {
                    root.echoes = root.echoes.concat([profile]).slice(-16);
                    echoDeadline.restart();
                }
            }
        }
    }

    Timer {
        id: echoDeadline
        interval: 5000
        onTriggered: root.echoes = []
    }

    Process {
        id: worker
        command: ["/usr/bin/python3", "-B", root.helperPath]
        running: true
        onExited: (code, status) => {
            console.warn("harmony-osd: operation=power_profile reason=worker_exited exit=" + code + " status=" + status);
            retry.restart();
        }
        stdout: SplitParser {
            onRead: line => root.receive(line)
        }
        stderr: SplitParser {
            onRead: line => console.warn(line)
        }
    }

    Timer {
        id: retry
        interval: 5000
        onTriggered: worker.running = true
    }
}

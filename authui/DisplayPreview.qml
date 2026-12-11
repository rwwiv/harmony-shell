pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: root

    required property var style
    property string preferredOutput: "external"
    property string activeOutput: "external"
    property bool laptopConnected: true
    property bool externalConnected: true
    readonly property bool opened: preferredChoice.opened

    spacing: style.spaceRelated

    function connected(output: string): bool {
        return output === "laptop" ? laptopConnected : output === "external" && externalConnected;
    }

    function nextOutput(): string {
        if (connected(preferredOutput))
            return preferredOutput;
        return laptopConnected ? "laptop" : externalConnected ? "external" : "";
    }

    function keepPromptAvailable() {
        if (connected(preferredOutput) || !connected(activeOutput))
            activeOutput = nextOutput();
    }

    function newPrompt() {
        activeOutput = nextOutput();
    }

    function closeMenus() {
        preferredChoice.closeMenu();
    }

    function reset() {
        closeMenus();
        laptopConnected = true;
        externalConnected = true;
        preferredOutput = "external";
        activeOutput = "external";
    }

    onLaptopConnectedChanged: keepPromptAvailable()
    onExternalConnectedChanged: keepPromptAvailable()

    component Caption: Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        font.pixelSize: root.style.quietSize
        color: root.style.secondary
        wrapMode: Text.Wrap
    }

    component Monitor: ColumnLayout {
        id: monitor

        required property string output
        required property string label
        readonly property bool connected: root.connected(output)
        readonly property bool active: connected && root.activeOutput === output

        implicitWidth: Math.min(224, monitors.width)
        spacing: root.style.spaceRelated

        Text {
            Layout.fillWidth: true
            text: monitor.label + " · " + (monitor.connected ? monitor.active ? "Prompt" : "Neutral" : "Disconnected")
            textFormat: Text.PlainText
            font.pixelSize: root.style.contentSize
            color: root.style.foreground
            wrapMode: Text.Wrap
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 112
            color: root.style.background
            radius: root.style.corner
            border.width: 1
            border.color: root.style.edge
            Accessible.role: Accessible.Graphic
            Accessible.name: monitor.label + (monitor.active ? ": schematic prompt, no input" : monitor.connected ? ": neutral screen" : ": disconnected")

            // Abstract geometry only, never a credential field or a secret draft.
            Column {
                anchors.centerIn: parent
                spacing: 6
                visible: monitor.active

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 12
                    height: 12
                    radius: 6
                    color: root.style.secondary
                }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 36
                    height: 3
                    radius: 1
                    color: root.style.secondary
                }
                Rectangle {
                    width: 64
                    height: 12
                    radius: 3
                    color: root.style.field
                    border.width: 1
                    border.color: root.style.edge
                }
            }

            Text {
                anchors.centerIn: parent
                visible: !monitor.connected
                text: "Disconnected"
                textFormat: Text.PlainText
                font.pixelSize: root.style.quietSize
                color: root.style.disabled
            }
        }
    }

    Caption {
        text: "Simulated displays · schematic thumbnails, not native size. No credential input."
    }

    Flow {
        id: monitors

        Layout.fillWidth: true
        spacing: root.style.spaceGroup

        Monitor {
            output: "laptop"
            label: "Laptop"
        }
        Monitor {
            output: "external"
            label: "External"
        }
    }

    Flow {
        Layout.fillWidth: true
        spacing: root.style.spaceRelated

        AuthChoice {
            id: preferredChoice

            style: root.style
            options: [
                {
                    label: "Laptop",
                    value: "laptop"
                },
                {
                    label: "External",
                    value: "external"
                }
            ]
            selectedValue: root.preferredOutput
            accessibleLabel: "Simulated preferred / primary output"
            displayText: "Preferred: " + (root.preferredOutput === "laptop" ? "Laptop" : "External")
            onChosen: value => root.preferredOutput = value
        }

        AuthButton {
            style: root.style
            text: "Laptop connected"
            checkable: true
            checked: root.laptopConnected
            selected: checked
            onClicked: root.laptopConnected = checked
        }

        AuthButton {
            style: root.style
            text: "External connected"
            checkable: true
            checked: root.externalConnected
            selected: checked
            onClicked: root.externalConnected = checked
        }

        AuthButton {
            style: root.style
            text: "New prompt"
            enabled: root.laptopConnected || root.externalConnected
            onClicked: root.newPrompt()
        }
    }

    Caption {
        text: root.activeOutput === "" ? "No connected display · no interactive prompt." : "One prompt on " + (root.activeOutput === "laptop" ? "Laptop" : "External") + "; the other screen stays neutral."
    }

    Caption {
        text: "The prompt returns to the preferred display when it reconnects. To apply a new preference without changing connections, use New prompt."
    }
}

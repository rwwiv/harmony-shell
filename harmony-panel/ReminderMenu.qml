pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import QtQuick.Layouts
import "components"
import "components/PanelStyle.js" as Style
import "components/ActionCatalogue.js" as Actions

FocusScope {
    id: root
    property bool animationsEnabled: true
    property real cornerScale: PopupStyle.cornerScale
    readonly property real popupRadius: Style.popupOuterRadius * cornerScale
    required property var controller
    property bool confirming: false
    property string validationError: ""
    property Item popupHost: Controls.Overlay.overlay
    property int selectedDuration: 0
    readonly property var durations: [
        {
            label: "5 minutes",
            minutes: "5"
        },
        {
            label: "10 minutes",
            minutes: "10"
        },
        {
            label: "15 minutes",
            minutes: "15"
        },
        {
            label: "30 minutes",
            minutes: "30"
        },
        {
            label: "1 hour",
            minutes: "60"
        },
        {
            label: "Custom",
            minutes: ""
        }
    ]
    readonly property bool customDuration: durations[selectedDuration].minutes === ""
    readonly property Item dropdownSurface: dropdown.surface
    readonly property alias durationDropdown: dropdown
    readonly property alias durationButton: duration
    signal dismissed
    Keys.onEscapePressed: dismissed()
    readonly property alias minutesInput: minutes
    readonly property alias messageInput: message
    readonly property alias cancelButton: cancel
    implicitHeight: content.implicitHeight

    function reset() {
        closeDropdown();
        confirming = false;
        validationError = "";
        if (!controller.busy) {
            controller.errorText = "";
            controller.successText = "";
        }
        focusDuration();
        taskEntrance.settle();
    }
    function focusDuration() {
        duration.forceActiveFocus(Qt.TabFocusReason);
    }
    function closeDropdown() {
        dropdown.close();
    }
    function cancelConfirmation() {
        confirming = false;
        clear.forceActiveFocus();
    }
    function requestClear() {
        if (controller.busy)
            return;
        closeDropdown();
        confirming = true;
        cancel.forceActiveFocus();
    }
    function create() {
        if (controller.busy || dropdown.visible)
            return;
        const input = customDuration ? minutes.text : durations[selectedDuration].minutes;
        const value = input.replace(/^0+/, "");
        const maximum = 307445734561 - Math.ceil(Date.now() / 60000);
        if (!/^[0-9]+$/.test(input) || value.length > 12 || Number(value) < 1 || Number(value) > maximum) {
            validationError = "Enter whole minutes between 1 and " + maximum + ".";
            minutes.forceActiveFocus();
            return;
        }
        validationError = "";
        controller.activate("reminder.create", value, message.text);
    }
    function confirmClear() {
        if (!confirming || controller.busy)
            return;
        confirming = false;
        controller.activate("reminder.clear", "", "", true);
    }

    component Field: Controls.TextField {
        color: Style.foreground
        placeholderTextColor: Style.secondary
        font.pixelSize: Style.primarySize
        selectByMouse: true
        padding: Style.compactSpacing
        leftPadding: Style.innerInset
        rightPadding: Style.innerInset
        implicitHeight: 36
        background: Rectangle {
            radius: Style.popupInnerRadius * root.cornerScale
            color: PopupStyle.buttonColor(parent.enabled, false, parent.activeFocus, false, PopupStyle.buttonFillOpacity)
        }
    }
    ContentEntrance {
        id: taskEntrance
        objectName: "reminderTaskEntrance"
        animationsEnabled: root.animationsEnabled
        active: root.visible && root.enabled
        revision: root.confirming
    }
    ContentEntrance {
        id: customEntrance
        objectName: "reminderCustomEntrance"
        animationsEnabled: root.animationsEnabled
        active: root.visible && root.enabled
        revision: root.customDuration
    }
    ColumnLayout {
        id: content
        opacity: taskEntrance.amount
        width: root.width
        spacing: 8
        Controls.Label {
            text: "Reminder"
            color: Style.foreground
            font.pixelSize: Style.popupTitleSize
            font.bold: true
        }
        ColumnLayout {
            visible: !root.confirming
            Layout.fillWidth: true
            spacing: 8
            Controls.Label {
                text: "Duration"
                color: Style.secondary
                font.pixelSize: Style.secondarySize
            }
            PopupActionRow {
                id: duration
                cornerRadius: Style.popupInnerRadius * root.cornerScale
                animationsEnabled: root.animationsEnabled
                Layout.fillWidth: true
                text: root.durations[root.selectedDuration].label
                Accessible.name: "Reminder duration: " + text
                disclosure: true
                expanded: dropdown.visible
                Keys.onDownPressed: dropdown.open()
                Keys.onReturnPressed: dropdown.open()
                Keys.onEnterPressed: dropdown.open()
                onClicked: dropdown.visible ? dropdown.close() : dropdown.open()
                trailingComponent: Component {
                    Text {
                        text: dropdown.visible ? "▴" : "▾"
                        color: Style.foreground
                    }
                }
            }
            Field {
                id: minutes
                opacity: customEntrance.amount
                visible: root.customDuration
                Layout.fillWidth: true
                placeholderText: "Minutes from now"
                Accessible.name: "Minutes from now"
                inputMethodHints: Qt.ImhDigitsOnly
                onAccepted: root.create()
            }
            Controls.Label {
                text: "Message (optional)"
                color: Style.secondary
                font.pixelSize: Style.secondarySize
            }
            Field {
                id: message
                Layout.fillWidth: true
                placeholderText: "Reminder message"
                Accessible.name: "Reminder message (optional)"
                onAccepted: root.create()
            }
            PopupActionRow {
                animationsEnabled: root.animationsEnabled
                cornerRadius: Style.popupInnerRadius * root.cornerScale
                Layout.fillWidth: true
                text: Actions.get("reminder.create").label
                enabled: !root.controller.busy
                onClicked: root.create()
            }
            PopupActionRow {
                animationsEnabled: root.animationsEnabled
                objectName: "showReminders"
                cornerRadius: Style.popupInnerRadius * root.cornerScale
                Layout.fillWidth: true
                text: Actions.get("reminder.list").label
                enabled: !root.controller.busy
                onClicked: root.controller.activate("reminder.list", "", "")
            }
            PopupActionRow {
                id: clear
                cornerRadius: Style.popupInnerRadius * root.cornerScale
                animationsEnabled: root.animationsEnabled
                objectName: "clearReminders"
                Layout.fillWidth: true
                text: Actions.get("reminder.clear").label
                enabled: !root.controller.busy
                onClicked: root.requestClear()
            }
        }
        ColumnLayout {
            visible: root.confirming
            Layout.fillWidth: true
            Controls.Label {
                Layout.fillWidth: true
                text: Actions.get("reminder.clear").confirmation
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: Style.foreground
            }
            PopupActionRow {
                id: cancel
                cornerRadius: Style.popupInnerRadius * root.cornerScale
                animationsEnabled: root.animationsEnabled
                Layout.fillWidth: true
                text: "Cancel"
                onClicked: root.cancelConfirmation()
            }
            PopupActionRow {
                animationsEnabled: root.animationsEnabled
                objectName: "confirmClearReminders"
                cornerRadius: Style.popupInnerRadius * root.cornerScale
                Layout.fillWidth: true
                text: "Clear all reminders"
                enabled: !root.controller.busy
                onClicked: root.confirmClear()
            }
        }
        Controls.Label {
            Layout.fillWidth: true
            visible: text !== ""
            text: root.validationError || root.controller.errorText || root.controller.successText
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: Style.secondary
            font.pixelSize: Style.secondarySize
        }
    }
    FloatingDropdown {
        id: dropdown
        animationsEnabled: root.animationsEnabled
        trigger: duration
        host: root.popupHost
        onOpened: {
            choices.currentIndex = root.selectedDuration;
            choices.forceActiveFocus(Qt.PopupFocusReason);
        }
        contentItem: ListView {
            id: choices
            objectName: "reminder.durations"
            implicitHeight: Math.min(count, Style.popupChoiceVisibleRows) * Style.popupChoiceRowHeight
            clip: true
            model: root.durations
            boundsBehavior: Flickable.StopAtBounds
            keyNavigationEnabled: true
            keyNavigationWraps: true
            highlightMoveDuration: 0
            onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
            Controls.ScrollBar.vertical: PopupScrollIndicator {
                view: choices
            }
            function choose(index) {
                root.selectedDuration = index;
                root.validationError = "";
                dropdown.close();
                if (root.customDuration)
                    minutes.forceActiveFocus(Qt.TabFocusReason);
            }
            Keys.onReturnPressed: choose(currentIndex)
            Keys.onEnterPressed: choose(currentIndex)
            Keys.onSpacePressed: choose(currentIndex)
            Keys.onEscapePressed: dropdown.close()
            delegate: PopupActionRow {
                id: candidate
                animationsEnabled: root.animationsEnabled
                required property var modelData
                required property int index
                width: choices.width
                height: Style.popupChoiceRowHeight
                text: modelData.label
                grouped: true
                focusPolicy: Qt.NoFocus
                background: Rectangle {
                    color: !candidate.enabled || choices.currentIndex === candidate.index ? PopupStyle.buttonColor(candidate.enabled, candidate.down, choices.currentIndex === candidate.index, candidate.hovered, PopupStyle.buttonFillOpacity) : candidate.pointerMotion.mix(PopupStyle.buttonFill, PopupStyle.buttonHover, PopupStyle.buttonPressed)
                }
                onClicked: choices.choose(index)
            }
        }
    }
}

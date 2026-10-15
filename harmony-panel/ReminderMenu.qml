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
    property alias selectedDuration: duration.currentIndex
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
    readonly property Item dropdownSurface: duration.dropdownSurface
    readonly property PopupOverflow overflow: header.loadedOverflow as PopupOverflow
    readonly property Item overflowSurface: overflow.dropdownSurface
    readonly property alias durationDropdown: duration.dropdown
    readonly property alias durationButton: duration.field
    readonly property alias durationSelector: duration
    property real confirmationHeight: 0
    property real confirmationClearance: 0
    signal dismissed
    Keys.onEscapePressed: {
        if (confirming)
            cancelConfirmation();
        else
            dismissed();
    }
    readonly property alias minutesInput: minutes
    readonly property alias messageInput: message
    readonly property alias cancelButton: cancel
    implicitHeight: confirming ? Math.max(confirmationHeight, content.implicitHeight) : content.implicitHeight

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
        duration.field.forceActiveFocus(Qt.TabFocusReason);
    }
    function closeDropdown() {
        duration.closeDropdown();
        overflow.closeDropdown();
    }
    function cancelConfirmation() {
        confirming = false;
        overflow.forceActiveFocus(Qt.TabFocusReason);
    }
    function requestClear() {
        if (controller.busy)
            return;
        confirmationHeight = height;
        const menu = overflow.menuContent;
        confirmationClearance = menu.mapToItem(root, 0, menu.height).y + Style.spaceRelated;
        closeDropdown();
        confirming = true;
        cancel.forceActiveFocus(Qt.TabFocusReason);
    }
    function create() {
        if (controller.busy || duration.dropdown.visible || confirming)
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
        spacing: Style.spaceGroup
        CompactPopupTitle {
            id: header
            objectName: "reminderHeader"
            Layout.fillWidth: true
            title: "Reminder"
            overflowComponent: Component {
                PopupOverflow {
                    objectName: "reminderOverflow"
                    popupHost: root.popupHost
                    animationsEnabled: root.animationsEnabled
                    cornerScale: root.cornerScale
                    visible: !root.confirming
                    actions: [
                        {
                            text: Actions.get("reminder.clear").label,
                            objectName: "clearReminders",
                            enabled: !root.controller.busy,
                            action: () => root.requestClear()
                        }
                    ]
                }
            }
        }
        ColumnLayout {
            id: form
            visible: !root.confirming
            Layout.fillWidth: true
            spacing: Style.spaceGroup
            PopupSelector {
                id: duration
                objectName: "reminderDuration"
                cornerScale: root.cornerScale
                animationsEnabled: root.animationsEnabled
                Layout.fillWidth: true
                label: "Remind me in"
                model: root.durations
                commit: "draft"
                popupHost: root.popupHost
                choiceList.objectName: "reminder.durations"
                choiceList.implicitHeight: choiceList.count * Style.popupChoiceRowHeight
                onChosen: {
                    root.validationError = "";
                    if (root.customDuration)
                        minutes.forceActiveFocus(Qt.TabFocusReason);
                }
            }
            ColumnLayout {
                visible: root.customDuration
                Layout.fillWidth: true
                spacing: Style.spaceAttached
                opacity: customEntrance.amount
                Controls.Label {
                    text: "Minutes from now"
                    color: Style.secondary
                    font.pixelSize: Style.quietSize
                }
                Field {
                    id: minutes
                    Layout.fillWidth: true
                    placeholderText: "Minutes from now"
                    Accessible.name: "Minutes from now"
                    inputMethodHints: Qt.ImhDigitsOnly
                    onAccepted: root.create()
                }
                Controls.Label {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: root.validationError
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: Style.secondary
                    font.pixelSize: Style.quietSize
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Style.spaceAttached
                Controls.Label {
                    text: "Message (optional)"
                    color: Style.secondary
                    font.pixelSize: Style.quietSize
                }
                Field {
                    id: message
                    Layout.fillWidth: true
                    placeholderText: "Reminder message"
                    Accessible.name: "Reminder message (optional)"
                    onAccepted: root.create()
                }
            }
            RowLayout {
                objectName: "reminderActions"
                Layout.fillWidth: true
                spacing: Style.spaceRelated
                PopupCommand {
                    objectName: "setReminder"
                    animationsEnabled: root.animationsEnabled
                    cornerScale: root.cornerScale
                    tier: "priority"
                    text: Actions.get("reminder.create").label
                    pending: root.controller.busy && root.controller.currentAction === "reminder.create"
                    pendingText: "Setting…"
                    onClicked: root.create()
                }
                Item {
                    Layout.fillWidth: true
                }
                PopupCommand {
                    animationsEnabled: root.animationsEnabled
                    objectName: "showReminders"
                    cornerScale: root.cornerScale
                    tier: "quiet"
                    text: Actions.get("reminder.list").label
                    implicitWidth: label.implicitWidth
                    onClicked: if (!root.controller.busy)
                        root.controller.activate("reminder.list", "", "")
                }
            }
        }
        ColumnLayout {
            id: confirmation
            visible: root.confirming
            Layout.fillWidth: true
            spacing: Style.spaceGroup
            Controls.Label {
                id: question
                objectName: "reminderClearQuestion"
                Layout.fillWidth: true
                text: Actions.get("reminder.clear").confirmation
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: Style.foreground
                font.pixelSize: Style.contentSize
            }
            RowLayout {
                objectName: "reminderClearPair"
                Layout.topMargin: Math.max(0, root.confirmationClearance - confirmation.y - question.height - Style.spaceGroup)
                spacing: Style.spaceRelated
                PopupCommand {
                    id: cancel
                    cornerScale: root.cornerScale
                    animationsEnabled: root.animationsEnabled
                    tier: "quiet"
                    text: "Cancel"
                    onClicked: root.cancelConfirmation()
                }
                PopupCommand {
                    id: confirm
                    animationsEnabled: root.animationsEnabled
                    objectName: "confirmClearReminders"
                    cornerScale: root.cornerScale
                    text: "Clear all"
                    onClicked: root.confirmClear()
                }
            }
        }
        Controls.Label {
            Layout.fillWidth: true
            visible: text !== ""
            text: root.controller.errorText || root.controller.successText
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: Style.secondary
            font.pixelSize: Style.secondarySize
        }
    }
    PopupFocusGroup {
        members: [cancel, confirm]
        axis: "horizontal"
        tabWalk: true
    }
}

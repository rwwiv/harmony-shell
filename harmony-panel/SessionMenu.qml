pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "components"
import "components/PanelStyle.js" as Style

Controls.Control {
    id: root
    property bool animationsEnabled: true
    required property var controller
    property string pendingId: ""
    property string confirmation: ""
    property bool keyboardInput: false
    signal actionAccepted
    signal confirmationAccepted
    implicitWidth: Style.contentWidth
    implicitHeight: contents.implicitHeight
    padding: 0

    function reset() {
        keyboardInput = false;
        pendingId = "";
        cancel();
        controller.refresh();
        taskEntrance.settle();
    }
    function actionButtons() {
        const buttons = [];
        for (let i = 0; i < groups.count; i++) {
            const group = groups.itemAt(i) as SessionGroup;
            const rows = group.rows;
            for (let j = 0; j < rows.count; j++)
                buttons.push(rows.itemAt(j));
        }
        return buttons;
    }
    function cancel(reason = Qt.OtherFocusReason) {
        const previous = actionButtons().find(button => button.objectName === pendingId);
        pendingId = "";
        confirmation = "";
        if (previous && previous.enabled)
            previous.forceActiveFocus(reason);
        else
            forceActiveFocus(reason);
    }
    function choose(row, reason = Qt.OtherFocusReason) {
        if (!row.available || controller.busy || controller.checking)
            return;
        if (row.confirmation) {
            pendingId = row.id;
            confirmation = row.confirmation;
            cancelButton.forceActiveFocus(reason);
        } else if (controller.activate(row.id, false)) {
            actionAccepted();
        }
    }
    function navigate(event) {
        const backwards = event.key === Qt.Key_Up || event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier));
        if (!backwards && ![Qt.Key_Down, Qt.Key_Tab, Qt.Key_Home, Qt.Key_End].includes(event.key))
            return false;
        keyboardInput = true;
        const buttons = (pendingId ? [cancelButton, confirmButton] : actionButtons()).filter(button => button.visible && button.enabled);
        if (buttons.length) {
            const current = buttons.findIndex(button => button.activeFocus);
            let index;
            if (event.key === Qt.Key_Home)
                index = 0;
            else if (event.key === Qt.Key_End)
                index = buttons.length - 1;
            else if (current < 0)
                index = backwards ? buttons.length - 1 : 0;
            else
                index = (current + (backwards ? -1 : 1) + buttons.length) % buttons.length;
            buttons[index].forceActiveFocus(backwards ? Qt.BacktabFocusReason : Qt.TabFocusReason);
        }
        event.accepted = true;
        return true;
    }
    function buttonKey(event) {
        if (event.isAutoRepeat && [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) {
            event.accepted = true;
            return;
        }
        if (navigate(event))
            return;
        if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key))
            keyboardInput = true;
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            event.accepted = true;
            const buttons = pendingId ? [cancelButton, confirmButton] : actionButtons();
            const button = buttons.find(button => button.activeFocus);
            if (!event.isAutoRepeat && button && button.enabled)
                button.clicked();
        }
    }
    Keys.onPressed: event => buttonKey(event)
    Keys.onEscapePressed: event => {
        if (pendingId) {
            keyboardInput = true;
            cancel(Qt.TabFocusReason);
            event.accepted = true;
        } else {
            event.accepted = false;
        }
    }
    PointHandler {
        acceptedButtons: Qt.AllButtons
        onActiveChanged: {
            if (active)
                root.keyboardInput = false;
        }
    }
    component SessionGroup: Item {
        required property Repeater rows
    }
    ContentEntrance {
        id: taskEntrance
        objectName: "sessionTaskEntrance"
        animationsEnabled: root.animationsEnabled
        active: root.visible && root.enabled
        revision: root.pendingId
    }
    contentItem: Column {
        id: contents
        opacity: taskEntrance.amount
        // Label descent adds roughly 4px to the visible ink-to-command gap.
        spacing: 8
        Controls.Label {
            objectName: "sessionHeader"
            width: parent.width
            visible: !!root.pendingId
            text: root.confirmation
            textFormat: Text.PlainText
            font.pixelSize: Style.popupTitleSize
            font.bold: true
            color: PopupStyle.foreground
            wrapMode: Text.Wrap
        }
        Column {
            width: parent.width
            visible: !root.pendingId
            enabled: visible
            spacing: 0
            Repeater {
                id: groups
                model: [["session.lock", "session.suspend"], ["session.logout", "session.restart", "session.shutdown"]]
                SessionGroup {
                    id: group
                    required property var modelData
                    required property int index
                    rows: rowRepeater
                    width: parent.width
                    implicitHeight: groupRows.y + groupRows.implicitHeight
                    Rectangle {
                        objectName: group.index > 0 ? "sessionGroupSeparator" : ""
                        visible: group.index > 0
                        x: Style.innerInset
                        y: (groupRows.y - height) / 2
                        width: parent.width - 2 * Style.innerInset
                        height: 1
                        color: PopupStyle.popupEdge
                    }
                    Row {
                        id: groupRows
                        readonly property real commandHeight: {
                            let height = group.index === 0 ? Style.sessionCommandHeight : Style.sessionPrimaryCommandHeight;
                            for (let i = 0; i < rowRepeater.count; i++) {
                                const row = rowRepeater.itemAt(i);
                                if (row)
                                    height = Math.max(height, row.implicitHeight);
                            }
                            return height;
                        }
                        y: group.index > 0 ? 4 * Style.compactSpacing + 1 : 0
                        width: parent.width
                        spacing: 8
                        Repeater {
                            id: rowRepeater
                            model: group.modelData.map(id => root.controller.rows.find(row => row.id === id)).filter(Boolean)
                            SessionActionRow {
                                id: actionButton
                                animationsEnabled: root.animationsEnabled
                                required property var modelData
                                width: (groupRows.width - (group.modelData.length - 1) * groupRows.spacing) / group.modelData.length
                                height: groupRows.commandHeight
                                actionId: modelData.id
                                stackedIcon: group.index > 0
                                grouped: false
                                objectName: modelData.id
                                text: modelData.text
                                enabled: modelData.available && !root.controller.busy && !root.controller.checking
                                Accessible.description: modelData.unavailableReason || modelData.confirmation
                                onClicked: root.choose(modelData, root.keyboardInput ? Qt.TabFocusReason : Qt.OtherFocusReason)
                                // Resolve modality before the inherited Return handler dispatches.
                                Keys.forwardTo: [root]
                            }
                        }
                    }
                }
            }
        }
        Row {
            width: parent.width
            visible: !!root.pendingId
            enabled: visible
            spacing: 8
            SessionActionRow {
                id: cancelButton
                animationsEnabled: root.animationsEnabled
                objectName: "sessionCancel"
                width: (parent.width - parent.spacing) / 2
                height: Math.max(44, cancelButton.implicitHeight, confirmButton.implicitHeight)
                text: "Cancel"
                onClicked: root.cancel(root.keyboardInput ? Qt.TabFocusReason : Qt.OtherFocusReason)
                Keys.forwardTo: [root]
            }
            SessionActionRow {
                id: confirmButton
                animationsEnabled: root.animationsEnabled
                objectName: "sessionConfirm"
                width: (parent.width - parent.spacing) / 2
                height: Math.max(44, cancelButton.implicitHeight, confirmButton.implicitHeight)
                text: root.controller.rows.find(row => row.id === root.pendingId)?.text || "Confirm"
                enabled: !root.controller.busy && !root.controller.checking
                Keys.forwardTo: [root]
                onClicked: {
                    const id = root.pendingId;
                    if (!id || root.controller.busy || root.controller.checking)
                        return;
                    root.cancel(root.keyboardInput ? Qt.TabFocusReason : Qt.OtherFocusReason);
                    if (root.controller.activate(id, true)) {
                        root.actionAccepted();
                        root.confirmationAccepted();
                    }
                }
            }
        }
        SelectableLabel {
            width: parent.width
            visible: !!root.controller.errorText
            text: root.controller.errorText
            textFormat: Text.PlainText
            color: PopupStyle.error
            font.pixelSize: Style.secondarySize
            wrapMode: Text.Wrap
        }
    }
}

pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import QtQml.Models
import "components"
import "components/PanelStyle.js" as Style

Controls.Control {
    id: root
    property bool animationsEnabled: true
    required property var controller
    property string pendingId: ""
    property string confirmation: ""
    // Don't let hover move item focus off Cancel or the restored action.
    property bool keyboardConfirmationFocus: false
    property bool keyboardInput: false
    property string activeId: ""
    readonly property real restHeight: restContents.implicitHeight + topPadding + bottomPadding
    readonly property string progressiveVerb: activeId === "session.suspend" ? "Going to sleep…" : "Locking…"
    property var confirmationTriggers: []
    property var confirmationAncestors: []
    property int clearanceRevision: 0
    readonly property bool confirmationGuarded: {
        // Ancestor movement includes the frame's asynchronous focus reveal.
        const revision = clearanceRevision;
        const geometry = confirmationPair.y + confirmButton.height;
        if (!pendingId || !confirmationGuard.running)
            return false;
        const verb = confirmButton.mapToItem(null, Qt.rect(0, 0, confirmButton.width, confirmButton.height));
        return confirmationTriggers.some(rect => verb.x < rect.x + rect.width && verb.x + verb.width > rect.x && verb.y < rect.y + rect.height && verb.y + verb.height > rect.y);
    }
    signal actionAccepted
    signal confirmationAccepted
    implicitWidth: Math.max(Style.contentWidth, restContents.implicitWidth)
    implicitHeight: contents.implicitHeight + topPadding + bottomPadding
    Accessible.name: "Session"
    Accessible.role: Accessible.Dialog
    padding: 0
    // The frame clips scrolling at the content edge; reserve the ring's outset.
    topPadding: Style.focusRingOffset + Style.focusRingWidth
    bottomPadding: topPadding

    function reset() {
        keyboardInput = false;
        if (!controller.busy)
            activeId = "";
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
        keyboardConfirmationFocus = !!previous && reason === Qt.TabFocusReason;
        pendingId = "";
        confirmation = "";
        confirmationGuard.stop();
        if (previous && previous.enabled)
            previous.forceActiveFocus(reason);
        else
            focusRoot(reason);
    }
    function focusRoot(reason) {
        const focused = actionButtons().find(button => button.activeFocus);
        if (focused)
            focused.focus = false;
        forceActiveFocus(reason);
    }
    function choose(row, reason = Qt.OtherFocusReason) {
        if (!row.available || controller.busy)
            return;
        if (row.confirmation) {
            confirmationTriggers = actionButtons().filter(button => button.modelData.confirmation).map(button => button.mapToItem(null, Qt.rect(0, 0, button.width, button.height)));
            const ancestors = [];
            for (let item = root; item; item = item.parent)
                ancestors.push(item);
            confirmationAncestors = ancestors;
            keyboardConfirmationFocus = reason === Qt.TabFocusReason;
            focusRoot(reason);
            pendingId = row.id;
            confirmation = row.confirmation;
            confirmationGuard.restart();
            cancelButton.forceActiveFocus(reason);
        } else {
            activeId = row.id;
            if (controller.activate(row.id, false))
                actionAccepted();
        }
    }
    function navigate(event) {
        if (!pendingId) {
            const keys = [Qt.Key_Up, Qt.Key_Down, Qt.Key_Left, Qt.Key_Right, Qt.Key_Tab, Qt.Key_Backtab, Qt.Key_Home, Qt.Key_End];
            if (!keys.includes(event.key))
                return false;
            if (!actionButtons().some(button => button.activeFocus)) {
                const backwards = event.key === Qt.Key_Up || event.key === Qt.Key_Left || event.key === Qt.Key_Backtab || event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier) || event.key === Qt.Key_End;
                restFocus.focusMember(backwards ? restFocus.members.length - 1 : 0, Qt.TabFocusReason);
                keyboardInput = true;
                event.accepted = true;
                return true;
            }
            return false;
        }
        const backwards = event.key === Qt.Key_Up || event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier));
        if (!backwards && ![Qt.Key_Down, Qt.Key_Left, Qt.Key_Right, Qt.Key_Tab, Qt.Key_Home, Qt.Key_End].includes(event.key))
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
        const activationKey = [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key);
        if (activationKey) {
            keyboardInput = true;
            const focused = (pendingId ? [cancelButton, confirmButton] : actionButtons()).find(button => button.activeFocus);
            if (focused)
                focused.focusReason = Qt.TabFocusReason;
        }
        if (event.isAutoRepeat && activationKey) {
            event.accepted = true;
            return;
        }
        if (activationKey && (confirmationGuarded || !pendingId && controller.busy)) {
            event.accepted = true;
            return;
        }
        if (navigate(event))
            return;
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            event.accepted = true;
            const buttons = pendingId ? [cancelButton, confirmButton] : actionButtons();
            const button = buttons.find(button => button.activeFocus);
            if (!event.isAutoRepeat && button && button.enabled) {
                button.clicked();
            }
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
            if (!active)
                return;
            root.keyboardInput = false;
            if (!root.pendingId)
                root.keyboardConfirmationFocus = false;
        }
    }
    component SessionGroup: Item {
        required property Repeater rows
    }
    Timer {
        id: confirmationGuard
        // The global exposes styleHints as QObject in Qt's lint metadata.
        readonly property var platformHints: Qt.styleHints
        interval: platformHints.mouseDoubleClickInterval
    }
    Instantiator {
        model: root.confirmationAncestors
        delegate: Connections {
            required property Item modelData
            target: modelData
            function onXChanged() {
                root.clearanceRevision++;
            }
            function onYChanged() {
                root.clearanceRevision++;
            }
            function onWidthChanged() {
                root.clearanceRevision++;
            }
            function onHeightChanged() {
                root.clearanceRevision++;
            }
        }
    }
    PopupPending {
        id: busyPaint
        animationsEnabled: root.animationsEnabled
        pending: root.controller.busy
    }
    PopupFocusGroup {
        id: restFocus
        objectName: "sessionFocusGroup"
        members: root.pendingId ? [] : root.actionButtons()
        axis: "horizontal"
        wrap: true
        onlyStop: true
        onNavigationKey: {
            root.keyboardInput = true;
            const current = currentMember as SessionActionRow;
            if (current && current.activeFocus)
                current.focusReason = Qt.TabFocusReason;
        }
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
        Row {
            id: restContents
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
                    // A divider with 16px either side separates the groups.
                    readonly property real lead: index > 0 ? 4 * Style.compactSpacing + 1 : 0
                    implicitWidth: lead + groupRows.implicitWidth
                    implicitHeight: groupRows.implicitHeight
                    width: implicitWidth
                    height: implicitHeight
                    Rectangle {
                        objectName: group.index > 0 ? "sessionGroupSeparator" : ""
                        visible: group.index > 0
                        x: (group.lead - width) / 2
                        y: 0
                        width: 1
                        height: parent.height
                        color: PopupStyle.popupEdge
                    }
                    Row {
                        id: groupRows
                        readonly property real commandHeight: {
                            let height = Style.sessionTileHeight;
                            for (let i = 0; i < rowRepeater.count; i++) {
                                const row = rowRepeater.itemAt(i);
                                if (row)
                                    height = Math.max(height, row.implicitHeight);
                            }
                            return height;
                        }
                        x: group.lead
                        spacing: Style.sessionTileGap
                        Repeater {
                            id: rowRepeater
                            model: group.modelData.map(id => root.controller.rows.find(row => row.id === id)).filter(Boolean)
                            SessionActionRow {
                                id: actionButton
                                animationsEnabled: root.animationsEnabled
                                required property var modelData
                                tile: true
                                destructive: actionId === "session.shutdown"
                                height: groupRows.commandHeight
                                actionId: modelData.id
                                objectName: modelData.id
                                // A pending tile reads only an ellipsis; the verb stays in its description.
                                text: pending && busyPaint.marked ? "…" : modelData.text
                                Accessible.name: modelData.text
                                pending: root.controller.busy && root.activeId === actionId
                                blocked: !modelData.available || root.controller.busy && busyPaint.marked && !pending
                                refusesPresses: !modelData.available || root.controller.busy
                                Accessible.description: pending && !busyPaint.marked ? "Pending" : root.controller.busy && busyPaint.marked ? root.progressiveVerb : modelData.unavailableReason || (modelData.confirmation ? "Asks to confirm" : "")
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
            id: confirmationPair
            width: parent.width
            visible: !!root.pendingId
            enabled: visible
            spacing: 8
            SessionActionRow {
                id: cancelButton
                animationsEnabled: root.animationsEnabled
                objectName: "sessionCancel"
                width: (parent.width - parent.spacing) / 2
                height: Math.max(Style.popupButtonHeight, cancelButton.implicitHeight, confirmButton.implicitHeight)
                text: "Cancel"
                refusesPresses: root.confirmationGuarded
                onClicked: if (!root.confirmationGuarded)
                    root.cancel(root.keyboardInput ? Qt.TabFocusReason : Qt.OtherFocusReason)
                Keys.forwardTo: [root]
            }
            SessionActionRow {
                id: confirmButton
                animationsEnabled: root.animationsEnabled
                objectName: "sessionConfirm"
                width: (parent.width - parent.spacing) / 2
                height: Math.max(Style.popupButtonHeight, cancelButton.implicitHeight, confirmButton.implicitHeight)
                text: root.controller.rows.find(row => row.id === root.pendingId)?.text || "Confirm"
                enabled: !root.controller.busy
                refusesPresses: root.confirmationGuarded
                Keys.forwardTo: [root]
                onClicked: {
                    const id = root.pendingId;
                    if (!id || root.controller.busy || root.confirmationGuarded)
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
            objectName: "sessionFailure"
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

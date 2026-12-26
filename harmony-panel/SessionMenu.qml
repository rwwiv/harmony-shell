pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import QtQuick.Layouts
import "components"
import "components/PanelStyle.js" as Style

Controls.Control {
    id: root
    font.family: PopupStyle.fontFamily
    property var adwaita: null
    readonly property bool vertical: compact || !!adwaita
    property bool animationsEnabled: true
    property bool compact: false
    property var confirmationHost: null
    property var confirmationScreen: null
    // Keep the current view painted while screenshot selection owns input.
    property bool actionsAvailable: true
    required property var controller
    property string pendingId: ""
    // Don't let hover move item focus off the restored action.
    property bool keyboardConfirmationFocus: false
    property bool keyboardInput: false
    property string activeId: ""
    readonly property real restHeight: restContents.implicitHeight + topPadding + bottomPadding
    readonly property string progressiveVerb: activeId === "session.suspend" ? "Going to sleep…" : "Locking…"
    signal actionAccepted
    signal confirmationAccepted
    implicitWidth: compact ? 216 : adwaita ? 248 : Math.max(Style.contentWidth, restContents.implicitWidth)
    implicitHeight: contents.implicitHeight + topPadding + bottomPadding
    Accessible.name: "Session"
    Accessible.role: Accessible.Dialog
    padding: 0
    // The frame clips scrolling at the content edge; reserve the ring's outset.
    topPadding: compact ? 0 : Style.focusRingOffset + Style.focusRingWidth
    bottomPadding: topPadding

    function reset() {
        keyboardInput = false;
        if (!controller.busy)
            activeId = "";
        cancel();
        controller.refresh();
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
        if (pendingId)
            confirmationHost?.cancelFor(root, true, reason);
    }
    function canConfirm(id) {
        return !!id && visible && enabled && actionsAvailable && !controller.busy && pendingId === id
            && controller.rows.some(row => row.id === id && row.available && !!row.confirmation);
    }
    function finishConfirmation(id, confirmed, restoreFocus, reason) {
        const admitted = confirmed && canConfirm(id);
        const previous = actionButtons().find(button => button.objectName === id);
        pendingId = "";
        if (admitted && controller.activate(id, true)) {
            actionAccepted();
            confirmationAccepted();
            return;
        }
        if (restoreFocus && visible && enabled) {
            keyboardConfirmationFocus = !!previous && reason === Qt.TabFocusReason;
            if (previous?.enabled)
                previous.forceActiveFocus(reason);
            else
                focusRoot(reason);
        }
    }
    function focusRoot(reason) {
        const focused = actionButtons().find(button => button.activeFocus);
        if (focused)
            focused.focus = false;
        forceActiveFocus(reason);
    }
    function choose(row, reason = Qt.OtherFocusReason) {
        if (!actionsAvailable || !row.available || controller.busy || pendingId || confirmationHost?.blocking)
            return;
        if (row.confirmation) {
            if (confirmationHost?.openFor(root, confirmationScreen, row, reason))
                pendingId = row.id;
        } else {
            activeId = row.id;
            if (controller.activate(row.id, false))
                actionAccepted();
        }
    }
    function navigate(event) {
        const keys = [Qt.Key_Up, Qt.Key_Down, Qt.Key_Left, Qt.Key_Right, Qt.Key_Tab, Qt.Key_Backtab, Qt.Key_Home, Qt.Key_End];
        if (!keys.includes(event.key) || actionButtons().some(button => button.activeFocus))
            return false;
        const backwards = event.key === Qt.Key_Up || event.key === Qt.Key_Left || event.key === Qt.Key_Backtab || event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier) || event.key === Qt.Key_End;
        restFocus.focusMember(backwards ? restFocus.members.length - 1 : 0, Qt.TabFocusReason);
        keyboardInput = true;
        event.accepted = true;
        return true;
    }
    function buttonKey(event) {
        const activationKey = [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key);
        if (activationKey) {
            keyboardInput = true;
            const focused = actionButtons().find(button => button.activeFocus);
            if (focused)
                focused.focusReason = Qt.TabFocusReason;
        }
        if (event.isAutoRepeat && activationKey) {
            event.accepted = true;
            return;
        }
        if (activationKey && (!actionsAvailable || controller.busy || confirmationHost?.blocking)) {
            event.accepted = true;
            return;
        }
        if (navigate(event))
            return;
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            event.accepted = true;
            const button = actionButtons().find(button => button.activeFocus);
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
    onVisibleChanged: if (!visible && pendingId)
        confirmationHost?.cancelFor(root, false)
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
    PopupPending {
        id: busyPaint
        animationsEnabled: root.animationsEnabled
        pending: root.controller.busy
    }
    PopupFocusGroup {
        id: restFocus
        objectName: "sessionFocusGroup"
        members: root.actionButtons()
        axis: root.vertical ? "vertical" : "horizontal"
        wrap: true
        onlyStop: true
        onNavigationKey: {
            root.keyboardInput = true;
            const current = currentMember as PopupCommand;
            if (current && current.activeFocus)
                current.focusReason = Qt.TabFocusReason;
        }
    }
    contentItem: Column {
        id: contents
        spacing: Style.spaceRelated
        GridLayout {
            id: restContents
            width: root.vertical ? parent.width : implicitWidth
            columns: root.vertical ? 1 : 2
            rowSpacing: 0
            columnSpacing: 0
            Repeater {
                id: groups
                model: [["session.lock", "session.suspend"], ["session.logout", "session.restart", "session.shutdown"]]
                SessionGroup {
                    id: group
                    required property var modelData
                    required property int index
                    rows: rowRepeater
                    readonly property real lead: index > 0 ? ((root.adwaita || root.compact ? 2 : 4) * Style.compactSpacing + 1) : 0
                    implicitWidth: (root.vertical ? 0 : lead) + groupRows.implicitWidth
                    implicitHeight: (root.vertical ? lead : 0) + groupRows.implicitHeight
                    Layout.fillWidth: root.vertical
                    Rectangle {
                        objectName: group.index > 0 ? "sessionGroupSeparator" : ""
                        visible: group.index > 0
                        x: root.adwaita ? Style.spaceRelated : root.compact ? 0 : (group.lead - width) / 2
                        y: root.vertical ? (group.lead - height) / 2 : 0
                        width: root.vertical ? parent.width - 2 * x : 1
                        height: root.vertical ? 1 : parent.height
                        color: root.adwaita?.separator ?? PopupStyle.popupEdge
                    }
                    GridLayout {
                        id: groupRows
                        readonly property real commandHeight: {
                            let height = root.compact ? Style.popupCommandHeight : root.adwaita ? 44 : Style.sessionTileHeight;
                            for (let i = 0; i < rowRepeater.count; i++) {
                                const row = rowRepeater.itemAt(i);
                                if (row)
                                    height = Math.max(height, row.implicitHeight);
                            }
                            return height;
                        }
                        x: root.vertical ? 0 : group.lead
                        y: root.vertical ? group.lead : 0
                        width: root.vertical ? group.width : implicitWidth
                        columns: root.vertical ? 1 : Math.max(1, rowRepeater.count)
                        rowSpacing: 0
                        columnSpacing: Style.sessionTileGap
                        Repeater {
                            id: rowRepeater
                            model: group.modelData.map(id => root.controller.rows.find(row => row.id === id)).filter(Boolean)
                            delegate: root.compact ? menuCommand : standaloneCommand
                        }
                        Component {
                            id: menuCommand
                            PopupCommand {
                                required property var modelData
                                adwaita: root.adwaita
                                objectName: modelData.id
                                Layout.fillWidth: true
                                Layout.preferredHeight: groupRows.commandHeight
                                animationsEnabled: root.animationsEnabled
                                horizontalAlignment: Text.AlignLeft
                                flat: true
                                leftPadding: root.adwaita ? 12 : 0
                                rightPadding: leftPadding
                                paintRadius: 0
                                ringInset: true
                                text: modelData.text
                                pending: !root.actionsAvailable || !modelData.available || root.controller.busy
                                pendingText: root.controller.busy && root.activeId === modelData.id ? root.progressiveVerb : ""
                                label.color: !modelData.available || root.controller.busy && busyPaint.marked && !pendingText ? root.adwaita?.disabled ?? PopupStyle.disabledText : textColor
                                Accessible.description: pendingText || modelData.unavailableReason || (modelData.confirmation ? "Asks to confirm" : "")
                                onClicked: root.choose(modelData, root.keyboardInput ? Qt.TabFocusReason : Qt.OtherFocusReason)
                                Keys.forwardTo: [root]
                            }
                        }
                        Component {
                            id: standaloneCommand
                            SessionActionRow {
                                id: actionButton
                                adwaita: root.adwaita
                                animationsEnabled: root.animationsEnabled
                                required property var modelData
                                tile: !adwaita
                                flat: !!adwaita
                                ringInset: !!adwaita
                                Layout.fillWidth: !!adwaita
                                Layout.preferredHeight: groupRows.commandHeight
                                actionId: modelData.id
                                objectName: modelData.id
                                // Tiles reserve the verb for the accessible description.
                                text: pending && busyPaint.marked ? (adwaita ? root.progressiveVerb : "…") : modelData.text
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
        SelectableLabel {
            objectName: "sessionFailure"
            width: parent.width
            visible: !!root.controller.errorText
            text: root.controller.errorText
            textFormat: Text.PlainText
            color: root.adwaita?.error ?? PopupStyle.error
            font.pixelSize: Style.secondarySize
            wrapMode: Text.Wrap
        }
    }
}

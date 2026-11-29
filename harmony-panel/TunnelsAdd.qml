pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "components"
import "components/PanelStyle.js" as Style
import "Tunnels.js" as Tunnels

Column {
    id: root
    property var controller: null
    property Item popupHost: null
    property bool animationsEnabled: true
    property string direction: ""
    property bool attempted: false
    property string submittedName: ""
    readonly property bool busy: controller?.actionBusy === true
    readonly property string effectiveDirection: direction || (local.text.startsWith("/") && remote.text.startsWith("/") ? "remote" : "local")
    readonly property Item dropdownSurface: forwarding.dropdownSurface
    readonly property var draft: ({
            name: name.text.trim(),
            host: host.text.trim(),
            local: local.text.trim(),
            remote: remote.text.trim(),
            direction: effectiveDirection
        })
    readonly property string validation: Tunnels.creationError(draft, controller?.tunnels || [])
    signal canceled
    spacing: Style.spaceRelated

    function reset() {
        name.text = "";
        host.text = "";
        local.text = "";
        remote.text = "";
        direction = "";
        attempted = false;
        submittedName = "";
        forwarding.closeDropdown();
    }
    function focusName() {
        name.field.forceActiveFocus(Qt.TabFocusReason);
    }
    function closeDropdown() {
        forwarding.closeDropdown();
    }
    function handleEscape() {
        if (!forwarding.dropdown.visible)
            return false;
        forwarding.closeDropdown();
        return true;
    }
    function submit() {
        attempted = true;
        if (validation || busy || !controller?.writable)
            return;
        submittedName = draft.name;
        if (!controller.add(draft))
            submittedName = "";
    }

    component Field: Column {
        id: entry
        required property string title
        property string hint: ""
        property alias text: input.text
        readonly property alias field: input
        spacing: Style.popupFieldLabelGap
        Controls.Label {
            x: Style.popupFieldLabelInset
            width: Math.max(0, parent.width - x)
            text: entry.title
            color: PopupStyle.secondary
            font.pixelSize: Style.quietSize
        }
        Controls.TextField {
            id: input
            width: parent.width
            implicitHeight: 36
            color: PopupStyle.foreground
            placeholderTextColor: PopupStyle.disabledText
            placeholderText: entry.hint
            font.pixelSize: Style.popupFieldTextSize
            selectByMouse: true
            readOnly: root.busy
            maximumLength: 1024
            topPadding: Style.popupButtonVerticalInset
            bottomPadding: topPadding
            leftPadding: Style.popupFieldInset
            rightPadding: Style.popupFieldInset
            Accessible.name: entry.title
            onAccepted: root.submit()
            background: Rectangle {
                color: PopupStyle.buttonFill
                radius: Style.popupButtonRadius * PopupStyle.cornerScale
                border.width: input.activeFocus ? 1 : 0
                border.color: PopupStyle.foreground
            }
        }
    }
    Field {
        id: name
        width: parent.width
        title: qsTr("Name")
        hint: qsTr("e.g. database")
        field.maximumLength: 48
    }
    Field {
        id: host
        width: parent.width
        title: qsTr("SSH host")
        hint: qsTr("user@host or SSH alias")
    }
    Row {
        width: parent.width
        spacing: Style.spaceRelated
        Field {
            id: local
            width: (parent.width - parent.spacing) / 2
            title: qsTr("Local port or socket")
            hint: "54321 or /path"
        }
        Field {
            id: remote
            width: (parent.width - parent.spacing) / 2
            title: qsTr("Remote port or socket")
            hint: "5432 or /path"
        }
    }
    PopupSelector {
        id: forwarding
        width: parent.width
        label: qsTr("Forwarding")
        popupHost: root.popupHost
        animationsEnabled: root.animationsEnabled
        model: [qsTr("Local → remote"), qsTr("Remote → local")]
        currentIndex: root.effectiveDirection === "remote" ? 1 : 0
        commit: "request"
        blocked: root.busy
        onChosen: index => root.direction = index === 1 ? "remote" : "local"
    }
    Controls.Label {
        width: parent.width
        text: root.effectiveDirection === "remote" ? qsTr("Listen on the remote host and forward to this computer.") : qsTr("Listen on this computer and forward through the SSH host.")
        font.pixelSize: Style.quietSize
        color: PopupStyle.secondary
        wrapMode: Text.Wrap
    }
    Controls.Label {
        width: parent.width
        visible: root.attempted && !!root.validation
        text: root.validation
        textFormat: Text.PlainText
        font.pixelSize: Style.quietSize
        color: PopupStyle.error
        wrapMode: Text.Wrap
    }
    Item {
        width: parent.width
        implicitHeight: formButtons.implicitHeight
        Row {
            id: formButtons
            anchors.right: parent.right
            spacing: Style.spaceRelated
            PopupCommand {
                text: qsTr("Cancel")
                flat: true
                leftPadding: Style.popupCommandInset
                rightPadding: Style.popupCommandInset
                minimumTargetHeight: Style.popupButtonHeight
                paintVerticalInset: 0
                paintRadius: Style.popupButtonRadius
                enabled: !root.busy
                animationsEnabled: root.animationsEnabled
                onClicked: root.canceled()
            }
            PopupCommand {
                text: qsTr("Add")
                pending: root.busy && !!root.submittedName
                enabled: root.controller?.writable === true
                animationsEnabled: root.animationsEnabled
                onClicked: root.submit()
            }
        }
    }
}

pragma ComponentBehavior: Bound
import QtQuick
import QtQml.Models
import QtQuick.Controls.Basic as Controls
import "components"
import "components/PanelStyle.js" as Style

Controls.Control {
    id: root
    property var controller: null
    property bool animationsEnabled: true
    readonly property real frameBottomPadding: adding || controller?.errorText || controller?.actionError ? Style.outerInset : Style.popupFooterInset
    property Item popupHost: Controls.Overlay.overlay
    property bool adding: false
    property bool motionReady: false
    property bool navigationResizing: false
    readonly property string view: adding ? "add" : "list"
    readonly property string contentTransitionKey: view
    property string contentTransitionDirection: "replace"
    readonly property Item dropdownSurface: adding ? addForm.dropdownSurface : null
    readonly property real popupRadius: Style.popupOuterRadius * PopupStyle.cornerScale
    readonly property var tunnels: controller?.tunnels || []
    PopupPending {
        id: observation
        pending: root.visible && !root.adding && root.controller?.firstRead === true && !root.tunnels.length
        delay.interval: 1000
    }
    implicitWidth: Style.contentWidth
    implicitHeight: contents.implicitHeight
    padding: 0
    onTunnelsChanged: reconcileRows()
    Component.onCompleted: {
        reconcileRows();
        motionReady = true;
    }
    function showAdd() {
        addForm.reset();
        contentTransitionDirection = "deeper";
        navigationResizing = true;
        adding = true;
        addForm.focusName();
    }
    function showList(keyboard) {
        addForm.closeDropdown();
        contentTransitionDirection = "shallower";
        navigationResizing = true;
        adding = false;
        addButton.forceActiveFocus(keyboard ? Qt.TabFocusReason : Qt.OtherFocusReason);
    }
    function reconcileRows() {
        const names = tunnels.map(tunnel => tunnel.name);
        for (let index = rowNames.count - 1; index >= 0; --index) {
            if (!names.includes(rowNames.get(index).tunnelName))
                rowNames.remove(index);
        }
        for (let index = 0; index < names.length; ++index) {
            let previous = -1;
            for (let candidate = 0; candidate < rowNames.count; ++candidate) {
                if (rowNames.get(candidate).tunnelName === names[index]) {
                    previous = candidate;
                    break;
                }
            }
            if (previous < 0)
                rowNames.insert(index, {
                    tunnelName: names[index]
                });
            else if (previous !== index)
                rowNames.move(previous, index, 1);
        }
    }
    Connections {
        target: root.controller
        function onCreated(requestId: int) {
            if (!root.adding || requestId !== addForm.submittedId)
                return;
            root.showList(false);
            addForm.reset();
        }
    }
    function reset() {
        navigationResizing = false;
        contentTransitionDirection = "replace";
        adding = false;
        addForm.reset();
        for (let i = 0; i < rows.count; ++i) {
            const row = rows.itemAt(i) as TunnelConnection;
            if (row)
                row.expanded = false;
        }
        forceActiveFocus();
    }
    function closeDropdown() {
        addForm.closeDropdown();
    }
    function handleEscape() {
        if (!adding)
            return false;
        if (!addForm.handleEscape() && !controller?.actionBusy) {
            showList(true);
        }
        return true;
    }
    ListModel {
        id: rowNames
    }
    Behavior on implicitHeight {
        enabled: root.motionReady && root.animationsEnabled && root.navigationResizing
        onEnabledChanged: if (!enabled) {
            resizeAnimation.complete();
            root.implicitHeight = Qt.binding(() => contents.implicitHeight);
        }
        NumberAnimation {
            id: resizeAnimation
            duration: Style.disclosureMotionDuration
            easing.type: Easing.InOutCubic
            onFinished: root.navigationResizing = false
        }
    }
    contentItem: Column {
        id: contents
        spacing: Style.spaceRelated
        CompactPopupTitle {
            visible: root.adding
            width: parent.width
            title: qsTr("Add tunnel")
            navigation: "back"
            navigationAnimationsEnabled: root.animationsEnabled
            backName: qsTr("Back to tunnels")
            onBackRequested: {
                if (!root.controller?.actionBusy)
                    root.showList(false);
            }
        }
        TunnelsAdd {
            id: addForm
            width: parent.width
            visible: root.adding
            controller: root.controller
            popupHost: root.popupHost
            animationsEnabled: root.animationsEnabled
            onCanceled: {
                root.showList(false);
            }
        }
        Repeater {
            id: rows
            model: rowNames
            delegate: TunnelConnection {
                required property string tunnelName
                visible: !root.adding
                width: contents.width
                tunnel: root.tunnels.find(item => item.name === tunnelName) || ({
                        name: tunnelName,
                        state: "stopped",
                        enabled: false,
                        host: "",
                        local: "",
                        remote: "",
                        direction: "local",
                        retryAt: null,
                        lastFailure: null
                    })
                controller: root.controller
                animationsEnabled: root.animationsEnabled
            }
        }
        Item {
            width: parent.width
            implicitHeight: Style.popupDeviceHeight
            visible: observation.pending
            PopupWaitingMark {
                anchors.verticalCenter: parent.verticalCenter
                visible: observation.marked
                color: PopupStyle.secondary
            }
        }
        SelectableLabel {
            width: parent.width
            visible: !root.adding && !root.tunnels.length && !root.controller?.firstRead && !root.controller?.statusError
            text: root.controller?.available ? qsTr("No saved tunnels") : qsTr("Tunnel status unavailable")
            font.pixelSize: Style.secondarySize
            color: PopupStyle.secondary
        }
        Rectangle {
            width: parent.width
            height: 1
            visible: !root.adding && root.tunnels.length > 0
            color: PopupStyle.popupEdge
        }
        PopupDetailCommand {
            id: addButton
            objectName: "addTunnel"
            x: -leftPadding
            visible: !root.adding
            enabled: root.controller?.writable === true
            animationsEnabled: root.animationsEnabled
            tier: "quiet"
            leftPadding: Style.spaceRelated
            rightPadding: leftPadding
            paintInsetX: 0
            paintRadius: Style.popupInnerRadius
            font.pixelSize: Style.primarySize
            text: qsTr("Add tunnel")
            leadingComponent: Text {
                text: "+"
                font.pixelSize: Style.identitySize
                color: addButton.textColor
                Accessible.ignored: true
            }
            onClicked: root.showAdd()
        }
        SelectableLabel {
            width: parent.width
            visible: !!text
            text: root.controller?.errorText || ""
            textFormat: Text.PlainText
            font.pixelSize: Style.quietSize
            color: PopupStyle.error
            wrapMode: Text.Wrap
        }
        SelectableLabel {
            width: parent.width
            visible: !!text
            text: root.controller?.actionError || ""
            textFormat: Text.PlainText
            font.pixelSize: Style.quietSize
            color: PopupStyle.error
            wrapMode: Text.Wrap
        }
    }
}

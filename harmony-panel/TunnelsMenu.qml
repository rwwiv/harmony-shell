pragma ComponentBehavior: Bound
import QtQuick
import QtQml.Models
import QtQuick.Controls.Basic as Controls
import "components"
import "components/PanelStyle.js" as Style
import "Tunnels.js" as Tunnels

Controls.Control {
    id: root
    property var controller: null
    property bool animationsEnabled: true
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
        header.loadedTrailing?.forceActiveFocus(keyboard ? Qt.TabFocusReason : Qt.OtherFocusReason);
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
        spacing: Style.popupGroupSpacing
        CompactPopupTitle {
            id: header
            width: parent.width
            title: root.adding ? qsTr("Add tunnel") : qsTr("Tunnels")
            navigation: root.adding ? "back" : ""
            navigationAnimationsEnabled: root.animationsEnabled
            backName: qsTr("Back to tunnels")
            onBackRequested: {
                if (!root.controller?.actionBusy)
                    root.showList(false);
            }
            status: root.adding ? "" : Tunnels.summary(root.tunnels, root.controller?.available === true)
            iconComponent: Component {
                TunnelsIcon {
                    color: PopupStyle.foreground
                }
            }
            trailingComponent: Component {
                PopupIconButton {
                    id: addButton
                    name: qsTr("Add tunnel")
                    visible: !root.adding
                    enabled: root.controller?.writable === true
                    animationsEnabled: root.animationsEnabled
                    tooltipHost: root.popupHost
                    iconComponent: Component {
                        Item {
                            implicitWidth: 16
                            implicitHeight: 16
                            Rectangle {
                                x: 7
                                y: 2
                                width: 2
                                height: 12
                                radius: 1
                                color: addButton.textColor
                            }
                            Rectangle {
                                x: 2
                                y: 7
                                width: 12
                                height: 2
                                radius: 1
                                color: addButton.textColor
                            }
                        }
                    }
                    onClicked: {
                        root.showAdd();
                    }
                }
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

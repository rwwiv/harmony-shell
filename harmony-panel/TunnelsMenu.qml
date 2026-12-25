pragma ComponentBehavior: Bound
import QtQuick
import QtQml.Models
import QtQuick.Controls.Basic as Controls
import "components"
import "components/PanelStyle.js" as Style

Controls.Control {
    id: root
    font.family: PopupStyle.fontFamily
    property var adwaita: null
    property real maximumHeight: Infinity
    readonly property int frameContentPadding: adwaita ? 18 : Style.outerInset
    property var controller: null
    property bool animationsEnabled: true
    readonly property real frameBottomPadding: adwaita || adding || controller?.errorText || controller?.actionError ? frameContentPadding : Style.popupFooterInset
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
        inventory.contentY = 0;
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
    function revealInventoryFocus() {
        const item = inventory.Window.window?.activeFocusItem;
        if (!inventory.interactive || !item)
            return;
        let ancestor = item.parent;
        while (ancestor && ancestor !== inventoryRows)
            ancestor = ancestor.parent;
        if (!ancestor)
            return;
        const top = item.mapToItem(inventoryRows, 0, 0).y;
        const bottom = top + item.height;
        const inset = edgeFade.revealInset;
        const target = top < inventory.contentY + inset ? top - inset
            : bottom > inventory.contentY + inventory.height - inset ? bottom - inventory.height + inset : inventory.contentY;
        inventory.contentY = Math.max(0, Math.min(target, inventory.contentHeight - inventory.height));
    }
    Connections {
        target: root.Window.window
        function onActiveFocusItemChanged() { root.revealInventoryFocus(); }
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
        spacing: root.adwaita ? 12 : Style.spaceRelated
        CompactPopupTitle {
            adwaita: root.adwaita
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
            objectName: "tunnelAddForm"
            adwaita: root.adwaita
            width: parent.width
            visible: root.adding
            controller: root.controller
            popupHost: root.popupHost
            animationsEnabled: root.animationsEnabled
            onCanceled: {
                root.showList(false);
            }
        }
        AdwaitaGroup {
            adwaita: root.adwaita
            visible: !root.adding && root.tunnels.length > 0
            padding: 0
            outline: adwaita?.light ? adwaita.ink(0.12) : "transparent"
            Flickable {
                id: inventory
                objectName: "tunnelInventory"
                width: parent.width
                height: implicitHeight
                // A short list can show one expanded row without scrolling its details.
                implicitHeight: Math.min(contentHeight, root.tunnels.length <= 5 ? 360 : 270, Math.max(0, root.maximumHeight
                    - addButton.height - contents.spacing
                    - (inventoryDivider.visible ? inventoryDivider.height + contents.spacing : 0)
                    - (statusError.visible ? statusError.height + contents.spacing : 0)
                    - (actionError.visible ? actionError.height + contents.spacing : 0)))
                contentHeight: inventoryRows.implicitHeight
                contentWidth: width
                clip: interactive
                interactive: contentHeight > height
                boundsBehavior: Flickable.StopAtBounds
                flickableDirection: Flickable.VerticalFlick
                Accessible.name: qsTr("Saved tunnels")
                PopupEdgeFade {
                    id: edgeFade
                    view: inventory
                    enabled: inventory.interactive
                    boundSoftwareLayer: true
                }
                TouchpadScrollController {
                    flickable: inventory
                    enabled: inventory.interactive
                }
                Controls.ScrollBar.vertical: PopupScrollIndicator {
                    adwaita: root.adwaita
                    view: inventory
                    parent: inventory
                    width: Style.spaceRelated
                }
                Column {
                    id: inventoryRows
                    width: inventory.width
                    spacing: root.adwaita ? 0 : contents.spacing
                    Repeater {
                        id: rows
                        model: rowNames
                        delegate: TunnelConnection {
                            required property string tunnelName
                            required property int index
                            adwaita: root.adwaita
                            showSeparator: index > 0
                            width: inventoryRows.width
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
                }
            }
        }
        Item {
            width: parent.width
            implicitHeight: Style.popupDeviceHeight
            visible: observation.pending
            PopupWaitingMark {
                anchors.verticalCenter: parent.verticalCenter
                visible: observation.marked
                color: root.adwaita?.secondary ?? PopupStyle.secondary
            }
        }
        SelectableLabel {
            width: parent.width
            visible: !root.adding && !root.tunnels.length && !root.controller?.firstRead && !root.controller?.statusError
            text: root.controller?.available ? qsTr("No saved tunnels") : qsTr("Tunnel status unavailable")
            font.pixelSize: Style.secondarySize
            color: root.adwaita?.secondary ?? PopupStyle.secondary
        }
        Rectangle {
            id: inventoryDivider
            width: parent.width
            height: 1
            visible: !root.adwaita && !root.adding && root.tunnels.length > 0
            color: PopupStyle.popupEdge
        }
        PopupDetailCommand {
            id: addButton
            objectName: "addTunnel"
            adwaita: root.adwaita
            x: root.adwaita ? 0 : -leftPadding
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
            id: statusError
            width: parent.width
            visible: !!text
            text: root.controller?.errorText || ""
            textFormat: Text.PlainText
            font.pixelSize: Style.quietSize
            color: root.adwaita?.error ?? PopupStyle.error
            wrapMode: Text.Wrap
        }
        SelectableLabel {
            id: actionError
            width: parent.width
            visible: !!text
            text: root.controller?.actionError || ""
            textFormat: Text.PlainText
            font.pixelSize: Style.quietSize
            color: root.adwaita?.error ?? PopupStyle.error
            wrapMode: Text.Wrap
        }
    }
}

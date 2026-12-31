pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "components"
import "components/PanelStyle.js" as Style

ColumnLayout {
    id: root
    required property var service
    required property var target
    required property bool writable
    property var adwaita: null
    property bool animationsEnabled: true
    property real cornerScale: PopupStyle.cornerScale
    property Item popupHost: Overlay.overlay
    readonly property alias selector: choice
    property int requestId: 0
    property var status: null
    property var trustChoice: null
    property string error: ""
    property bool applying: false
    spacing: Style.spaceAttached

    function zoneLabel(zone) {
        return zone ? zone[0].toUpperCase() + zone.slice(1) : "";
    }

    function focusCancel() {
        if (trustChoice !== null)
            cancel.forceActiveFocus(choice.returnReason);
    }

    function dismissTrust(reason) {
        choice.field.forceActiveFocus(reason);
        trustChoice = null;
    }

    function handleEscape(reason) {
        if (choice.dropdown.visible)
            choice.closeDropdown(reason);
        else if (trustChoice !== null)
            dismissTrust(reason);
        else
            return false;
        return true;
    }

    function dispatch(zone = null, confirmed = false) {
        if (!target || !service?.ready || service.busy)
            return;
        const operation = zone === null ? "read" : "apply";
        const message = {operation: operation, interface: target.interface, ssid: target.ssid};
        if (operation === "apply") {
            if (!writable || !status || zone === status.zone)
                return;
            Object.assign(message, {identity: status.identity, previous: status.zone,
                zone: zone, defaultZone: status.defaultZone, confirmed: confirmed});
        }
        const id = service.request(message);
        if (id) {
            applying = operation === "apply";
            requestId = id;
            error = "";
        }
    }

    function readWhenReady() {
        if (visible && !requestId && !status && !error)
            dispatch();
    }

    function reset() {
        choice.closeDropdown();
        requestId = 0;
        status = null;
        trustChoice = null;
        error = "";
        applying = false;
        Qt.callLater(readWhenReady);
    }

    onTargetChanged: reset()
    onVisibleChanged: reset()
    Component.onCompleted: readWhenReady()

    Connections {
        target: root.service
        function onBusyChanged() {
            Qt.callLater(root.readWhenReady);
        }
        function onReadyChanged() {
            if (!root.requestId)
                root.reset();
        }
        function onReceived(id, status, error) {
            if (id !== root.requestId)
                return;
            const applied = root.applying;
            root.requestId = 0;
            root.applying = false;
            root.status = status;
            root.error = error;
            root.trustChoice = status?.confirmZone ?? null;
            if (root.trustChoice !== null)
                Qt.callLater(root.focusCancel);
            if (error || applied)
                root.Accessible.announce(feedback.text || choice.accessibleName);
        }
    }

    PopupSelector {
        id: choice
        Layout.fillWidth: true
        label: qsTr("Firewall zone")
        preferInlineLabel: true
        labelItem.font.pixelSize: Style.secondarySize
        labelItem.height: Math.max(labelItem.implicitHeight, field.implicitHeight)
        labelItem.color: root.adwaita?.secondary ?? PopupStyle.secondary
        font.pixelSize: Style.contentSize
        valueLabel.horizontalAlignment: Text.AlignRight
        field.rightPadding: 0
        field.leftPadding: Style.spaceAttached
        field.topPadding: 0
        // Match PropertyRow's line box. Keep the wide dropdown anchor, but
        // mark only the value under the pointer, not the empty column.
        field.implicitHeight: Math.max(20, valueLabel.implicitHeight)
        field.background: null
        field.font.underline: field.visualFocus || (!refusing && (field.hovered || dropdown.visible))
        adwaita: root.adwaita
        popupHost: root.popupHost
        animationsEnabled: root.animationsEnabled
        cornerScale: root.cornerScale
        commit: "request"
        identityRole: "zone"
        model: root.status ? [{zone: "", label: qsTr("Default (%1)").arg(root.zoneLabel(root.status.defaultZone))}]
            .concat(root.status.zones.map(zone => ({zone: zone, label: root.zoneLabel(zone)}))) : []
        currentIndex: model.findIndex(option => option.zone === root.status?.zone)
        displayText: root.status ? root.zoneLabel(root.status.activeZone) : reading ? "" : qsTr("Unavailable")
        field.Accessible.description: currentIndex === 0 && !pending ? optionText(0) : pendingDescription
        reading: !root.applying && root.requestId !== 0
        pending: root.applying
        ready: !!root.status && root.writable && !!root.service?.ready && !root.service.busy
        onChosen: index => {
            root.trustChoice = null;
            root.dispatch(model[index].zone);
        }
    }

    Label {
        id: feedback
        Layout.fillWidth: true
        visible: text.length > 0
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: root.error && root.error !== "firewalld-off"
            ? root.adwaita?.error ?? PopupStyle.error : root.adwaita?.secondary ?? PopupStyle.secondary
        font.pixelSize: Style.quietSize
        text: {
            if (root.error)
                return ({
                    "firewalld-off": qsTr("firewalld isn’t running."),
                    "unsaved": qsTr("This Wi-Fi profile isn’t saved."),
                    "changed": qsTr("The connection changed. Check the zone again."),
                    "apply-failed": qsTr("NetworkManager couldn’t save the zone."),
                    "unconfirmed": qsTr("Zone change not confirmed. Check the current zone.")
                })[root.error] || qsTr("Couldn’t read the firewall zone.");
            if (!root.service?.ready)
                return qsTr("Firewall zone service unavailable.");
            if (root.trustChoice !== null)
                return qsTr("Trust %1? %2 accepts incoming connections by default.")
                    .arg(root.target?.ssid || "").arg(root.zoneLabel(root.trustChoice || root.status.defaultZone));
            if (root.status && (root.status.zone || root.status.defaultZone) !== root.status.activeZone)
                return qsTr("Saved: %1").arg(choice.optionText(choice.currentIndex) || root.status.zone);
            return "";
        }
    }
    RowLayout {
        Layout.alignment: Qt.AlignRight
        visible: root.trustChoice !== null
        spacing: Style.spaceGroup
        PopupDetailCommand {
            id: cancel
            adwaita: root.adwaita
            animationsEnabled: root.animationsEnabled
            tier: "quiet"
            text: qsTr("Cancel")
            onClicked: root.dismissTrust(focusReason)
        }
        PopupDetailCommand {
            id: trust
            adwaita: root.adwaita
            animationsEnabled: root.animationsEnabled
            enabled: choice.ready
            text: qsTr("Trust")
            Accessible.description: feedback.text
            onClicked: {
                root.dispatch(root.trustChoice, true);
                root.dismissTrust(focusReason);
            }
        }
        PopupFocusGroup {
            members: [cancel, trust]
            axis: "horizontal"
            currentIndex: 0
        }
    }
    PopupDetailCommand {
        Layout.alignment: Qt.AlignRight
        adwaita: root.adwaita
        animationsEnabled: root.animationsEnabled
        visible: !!root.error
        enabled: !!root.service?.ready && !root.service.busy
        text: qsTr("Check again")
        onClicked: {
            choice.field.forceActiveFocus(focusReason);
            root.dispatch();
        }
    }
}

import QtQuick

QtObject {
    id: root
    required property var controller
    required property bool ownsLease
    required property var prompt
    required property bool pointerInInventory
    property WirelessEntry owner: null
    property string kind: ""
    readonly property bool showing: !!owner && owner.credentialShowing
    readonly property string promptIdentity: prompt ? prompt.lease + ":" + prompt.id : ""
    signal clearSecrets

    onPromptIdentityChanged: clearSecrets()
    onOwnsLeaseChanged: {
        if (!ownsLease) {
            close("loss");
            clearSecrets();
        }
    }
    function close(reason) {
        if (owner)
            owner.closeCredential(reason);
        owner = null;
    }
    function reset(reason) {
        heldRoom = 0;
        close(reason);
        kind = "";
    }
    function scheduleSettlement() {
        Qt.callLater(() => {
            if (root && root.owner)
                root.owner.settleCredential();
        });
    }
    readonly property Connections changes: Connections {
        target: root.controller
        ignoreUnknownSignals: true
        function onPhaseChanged() {
            root.scheduleSettlement();
        }
        function onErrorCodeChanged() {
            root.scheduleSettlement();
        }
        function onPromptChanged() {
            root.scheduleSettlement();
        }
        function onPromptWithdrawalChanged() {
            root.scheduleSettlement();
        }
        function onPendingChanged() {
            root.scheduleSettlement();
        }
        function onBusyChanged() {
            root.scheduleSettlement();
        }
    }

    // Keep the departed prompt's validation gap until the pointer leaves.
    property real heldRoom: 0
    readonly property real validationRoom: showing ? owner.credentialPrompt.validationRoom : pointerInInventory ? heldRoom : 0
    onShowingChanged: {
        if (showing)
            heldRoom = owner.credentialPrompt.validationRoom;
        else if (!pointerInInventory)
            heldRoom = 0;
    }
    onPointerInInventoryChanged: if (!pointerInInventory && !showing)
        heldRoom = 0
    onValidationRoomChanged: if (showing)
        heldRoom = validationRoom
}

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic as Controls
import QtQuick.Shapes
import "components"
import "components/PanelStyle.js" as Style

Controls.Control {
    id: root
    required property TupleState controller
    property var adwaita: null
    property bool animationsEnabled: true
    property real maximumHeight: Infinity
    readonly property int frameContentPadding: adwaita ? 18 : Style.outerInset
    readonly property real popupRadius: Style.popupOuterRadius * PopupStyle.cornerScale
    readonly property bool browsing: controller.account !== null && controller.snapshot?.in_call === false && !controller.call
    readonly property bool showingRooms: tabs.currentIndex === 1
    readonly property var call: controller.call
    readonly property string activeRoomId: call?.active_room_slug ?? ""
    readonly property var activeRoom: activeRoomId
        ? controller.rooms?.find(room => room.slug === activeRoomId) ?? null : null
    readonly property bool waitingForRoomName: activeRoomId.length > 0 && controller.account !== null
        && controller.rooms === null && !controller.roomsFailed
    readonly property string shareAction: controller.operation?.kind === "share" || controller.operation?.kind === "unshare"
        ? controller.operation.kind : ""
    readonly property bool stoppingShare: shareAction ? shareAction === "unshare" : controller.shareIndicator
    readonly property var rows: showingRooms ? controller.rooms : controller.contacts
    readonly property bool listFailed: showingRooms ? controller.roomsFailed : controller.contactsFailed
    readonly property bool listReading: showingRooms ? controller.readingRooms : controller.readingContacts
    readonly property bool listLoading: showingRooms ? controller.loadingRooms : controller.loadingContacts
    readonly property string openingContentState: controller.readingState ? "loading"
        : controller.unavailable ? "unavailable"
        : !controller.snapshot || waitingForRoomName ? "loading"
        : !browsing || rows !== null ? "ready"
        : listFailed ? "unavailable" : "loading"
    readonly property string needle: search.text.trim().toLowerCase()
    readonly property var matches: (rows ?? []).filter(entry => {
        const target = showingRooms ? entry?.slug : entry?.email;
        if (typeof target !== "string" || !target)
            return false;
        const terms = showingRooms ? [target, roomTitle(entry)] : [target, entry.full_name, entry.short_name];
        return !needle || terms.some(value => typeof value === "string" && value.toLowerCase().includes(needle));
    })
    readonly property string callTitle: activeRoomId ? roomName(activeRoom) || qsTr("Room call") : (call?.participants ?? [])
        .filter(person => person.id !== controller.account)
        .map(person => person.name || person.email).filter(Boolean).slice(0, 3).join(", ")

    implicitWidth: Style.contentWidth
    implicitHeight: contents.implicitHeight
    padding: 0

    function roomName(room) {
        return room?.kind === "personal" ? qsTr("Personal room") : room?.name || "";
    }

    function roomTitle(room) {
        return roomName(room) || room.slug;
    }

    function reset(keyboard) {
        tabs.currentIndex = 0;
        search.clear();
        resetInventory();
        if (browsing && keyboard)
            search.forceActiveFocus(Qt.TabFocusReason);
        else
            forceActiveFocus(Qt.OtherFocusReason);
    }

    function resetInventory() {
        inventory.currentIndex = inventory.count > 0 ? 0 : -1;
        inventory.positionViewAtBeginning();
    }

    function handleEscape() {
        if (browsing && search.text.length > 0) {
            search.clear();
            search.forceActiveFocus(Qt.TabFocusReason);
            return true;
        }
        return false;
    }

    function revealFocus() {
        const item = root.Window.window?.activeFocusItem;
        const entries = inventory.contentItem;
        let ancestor = item;
        while (ancestor && ancestor !== entries)
            ancestor = ancestor.parent;
        if (!ancestor || !inventory.interactive)
            return;
        const top = item.mapToItem(entries, 0, 0).y;
        const bottom = top + item.height;
        const inset = fade.revealInset;
        const y = top < inventory.contentY + inset ? top - inset
            : bottom > inventory.contentY + inventory.height - inset ? bottom - inventory.height + inset : inventory.contentY;
        inventory.contentY = Math.max(0, Math.min(y, inventory.contentHeight - inventory.height));
    }

    Connections {
        target: root.Window.window
        function onActiveFocusItemChanged() { root.revealFocus(); }
    }

    component Reading: Text {
        width: contents.width
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: root.adwaita?.secondary ?? PopupStyle.secondary
        font.family: PopupStyle.fontFamily
        font.pixelSize: Style.quietSize
        visible: text.length > 0
    }

    contentItem: Column {
        id: contents
        spacing: Style.spaceRelated

        PopupHeader {
            id: heading
            width: contents.width
            adwaita: root.adwaita
            title: root.call || root.controller.snapshot?.in_call ? root.callTitle || qsTr("Call")
                : root.controller.snapshot?.user?.short_name || qsTr("Tuple")
            status: root.controller.checkingState ? qsTr("Checking Tuple…")
                : root.controller.unavailable ? qsTr("Unavailable")
                : !root.controller.snapshot ? ""
                : root.controller.account === null ? qsTr("Sign-in required")
                : root.activeRoomId ? (root.controller.connected ? root.activeRoomId
                    : qsTr("%1 · Disconnected").arg(root.activeRoomId))
                : !root.controller.connected ? qsTr("Disconnected")
                : root.controller.snapshot.in_call ? qsTr("In a call") : ""
        }

        Row {
            width: contents.width
            spacing: Style.spaceRelated
            visible: !!root.call?.call_id
            PopupCommand {
                width: (parent.width - parent.spacing) / 2
                adwaita: root.adwaita
                animationsEnabled: root.animationsEnabled
                text: root.call?.muted === true ? qsTr("Unmute mic") : qsTr("Mute mic")
                enabled: root.controller.connected && !root.controller.operation && typeof root.call?.muted === "boolean"
                onClicked: root.controller.control(root.call.muted ? "unmute" : "mute", root.call.call_id)
            }
            PopupCommand {
                width: (parent.width - parent.spacing) / 2
                adwaita: root.adwaita
                animationsEnabled: root.animationsEnabled
                text: qsTr("Leave call")
                enabled: root.controller.connected && !root.controller.operation
                onClicked: root.controller.control("leave", root.call.call_id)
            }
        }

        PopupCommand {
            width: contents.width
            visible: !!root.call?.call_id
            adwaita: root.adwaita
            animationsEnabled: root.animationsEnabled
            text: root.stoppingShare ? qsTr("Stop sharing") : qsTr("Share screen")
            pendingText: root.stoppingShare ? qsTr("Stopping share…") : qsTr("Starting share…")
            enabled: root.controller.canShare || !!root.shareAction
            pending: !!root.shareAction
            onClicked: root.controller.requestShare(root.call.call_id, !root.stoppingShare)
        }

        Reading {
            text: root.controller.shareIndicator && root.controller.sharingScreen === null
                ? qsTr("Screen sharing status unknown") : ""
        }

        Column {
            width: contents.width
            spacing: Style.spaceRelated
            visible: root.browsing
            PopupTabBar {
                id: tabs
                width: parent.width
                animationsEnabled: root.animationsEnabled
                onCurrentIndexChanged: root.resetInventory()
                PopupTab { text: qsTr("People"); animationsEnabled: root.animationsEnabled }
                PopupTab { text: qsTr("Rooms"); animationsEnabled: root.animationsEnabled }
            }
            Row {
                id: searchRow
                width: parent.width
                spacing: Style.spaceRelated

                Controls.TextField {
                    id: search
                    width: Math.max(0, searchRow.width - searchRow.spacing - refresh.width)
                    implicitHeight: 36
                    maximumLength: 128
                    leftPadding: Style.popupFieldInset
                    rightPadding: leftPadding
                    selectByMouse: true
                    placeholderText: root.showingRooms ? qsTr("Find a room") : qsTr("Find a person")
                    Accessible.name: placeholderText
                    color: root.adwaita?.foreground ?? PopupStyle.foreground
                    placeholderTextColor: root.adwaita?.secondary ?? PopupStyle.secondary
                    font.family: PopupStyle.fontFamily
                    font.pixelSize: Style.popupFieldTextSize
                    onTextChanged: root.resetInventory()
                    background: Rectangle {
                        color: root.adwaita?.button ?? PopupStyle.buttonFill
                        radius: root.adwaita?.controlRadius ?? Style.popupButtonRadius * PopupStyle.cornerScale
                        border.width: search.activeFocus ? 1 : 0
                        border.color: root.adwaita?.focus ?? PopupStyle.foreground
                    }
                }
                PopupIconButton {
                    id: refresh
                    objectName: "tupleRefresh"
                    anchors.verticalCenter: search.verticalCenter
                    adwaita: root.adwaita
                    animationsEnabled: root.animationsEnabled
                    name: root.showingRooms ? qsTr("Refresh rooms") : qsTr("Refresh contacts")
                    description: pending ? qsTr("Refreshing…") : ""
                    pending: root.controller.refreshing
                    readonly property bool showWaiting: root.rows !== null && root.listLoading
                    onClicked: root.controller.refresh()
                    iconComponent: Item {
                        implicitWidth: 16
                        implicitHeight: 16
                        Shape {
                            anchors.fill: parent
                            visible: !refresh.showWaiting
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: refresh.textColor
                                strokeWidth: 1.4
                                capStyle: ShapePath.RoundCap
                                joinStyle: ShapePath.RoundJoin
                                PathSvg { path: "M 13.5 6 A 5.9 5.9 0 1 0 13.4 10 M 10 6 H 13.5 V 2.5" }
                            }
                        }
                        PopupWaitingMark {
                            anchors.centerIn: parent
                            width: implicitWidth
                            height: implicitHeight
                            visible: refresh.showWaiting
                            color: refresh.textColor
                        }
                    }
                }
            }
            ListView {
                id: inventory
                objectName: "tupleInventory"
                width: parent.width
                // Rows have a fixed action height; viewport sizing must not
                // require instantiating or measuring offscreen contacts.
                height: Math.min(count * Style.popupDeviceHeight, 264, Math.max(0, root.maximumHeight - heading.height
                    - tabs.height - searchRow.height - feedback.height - 5 * Style.spaceRelated))
                visible: height > 0
                contentWidth: width
                clip: true
                interactive: count * Style.popupDeviceHeight > height
                boundsBehavior: Flickable.StopAtBounds
                flickableDirection: Flickable.VerticalFlick
                cacheBuffer: 0
                highlightMoveDuration: 0
                highlightMoveVelocity: -1
                keyNavigationEnabled: true
                model: root.matches.map(entry => ({entry, room: root.showingRooms}))

                PopupEdgeFade {
                    id: fade
                    view: inventory
                    enabled: inventory.interactive
                    boundSoftwareLayer: true
                }
                TouchpadScrollController {
                    flickable: inventory
                    enabled: inventory.interactive
                }
                Controls.ScrollBar.vertical: PopupScrollIndicator {
                    parent: inventory
                    view: inventory
                    adwaita: root.adwaita
                    width: Style.spaceRelated
                }
                delegate: PopupListRow {
                    required property var modelData
                    readonly property var entry: modelData.entry
                    readonly property bool isRoom: modelData.room
                    width: inventory.width
                    focus: ListView.isCurrentItem
                    focusPolicy: ListView.isCurrentItem ? Qt.StrongFocus : Qt.NoFocus
                    adwaita: root.adwaita
                    wirelessSpacing: false
                    animationsEnabled: root.animationsEnabled
                    variant: "action"
                    lane: "command"
                    text: isRoom ? root.roomTitle(entry) : entry.full_name || entry.short_name || entry.email
                    statusText: isRoom ? (text === entry.slug ? "" : entry.slug)
                        : !root.controller.connected ? entry.email
                        : entry.status === "online" ? qsTr("Online")
                        : entry.status === "busy" ? qsTr("Busy")
                        : entry.status === "offline" ? qsTr("Offline") : entry.email
                    statusSource: "observation"
                    commandText: isRoom ? qsTr("Join") : qsTr("Call")
                    blocked: !root.controller.canDial || root.listFailed
                    onActivated: root.controller.dial(isRoom ? "join" : "start", isRoom ? entry.slug : entry.email)
                }
            }
            Reading {
                // Reserve one line for the first read without flashing a
                // message for results that arrive before the waiting delay.
                visible: text.length > 0 || (!root.rows && root.listReading)
                text: !root.rows && root.listReading ? (root.listLoading
                    ? (root.showingRooms ? qsTr("Loading rooms…") : qsTr("Loading contacts…")) : "")
                    : root.listFailed ? (root.showingRooms ? qsTr("Couldn’t refresh rooms.") : qsTr("Couldn’t refresh contacts."))
                    : !root.rows || root.matches.length ? ""
                    : root.needle ? qsTr("No matches.")
                    : root.showingRooms ? qsTr("No rooms.") : qsTr("No contacts.")
            }
        }

        Reading {
            id: feedback
            text: root.controller.actionError || (waiting.marked && !root.shareAction ? (
                root.controller.operation?.kind === "start" ? qsTr("Calling…")
                : root.controller.operation?.kind === "join" ? qsTr("Joining…")
                : root.controller.operation?.kind === "leave" ? qsTr("Leaving…") : qsTr("Changing microphone…")) : "")
        }

        PopupPending {
            id: waiting
            pending: !!root.controller.operation
        }
    }
}

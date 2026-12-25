pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic as Controls

AuthButton {
    id: root

    property bool pending: false
    property bool restartAvailable: true
    property bool shutdownAvailable: true
    property bool suspendAvailable: false
    property string failure: ""
    property string status: ""
    readonly property bool opened: menu.visible
    property bool menuWasVisibleOnPress: false
    property string _confirmation: ""
    property bool _sent: false
    property bool _keyboardFocus: false

    signal requested(string action)

    iconName: "power"
    text: ""
    quiet: true
    implicitWidth: style.px(32)
    implicitHeight: style.px(32)
    Accessible.name: "Power"
    Accessible.expanded: opened
    onPressed: menuWasVisibleOnPress = menu.visible
    onCanceled: menuWasVisibleOnPress = false
    onClicked: {
        if (menuWasVisibleOnPress || menu.visible)
            closeMenu();
        else
            openMenu();
        menuWasVisibleOnPress = false;
    }
    Keys.onUpPressed: openMenu()
    Keys.onDownPressed: openMenu()

    function openMenu() {
        if (!enabled || menu.visible)
            return;
        _confirmation = "";
        _sent = false;
        _keyboardFocus = visualFocus;
        menu.open();
    }

    function closeMenu() {
        menu.close();
    }
    function rejectRequest() {
        _sent = false;
        _confirmation = "";
        body.forceActiveFocus(Qt.OtherFocusReason);
    }
    Connections {
        target: root.Window.window
        function onWidthChanged() {
            root.closeMenu();
        }
        function onHeightChanged() {
            root.closeMenu();
        }
    }

    function confirm(action, keyboard) {
        if (pending || _sent || !actionAvailable(action))
            return;
        _confirmation = action;
        cancel.forceActiveFocus(keyboard ? Qt.TabFocusReason : Qt.OtherFocusReason);
    }
    function actionAvailable(action) {
        return action === "restart" ? restartAvailable : action === "shutdown" ? shutdownAvailable : action === "suspend" && suspendAvailable;
    }
    function firstAction() {
        return suspendAvailable ? sleep : restartAvailable ? restart : shutdownAvailable ? shutdown : body;
    }

    function dismissInner(keyboard = true) {
        if (_confirmation.length) {
            const action = _confirmation;
            _confirmation = "";
            if (pending || _sent)
                body.forceActiveFocus(Qt.OtherFocusReason);
            else
                (action === "shutdown" ? shutdown : action === "suspend" && suspendAvailable ? sleep : restart).forceActiveFocus(keyboard ? Qt.TabFocusReason : Qt.OtherFocusReason);
        } else {
            closeMenu();
        }
    }

    onPendingChanged: {
        if (!pending)
            _sent = false;
    }
    onFailureChanged: {
        if (failure.length)
            _sent = false;
    }
    onSuspendAvailableChanged: {
        if (!suspendAvailable && _confirmation === "suspend")
            closeMenu();
    }
    onRestartAvailableChanged: {
        if (!restartAvailable && _confirmation === "restart")
            closeMenu();
    }
    onShutdownAvailableChanged: {
        if (!shutdownAvailable && _confirmation === "shutdown")
            closeMenu();
    }

    Controls.Popup {
        id: menu

        parent: root
        readonly property Item host: Controls.Overlay.overlay
        property point trigger: Qt.point(0, 0)
        x: Math.max(root.style.spaceRelated, Math.min(trigger.x + root.width - width, (host ? host.width : width) - width - root.style.spaceRelated)) - trigger.x
        y: trigger.y >= height + root.style.spaceRelated ? -height - root.style.spaceRelated : root.height + root.style.spaceRelated
        width: Math.min(body.implicitWidth + leftPadding + rightPadding, host ? host.width - 2 * margins : implicitWidth)
        padding: root.style.spaceRelated
        margins: root.style.spaceRelated
        focus: true
        modal: false
        dim: false
        closePolicy: Controls.Popup.CloseOnPressOutsideParent
        onAboutToShow: trigger = root.mapToItem(host, 0, 0)
        onOpened: {
            if (root.pending)
                body.forceActiveFocus(Qt.PopupFocusReason);
            else
                root.firstAction().forceActiveFocus(root._keyboardFocus ? Qt.TabFocusReason : Qt.OtherFocusReason);
        }
        onClosed: {
            root._confirmation = "";
            root._sent = false;
            root.forceActiveFocus(root._keyboardFocus ? Qt.TabFocusReason : Qt.OtherFocusReason);
        }

        background: Rectangle {
            color: root.style.surface
            radius: root.style.corner
            border.width: root.style.px(1)
            border.color: root.style.edge
        }

        contentItem: FocusScope {
            id: body

            implicitWidth: {
                let natural = Math.max(restart.implicitWidth, shutdown.implicitWidth, root.suspendAvailable ? sleep.implicitWidth : 0);
                if (root._confirmation.length)
                    natural = Math.max(natural, confirmationText.implicitWidth, cancel.implicitWidth + commit.implicitWidth + root.style.spaceRelated);
                if (root.pending || root._sent)
                    natural = Math.max(natural, pendingText.implicitWidth);
                if (root.failure.length)
                    natural = Math.max(natural, failureText.implicitWidth);
                if (root.status.length)
                    natural = Math.max(natural, statusText.implicitWidth);
                return Math.min(root.style.px(280), Math.ceil(natural));
            }
            implicitHeight: contents.implicitHeight
            Keys.onEscapePressed: event => {
                root._keyboardFocus = true;
                root.dismissInner();
                event.accepted = true;
            }

            ColumnLayout {
                id: contents

                width: parent.width
                spacing: root.style.spaceRelated

                ColumnLayout {
                    visible: !root._confirmation.length && !root.pending && !root._sent
                    Layout.fillWidth: true
                    spacing: root.style.spaceAttached

                    AuthButton {
                        id: sleep
                        Layout.fillWidth: true
                        style: root.style
                        visible: root.suspendAvailable
                        text: "Sleep"
                        iconName: "sleep"
                        labelAlignment: Text.AlignLeft
                        enabled: !root.pending && root.suspendAvailable
                        onClicked: root.confirm("suspend", visualFocus)
                        KeyNavigation.down: restart
                        KeyNavigation.up: shutdown
                        KeyNavigation.tab: restart
                        KeyNavigation.backtab: shutdown
                    }

                    AuthButton {
                        id: restart

                        Layout.fillWidth: true
                        style: root.style
                        text: "Restart"
                        iconName: "restart"
                        labelAlignment: Text.AlignLeft
                        enabled: !root.pending && root.restartAvailable
                        onClicked: root.confirm("restart", visualFocus)
                        KeyNavigation.down: shutdown
                        KeyNavigation.up: root.suspendAvailable ? sleep : shutdown
                        KeyNavigation.tab: shutdown
                        KeyNavigation.backtab: root.suspendAvailable ? sleep : shutdown
                    }

                    AuthButton {
                        id: shutdown

                        Layout.fillWidth: true
                        style: root.style
                        text: "Shut down"
                        iconName: "shutdown"
                        labelAlignment: Text.AlignLeft
                        enabled: !root.pending && root.shutdownAvailable
                        onClicked: root.confirm("shutdown", visualFocus)
                        KeyNavigation.down: root.suspendAvailable ? sleep : restart
                        KeyNavigation.up: restart
                        KeyNavigation.tab: root.suspendAvailable ? sleep : restart
                        KeyNavigation.backtab: restart
                    }
                }

                Text {
                    id: confirmationText
                    Layout.fillWidth: true
                    visible: root._confirmation.length > 0
                    textFormat: Text.PlainText
                    text: root._confirmation === "restart" ? "Restart this computer?" : root._confirmation === "suspend" ? "Put this computer to sleep?" : "Shut down this computer?"
                    font.family: root.style.fontFamily
                    font.pixelSize: root.style.contentSize
                    color: root.style.foreground
                    wrapMode: Text.Wrap
                }

                RowLayout {
                    visible: root._confirmation.length > 0 && !root.pending && !root._sent
                    Layout.fillWidth: true
                    spacing: root.style.spaceRelated

                    AuthButton {
                        id: cancel

                        style: root.style
                        text: "Cancel"
                        onClicked: root.dismissInner(visualFocus)
                        KeyNavigation.right: commit
                        KeyNavigation.down: commit
                        KeyNavigation.up: commit
                        KeyNavigation.tab: commit
                        KeyNavigation.backtab: commit
                    }

                    AuthButton {
                        id: commit

                        Layout.fillWidth: true
                        style: root.style
                        quiet: false
                        text: root._confirmation === "restart" ? "Restart" : root._confirmation === "suspend" ? "Sleep" : "Shut down"
                        onClicked: {
                            if (root.pending || root._sent || !root.actionAvailable(root._confirmation))
                                return;
                            root._sent = true;
                            body.forceActiveFocus(Qt.OtherFocusReason);
                            root.requested(root._confirmation);
                        }
                        KeyNavigation.left: cancel
                        KeyNavigation.down: cancel
                        KeyNavigation.up: cancel
                        KeyNavigation.tab: cancel
                        KeyNavigation.backtab: cancel
                    }
                }

                Text {
                    id: pendingText
                    Layout.fillWidth: true
                    visible: root.pending || root._sent
                    textFormat: Text.PlainText
                    text: root.pending ? "Waiting for the system…" : "Requested…"
                    font.family: root.style.fontFamily
                    font.pixelSize: root.style.quietSize
                    color: root.style.secondary
                    wrapMode: Text.Wrap
                }

                Text {
                    id: statusText
                    Layout.fillWidth: true
                    visible: root.status.length > 0 && !root.pending && !root._sent
                    textFormat: Text.PlainText
                    text: root.status
                    font.family: root.style.fontFamily
                    font.pixelSize: root.style.quietSize
                    color: root.style.secondary
                    wrapMode: Text.Wrap
                }
                Text {
                    id: failureText
                    Layout.fillWidth: true
                    visible: root.failure.length > 0
                    textFormat: Text.PlainText
                    text: root.failure
                    font.family: root.style.fontFamily
                    font.pixelSize: root.style.quietSize
                    color: root.style.error
                    wrapMode: Text.Wrap
                    Accessible.role: Accessible.StaticText
                    Accessible.name: text
                }
            }
        }
    }
}

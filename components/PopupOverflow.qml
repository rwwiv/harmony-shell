pragma ComponentBehavior: Bound
import "PanelStyle.js" as Style
import QtQuick
import QtQuick.Controls.Basic as Controls

PopupIconButton {
    id: root

    property var actions: []
    property string variant: "header"
    circularPaintInset: variant === "header" ? 5 : 0
    property bool keyboardOpen: false
    property bool menuShadowEnabled: true
    property Item popupHost: Controls.Overlay.overlay
    readonly property Item dropdownSurface: dropdown.surface
    readonly property bool opened: dropdown.visible
    readonly property Item menuContent: commands

    function closeDropdown() {
        dropdown.close();
    }

    function handleEscape() {
        if (!dropdown.visible)
            return false;

        dropdown.close();
        forceActiveFocus(Qt.TabFocusReason);
        return true;
    }

    implicitWidth: Style.popupTrailingActionWidth
    name: qsTr("More actions")
    description: qsTr("Panel settings and external controls")
    tooltipHost: popupHost
    tooltipSuppressed: opened
    onKeyboardActivated: keyboardOpen = true
    onCanceled: keyboardOpen = false
    TapHandler {
        onPressedChanged: if (pressed)
            root.keyboardOpen = false
    }
    onClicked: {
        dropdown.openReason = keyboardOpen || visualFocus ? Qt.TabFocusReason : Qt.MouseFocusReason;
        dropdown.visible ? dropdown.close() : dropdown.open();
        keyboardOpen = false;
    }
    onActionsChanged: closeDropdown()

    FloatingDropdown {
        id: dropdown
        adwaita: root.adwaita
        verticalPadding: root.adwaita ? 6 : Style.compactSpacing

        property int openReason: Qt.MouseFocusReason
        entranceFadeEnabled: openReason === Qt.MouseFocusReason
        trigger: root
        host: root.popupHost
        animationsEnabled: root.animationsEnabled
        shadowEnabled: root.menuShadowEnabled
        implicitWidth: Math.min(240, root.popupHost ? root.popupHost.width : 240)
        width: Math.min(implicitWidth, host ? Math.max(0, host.width - Style.popupShadowPadding * 2) : implicitWidth)
        onOpened: {
            viewport.contentY = 0;
            const first = commands.children.find(item => item instanceof PopupCommand && item.enabled);
            if (first)
                first.forceActiveFocus(openReason);
        }
        onClosed: {
            scroll.stop();
            if (root.visible && root.enabled) {
                root.forceActiveFocus(openReason);
            }
        }

        contentItem: Flickable {
            id: viewport

            implicitHeight: commands.implicitHeight
            contentHeight: commands.implicitHeight
            contentWidth: width
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick
            Controls.ScrollBar.vertical: PopupScrollIndicator {
                adwaita: root.adwaita
                view: viewport
            }
            TouchpadScrollController {
                id: scroll
                flickable: viewport
                enabled: dropdown.visible && viewport.contentHeight > viewport.height
                wheelStep: Style.popupCommandHeight
            }
            PopupEdgeFade {
                id: fade
                view: viewport
                enabled: dropdown.visible
            }

            function revealFocus() {
                if (!dropdown.visible || height <= 0)
                    return;
                const item = commands.children.find(child => child.activeFocus);
                if (!item)
                    return;
                scroll.stop();
                const inset = Math.min(fade.revealInset, Math.max(0, (height - item.height) / 2));
                const top = item.y - inset;
                const bottom = item.y + item.height + inset;
                if (top < contentY || item.height > height)
                    contentY = Math.max(0, top);
                else if (bottom > contentY + height)
                    contentY = Math.min(contentHeight, bottom) - height;
            }
            onHeightChanged: Qt.callLater(revealFocus)
            onContentHeightChanged: Qt.callLater(revealFocus)
        }

        Column {
            id: commands

            parent: viewport.contentItem
            x: root.adwaita ? 6 : Style.outerInset
            width: Math.max(0, viewport.width - 2 * x)

            Repeater {
                model: root.actions

                delegate: PopupCommand {
                    id: command
                    adwaita: root.adwaita
                    required property var modelData
                    function field(name, fallback) {
                        const value = modelData[name];
                        return typeof value === "function" ? value() : value === undefined ? fallback : value;
                    }

                    objectName: modelData.objectName || "overflowAction"
                    width: commands.width
                    onActiveFocusChanged: if (activeFocus)
                        Qt.callLater(viewport.revealFocus)
                    text: field("text", "")
                    horizontalAlignment: Text.AlignLeft
                    flat: true
                    leftPadding: root.adwaita ? 12 : 0
                    rightPadding: leftPadding
                    paintRadius: 0
                    ringInset: true
                    pending: field("pending", false) || field("refusesPresses", false)
                    pendingText: field("pendingText", "")
                    enabled: field("enabled", true)
                    label.color: field("blocked", false) ? root.adwaita?.disabled ?? PopupStyle.disabledText : textColor
                    animationsEnabled: root.animationsEnabled
                    cornerScale: root.cornerScale
                    Accessible.description: field("description", "")
                    onClicked: {
                        if (pending || field("refusesPresses", false))
                            return;
                        const action = modelData.action;
                        if (!modelData.keepOpen)
                            dropdown.close();
                        if (typeof action === "function")
                            action(command);
                    }
                }
            }
        }
    }
}

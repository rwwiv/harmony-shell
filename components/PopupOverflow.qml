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
    property Item popupHost: Controls.Overlay.overlay
    readonly property Item dropdownSurface: dropdown.surface
    readonly property bool opened: dropdown.visible
    readonly property Item menuContent: dropdown.contentItem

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
    TapHandler {
        onPressedChanged: if (pressed)
            root.keyboardOpen = false
    }
    onClicked: {
        dropdown.entranceFadeEnabled = !(keyboardOpen || visualFocus);
        dropdown.visible ? dropdown.close() : dropdown.open();
        keyboardOpen = false;
    }
    onActionsChanged: closeDropdown()

    FloatingDropdown {
        id: dropdown

        trigger: root
        host: root.popupHost
        animationsEnabled: root.animationsEnabled
        horizontalPadding: Style.outerInset
        implicitWidth: Math.min(240, root.popupHost ? root.popupHost.width : 240)
        width: Math.min(implicitWidth, host ? Math.max(0, host.width - Style.popupShadowPadding * 2) : implicitWidth)
        onOpened: {
            const first = commands.children.find(item => {
                return item.enabled && typeof item.forceActiveFocus === "function";
            });
            if (first)
                first.forceActiveFocus(Qt.PopupFocusReason);
        }
        onClosed: {
            if (root.visible && root.enabled) {
                root.forceActiveFocus(Qt.TabFocusReason);
            }
        }

        contentItem: Column {
            id: commands

            Repeater {
                model: root.actions

                delegate: PopupCommand {
                    id: command
                    required property var modelData
                    function field(name, fallback) {
                        const value = modelData[name];
                        return typeof value === "function" ? value() : value === undefined ? fallback : value;
                    }

                    objectName: modelData.objectName || "overflowAction"
                    width: dropdown.availableWidth
                    text: field("text", "")
                    horizontalAlignment: Text.AlignLeft
                    flat: true
                    paintRadius: 0
                    ringInset: true
                    pending: field("pending", false) || field("refusesPresses", false)
                    pendingText: field("pendingText", "")
                    enabled: field("enabled", true)
                    label.color: field("blocked", false) ? PopupStyle.disabledText : textColor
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

pragma ComponentBehavior: Bound
import "PanelStyle.js" as Style
import QtQuick
import QtQuick.Controls.Basic as Controls

PopupDetailCommand {
    id: root

    property var actions: []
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
    text: "⋮"
    flat: true
    circularHover: true
    Accessible.name: qsTr("More actions")
    Accessible.description: qsTr("Panel settings and external controls")
    onClicked: dropdown.visible ? dropdown.close() : dropdown.open()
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
                    required property var modelData

                    objectName: modelData.objectName || "overflowAction"
                    width: dropdown.availableWidth
                    text: modelData.text
                    horizontalAlignment: Text.AlignLeft
                    flat: true
                    enabled: modelData.enabled !== false
                    animationsEnabled: root.animationsEnabled
                    cornerScale: root.cornerScale
                    Accessible.description: modelData.description || ""
                    onClicked: {
                        const action = modelData.action;
                        dropdown.close();
                        if (typeof action === "function")
                            action();
                    }
                }
            }
        }
    }
}

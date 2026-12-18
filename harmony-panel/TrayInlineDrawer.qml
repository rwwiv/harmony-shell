pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import "components/PanelStyle.js" as Style
import "Tray.js" as Tray

// Tray applications laid out in the bar itself (panel.trayInline). The tray
// glyph toggles `expanded`; the drawer travels out to its left. Expansion is not
// remembered across restarts.
Item {
    id: root
    property var items: []
    property bool expanded: false
    property bool animationsEnabled: true
    property bool anyPopupOpen: false
    property Item currentControl: null
    readonly property Item hintControl: apps.children.find(item => item.visible && item.enabled && item.hintHovered) ?? null
    property real centerPitch: 0
    property Component menuSourceComponent
    readonly property real featherWidth: 12
    readonly property var visibleItems: Tray.visibleItems(items)
    // Asks the bar to open `button`'s application menu in the shared popup.
    signal menuRequested(Item button, bool keyboard)
    signal dismissRequested(Item button)
    implicitWidth: expanded ? apps.implicitWidth : 0
    implicitHeight: 28
    width: implicitWidth
    clip: true
    visible: width > 0
    enabled: expanded
    // Only the emergence boundary loses alpha; the translucent bar underneath
    // remains untouched. The full row and its image delegates stay alive.
    layer.enabled: true
    layer.effect: MultiEffect {
        id: edge
        autoPaddingEnabled: false
        maskEnabled: true
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
        maskSource: Rectangle {
            parent: edge
            width: edge.width
            height: edge.height
            visible: false
            layer.enabled: true
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop {
                    position: 0
                    color: "white"
                }
                GradientStop {
                    position: Math.max(0, 1 - root.featherWidth / Math.max(1, edge.width))
                    color: "white"
                }
                GradientStop {
                    position: 1
                    color: "transparent"
                }
            }
        }
    }
    Behavior on width {
        enabled: root.animationsEnabled
        onEnabledChanged: if (!enabled) {
            travel.complete();
            root.width = Qt.binding(() => root.implicitWidth);
        }
        NumberAnimation {
            id: travel
            duration: Style.disclosureMotionDuration
            easing.type: Easing.InOutCubic
        }
    }
    onExpandedChanged: if (!expanded && currentControl && currentControl.parent === apps)
        dismissRequested(currentControl)

    // Keep the popup's trigger alive across unrelated registration changes.
    ListModel {
        id: appRows
        dynamicRoles: true
    }
    function syncItems() {
        if (!visibleItems.length)
            expanded = false;
        Tray.syncRows(appRows, visibleItems);
    }
    onVisibleItemsChanged: syncItems()
    Component.onCompleted: syncItems()

    function current(button) {
        return expanded && button.enabled && !!button.trayItem && visibleItems.includes(button.trayItem);
    }

    function activate(button, keyboard) {
        if (!current(button))
            return;
        const item = button.trayItem;
        button.errorText = "";
        try {
            if (item.onlyMenu) {
                requestMenu(button, keyboard);
                return;
            }
            item.activate();
        } catch (error) {
            button.errorText = Tray.failure(item, "activation", error);
            return;
        }
        if (currentControl && currentControl.parent === apps)
            dismissRequested(currentControl);
    }

    function requestMenu(button, keyboard) {
        if (!current(button))
            return;
        const item = button.trayItem;
        button.errorText = "";
        try {
            if (!Tray.menuAvailable(item)) {
                button.errorText = Tray.failure(item, "menu", "missing application menu");
                return;
            }
            menuRequested(button, keyboard);
        } catch (error) {
            button.errorText = Tray.failure(item, "menu", error);
        }
    }

    Row {
        id: apps
        // The right-anchored bar moves this slot left as its width grows.
        // Keep the full-sized row at its leading edge so the icons travel with
        // it, rather than cancelling that movement at the fixed trailing edge.
        x: 0
        height: parent.height
        Repeater {
            model: appRows
            onItemRemoved: (index, item) => root.dismissRequested(item)
            ModuleButton {
                id: app
                required property var trayItem
                required property int index
                objectName: "trayInlineApp-" + index
                centerPitch: root.centerPitch
                // Clipped applications must not be reachable by pointer or Tab.
                enabled: x + width <= root.width
                shadowEnabled: false
                anyPopupOpen: root.anyPopupOpen
                animationsEnabled: root.animationsEnabled
                hint: Tray.title(trayItem) + " · " + Tray.status(trayItem)
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: Tray.title(trayItem)
                Accessible.description: Tray.accessibleDescription(trayItem, errorText)
                Accessible.onPressAction: root.activate(app, true)
                onPopupRequested: root.activate(app, false)
                onSecondaryRequested: root.requestMenu(app, false)
                Keys.onSpacePressed: root.activate(app, true)
                Keys.onReturnPressed: root.activate(app, true)
                Keys.onMenuPressed: root.requestMenu(app, true)
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier)) {
                        root.requestMenu(app, true);
                        event.accepted = true;
                    }
                }
                menuComponent: TrayMenu {
                    selectedItem: app.trayItem
                    animationsEnabled: root.animationsEnabled
                    menuSourceComponent: root.menuSourceComponent
                    openedWithKeyboard: app.activeFocus
                    onDismissRequested: root.dismissRequested(app)
                }
                contentComponent: TrayItemIcon {
                    source: app.trayItem?.icon || ""
                }
            }
        }
    }
}

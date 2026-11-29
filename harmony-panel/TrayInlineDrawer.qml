pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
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
    property real centerPitch: 0
    property Component menuSourceComponent
    property string errorText: ""
    readonly property real featherWidth: 12
    readonly property var visibleItems: Tray.visibleItems(items)
    // Asks the bar to open `button`'s application menu in the shared popup.
    signal menuRequested(Item button, bool keyboard)
    signal activated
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
            duration: 200
            easing.type: Easing.OutCubic
        }
    }
    onVisibleItemsChanged: if (!visibleItems.length)
        expanded = false

    function activate(item, button, keyboard) {
        if (!expanded || !button.enabled)
            return;
        if (item.onlyMenu) {
            menuRequested(button, keyboard);
            return;
        }
        errorText = "";
        try {
            item.activate();
        } catch (error) {
            errorText = Tray.title(item) + ": activation failed";
            console.warn("harmony-panel tray activation failed", item.id || "", String(error));
            return;
        }
        activated();
    }

    function requestMenu(button, keyboard) {
        if (expanded && button.enabled)
            menuRequested(button, keyboard);
    }

    Row {
        id: apps
        // The right-anchored bar moves this slot left as its width grows.
        // Keep the full-sized row at its leading edge so the icons travel with
        // it, rather than cancelling that movement at the fixed trailing edge.
        x: 0
        height: parent.height
        Repeater {
            model: root.visibleItems
            ModuleButton {
                id: app
                required property var modelData
                required property int index
                objectName: "trayInlineApp-" + index
                centerPitch: root.centerPitch
                // Clipped applications must not be reachable by pointer or Tab.
                enabled: x + width <= root.width
                shadowEnabled: false
                anyPopupOpen: root.anyPopupOpen
                animationsEnabled: root.animationsEnabled
                hint: Tray.title(modelData) + " · " + Tray.status(modelData)
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: Tray.title(modelData)
                Accessible.description: Tray.status(modelData) + ". Press Menu or Shift+F10 for application menu."
                Accessible.onPressAction: root.activate(modelData, app, true)
                onPopupRequested: root.activate(modelData, app, false)
                onSecondaryRequested: root.requestMenu(app, false)
                Keys.onSpacePressed: root.activate(modelData, app, true)
                Keys.onReturnPressed: root.activate(modelData, app, true)
                Keys.onMenuPressed: root.requestMenu(app, true)
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier)) {
                        root.requestMenu(app, true);
                        event.accepted = true;
                    }
                }
                menuComponent: TrayMenu {
                    selectedItem: app.modelData
                    animationsEnabled: root.animationsEnabled
                    menuSourceComponent: root.menuSourceComponent
                    openedWithKeyboard: app.activeFocus
                    onDismissRequested: root.activated()
                }
                contentComponent: TrayItemIcon {
                    source: app.modelData.icon || ""
                }
            }
        }
    }
}

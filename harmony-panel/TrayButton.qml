pragma ComponentBehavior: Bound
import QtQuick
import "Tray.js" as Tray

Item {
    id: root
    property var items: []
    property Component menuSourceComponent
    property bool animationsEnabled: true
    property bool anyPopupOpen: false
    property bool expanded: false
    property var selectedItem: null
    property Item menuTrigger: null
    property bool keyboardMenu: false
    property string errorText: ""
    readonly property var visibleItems: Tray.visibleItems(items)
    readonly property alias expander: expanderButton
    readonly property real drawerWidth: drawer.width
    readonly property rect layoutBounds: expanderButton.layoutBounds
    readonly property rect opticalBounds: Qt.rect(expanderButton.opticalBounds.x, expanderButton.opticalBounds.y, width - expanderButton.width + expanderButton.opticalBounds.width, expanderButton.opticalBounds.height)
    property Component menuComponent: TrayMenu {
        selectedItem: root.selectedItem
        animationsEnabled: root.animationsEnabled
        menuSourceComponent: root.menuSourceComponent
        openedWithKeyboard: root.keyboardMenu
        onDismissRequested: root.closePopupRequested()
    }
    signal menuRequested
    signal closePopupRequested
    implicitWidth: drawer.width + expanderButton.implicitWidth
    implicitHeight: 28
    visible: visibleItems.length > 0
    onVisibleItemsChanged: {
        closePopupRequested();
        selectedItem = null;
        menuTrigger = null;
        if (!visibleItems.length)
            expanded = false;
    }
    onExpandedChanged: {
        if (!expanded) {
            closePopupRequested();
            if (apps.children.some(child => child.activeFocus))
                expanderButton.forceActiveFocus(Qt.TabFocusReason);
        }
    }
    function openMenu(item, trigger, keyboard = false) {
        if (!expanded || visibleItems.indexOf(item) < 0)
            return;
        errorText = "";
        if (!item.hasMenu || !item.menu) {
            errorText = Tray.title(item) + ": no application menu available";
            return;
        }
        // Close before rebinding, including when switching applications in place.
        closePopupRequested();
        selectedItem = item;
        menuTrigger = trigger;
        keyboardMenu = keyboard;
        menuRequested();
    }
    function activate(item, trigger, keyboard = false) {
        if (!expanded || visibleItems.indexOf(item) < 0)
            return;
        if (item.onlyMenu) {
            openMenu(item, trigger, keyboard);
            return;
        }
        errorText = "";
        try {
            item.activate();
        } catch (error) {
            errorText = Tray.title(item) + ": activation failed";
            console.warn("Tray activation failed", item.id || "", String(error));
            return;
        }
        closePopupRequested();
    }
    Item {
        id: drawer
        objectName: "inlineTrayDrawer"
        x: expanderButton.width
        width: root.expanded ? apps.implicitWidth : 0
        height: root.height
        clip: true
        visible: width > 0
        enabled: root.expanded
        Behavior on width {
            enabled: root.animationsEnabled
            onEnabledChanged: if (!enabled)
                drawer.width = Qt.binding(() => root.expanded ? apps.implicitWidth : 0)
            NumberAnimation {
                duration: 200
                easing.type: Easing.OutCubic
            }
        }
        Rectangle {
            objectName: "trayHousing"
            // Waybar #tray margins; button padding already supplies the inner spacing.
            x: 2
            y: 2
            width: Math.max(0, drawer.width - 6)
            height: drawer.height - 4
            color: Qt.rgba(60 / 255, 60 / 255, 60 / 255, 0.25)
            radius: 0
        }
        Row {
            id: apps
            // Keep applications at the fixed trailing edge as the expander moves left.
            anchors.right: parent.right
            height: parent.height
            spacing: 0
            Repeater {
                model: root.visibleItems
                ModuleButton {
                    id: app
                    required property var modelData
                    required property int index
                    objectName: "trayApp-" + index
                    // Waybar text-shadow does not decorate application images.
                    shadowEnabled: false
                    anyPopupOpen: root.anyPopupOpen
                    animationsEnabled: root.animationsEnabled
                    hint: Tray.title(modelData) + " · " + Tray.status(modelData)
                    // The disabled drawer removes collapsed descendants from Tab.
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: Tray.title(modelData)
                    Accessible.description: Tray.status(modelData) + ". Press Menu or Shift+F10 for application menu."
                    Accessible.onPressAction: root.activate(modelData, app, true)
                    onPopupRequested: root.activate(modelData, app)
                    onSecondaryRequested: root.openMenu(modelData, app)
                    Keys.onSpacePressed: root.activate(modelData, app, true)
                    Keys.onReturnPressed: root.activate(modelData, app, true)
                    Keys.onMenuPressed: root.openMenu(modelData, app, true)
                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier)) {
                            root.openMenu(modelData, app, true);
                            event.accepted = true;
                        }
                    }
                    contentComponent: TrayItemIcon {
                        source: app.modelData.icon || ""
                    }
                }
            }
        }
    }
    ModuleButton {
        id: expanderButton
        objectName: "trayExpander"
        anyPopupOpen: root.anyPopupOpen
        animationsEnabled: root.animationsEnabled
        errorText: root.errorText
        hint: (root.expanded ? "Hide" : "Show") + " system tray · " + root.visibleItems.length + " applications"
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: hint
        Accessible.checkable: true
        Accessible.checked: root.expanded
        Accessible.onPressAction: root.expanded = !root.expanded
        onPopupRequested: root.expanded = !root.expanded
        onSecondaryRequested: root.expanded = !root.expanded
        Keys.onSpacePressed: root.expanded = !root.expanded
        Keys.onReturnPressed: root.expanded = !root.expanded
        contentComponent: TrayIcon {
            color: expanderButton.foregroundColor
        }
    }
}

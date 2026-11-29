pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "components"
import "components/PanelStyle.js" as Style
import "Tray.js" as Tray

Controls.Control {
    id: root
    property var items: []
    property Component menuSourceComponent
    property Item popupHost: null
    property Item focusFallback: null
    property bool animationsEnabled: true
    property real cornerScale: PopupStyle.cornerScale
    property var selectedItem: null
    property string errorText: ""
    property bool keyboardMenu: false
    property bool restoreMenuFocus: true
    readonly property bool frozen: false
    readonly property var visibleItems: {
        const result = [];
        for (let i = 0; i < appRows.count; ++i)
            result.push(appRows.get(i).trayItem);
        return result;
    }
    readonly property Item dropdownSurface: dropdown.surface
    readonly property alias menu: appMenu
    readonly property bool menuOpen: dropdown.visible
    readonly property int columns: Math.max(1, Math.floor((width + Style.compactSpacing) / (40 + Style.compactSpacing)))
    signal menuRequested
    implicitWidth: Style.contentWidth
    implicitHeight: visibleItems.length ? contents.implicitHeight : 0
    visible: visibleItems.length > 0
    padding: 0

    onItemsChanged: {
        closeDropdown();
        syncItems();
    }
    Component.onCompleted: syncItems()
    ListModel {
        id: appRows
        dynamicRoles: true
    }
    function syncItems() {
        const previous = [];
        for (let i = 0; i < appRows.count; ++i)
            previous.push(appRows.get(i).trayItem);
        const next = Tray.slots(previous, items, frozen);
        for (let i = appRows.count - 1; i >= 0; --i) {
            if (next.indexOf(appRows.get(i).trayItem) < 0)
                appRows.remove(i);
        }
        for (let i = 0; i < next.length; ++i) {
            if (i < appRows.count && appRows.get(i).trayItem === next[i])
                continue;
            let found = -1;
            for (let j = i + 1; j < appRows.count; ++j) {
                if (appRows.get(j).trayItem === next[i]) {
                    found = j;
                    break;
                }
            }
            if (found >= 0)
                appRows.move(found, i, 1);
            else
                appRows.insert(i, {
                    trayItem: next[i]
                });
        }
        if (appRows.count > next.length)
            appRows.remove(next.length, appRows.count - next.length);
    }
    onSelectedItemChanged: {
        if (!selectedItem && dropdown.visible)
            closeDropdown();
    }
    Connections {
        target: root.selectedItem
        ignoreUnknownSignals: true
        function onHasMenuChanged() {
            root.closeDropdown();
        }
        function onMenuChanged() {
            root.closeDropdown();
        }
    }
    function closeDropdown() {
        // Release borrowed remote handles before any delegate can disappear.
        restoreMenuFocus = false;
        appMenu.closeDropdown();
        dropdown.close();
        selectedItem = null;
    }
    function reset() {
        closeDropdown();
        errorText = "";
    }
    function handleEscape() {
        if (!dropdown.visible)
            return false;
        keyboardMenu = true;
        dropdown.close();
        return true;
    }
    function openMenu(item, keyboard = false) {
        if (!item || visibleItems.indexOf(item) < 0)
            return;
        closeDropdown();
        errorText = "";
        if (!item.hasMenu || !item.menu) {
            errorText = Tray.title(item) + ": no application menu available";
            console.warn("Tray menu unavailable", item.id || "");
            return;
        }
        menuRequested();
        selectedItem = item;
        keyboardMenu = keyboard;
        restoreMenuFocus = true;
        dropdown.open();
        appMenu.reset(keyboard);
    }
    function activate(item, keyboard = false) {
        if (!item || visibleItems.indexOf(item) < 0)
            return;
        if (item.onlyMenu) {
            openMenu(item, keyboard);
            return;
        }
        closeDropdown();
        errorText = "";
        try {
            item.activate();
        } catch (error) {
            errorText = Tray.title(item) + ": activation failed";
            console.warn("Tray activation failed", item.id || "", String(error));
        }
    }
    contentItem: Column {
        id: contents
        spacing: Style.compactSpacing
        Grid {
            width: parent.width
            columns: root.columns
            spacing: Style.compactSpacing
            Repeater {
                id: apps
                model: appRows
                PopupActionRow {
                    id: app
                    required property var trayItem
                    readonly property var modelData: trayItem
                    required property int index
                    objectName: "trayGridApp-" + index
                    cornerRadius: Style.popupInnerRadius * root.cornerScale
                    width: (root.width - (root.columns - 1) * Style.compactSpacing) / root.columns
                    height: 40
                    padding: 0
                    text: Tray.title(modelData)
                    Accessible.name: text
                    Accessible.description: Tray.status(modelData) + ". Press Menu or Shift+F10 for application menu."
                    Accessible.onPressAction: root.activate(modelData, true)
                    animationsEnabled: root.animationsEnabled
                    onClicked: root.activate(modelData, visualFocus)
                    Keys.onMenuPressed: root.openMenu(modelData, true)
                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier)) {
                            root.openMenu(modelData, true);
                            event.accepted = true;
                        }
                    }
                    TapHandler {
                        acceptedButtons: Qt.RightButton
                        onTapped: root.openMenu(app.modelData, false)
                    }
                    contentItem: Item {
                        TrayItemIcon {
                            anchors.centerIn: parent
                            width: 20
                            height: 20
                            source: app.modelData?.icon || ""
                        }
                    }
                }
            }
        }
        SelectableLabel {
            width: parent.width
            leftPadding: Style.innerInset
            rightPadding: Style.innerInset
            visible: !!text
            text: root.errorText
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: PopupStyle.foreground
            font.pixelSize: Style.secondarySize
        }
    }
    FloatingDropdown {
        id: dropdown
        objectName: "trayGridDropdown"
        trigger: root
        host: root.popupHost || Controls.Overlay.overlay
        animationsEnabled: root.animationsEnabled
        width: Math.min(appMenu.implicitWidth + leftPadding + rightPadding, host ? Math.max(0, host.width - Style.popupShadowPadding * 2) : Infinity)
        horizontalPadding: 8
        verticalPadding: 8
        background: TrayMenuSurface {
            cornerScale: appMenu.cornerScale
        }
        onClosed: {
            appMenu.closeDropdown();
            const index = root.visibleItems.indexOf(root.selectedItem);
            const target = root.restoreMenuFocus && index >= 0 ? apps.itemAt(index) : root.focusFallback || root;
            if (target && target.visible && target.enabled)
                target.forceActiveFocus(root.keyboardMenu ? Qt.TabFocusReason : Qt.MouseFocusReason);
            root.selectedItem = null;
        }
        contentItem: TrayMenu {
            id: appMenu
            selectedItem: root.selectedItem
            cornerScale: root.cornerScale
            animationsEnabled: root.animationsEnabled
            menuSourceComponent: root.menuSourceComponent
            // Bound against host space, not availableHeight: the latter depends
            // on this menu's implicitHeight and would collapse the list to zero.
            maximumHeight: Math.max(dropdown.above, dropdown.below) - dropdown.topPadding - dropdown.bottomPadding
            onDismissRequested: {
                root.keyboardMenu = keyboardNavigation;
                dropdown.close();
            }
        }
    }
}

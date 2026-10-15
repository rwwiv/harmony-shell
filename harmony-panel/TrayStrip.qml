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
    property bool animationsEnabled: true
    property string backing: "tile"
    readonly property string frameVariant: "osd"
    readonly property real popupRadius: Style.trayPopoverRadius
    readonly property int columns: Math.min(8, visibleItems.length)
    readonly property int rows: Math.ceil(visibleItems.length / 8)
    property var visibleItems: []
    property var selectedItem: null
    property bool keyboardMode: false
    property bool keyboardMenu: false
    property bool restoreMenuFocus: false
    property bool warm: false
    property bool hadItems: false
    property bool synchronizing: false
    readonly property bool frozen: hover.hovered || menuOpen
    readonly property bool menuOpen: dropdown.visible
    readonly property Item dropdownSurface: dropdown.surface
    readonly property alias menu: appMenu
    readonly property alias focusGroup: group
    readonly property alias viewport: viewportItem
    readonly property alias edgeFade: trayFade
    readonly property alias scrollIndicator: indicator
    readonly property Item tooltipSurface: {
        for (let i = 0; i < apps.count; ++i) {
            const cell = apps.itemAt(i) as TrayCell;
            if (cell && cell.tooltip.visible)
                return cell.tooltip.background;
        }
        return null;
    }
    signal activated
    signal emptied
    signal trayMenuRequested
    implicitWidth: columns * Style.trayCellPitch + 2 * Style.trayFramePadding
    implicitHeight: Math.min(9, rows) * Style.trayCellPitch + 2 * Style.trayFramePadding
    padding: 0
    background: TrayWell {
        objectName: "trayStripWell"
        visible: root.backing === "well"
    }
    Accessible.role: Accessible.Grouping
    Accessible.name: "Tray apps"
    Accessible.description: Tray.moduleDescription(items)

    function cellAt(index) {
        return apps.itemAt(index) as TrayCell;
    }
    function current(item) {
        return item !== null && Tray.visibleItems(items).indexOf(item) >= 0;
    }
    function syncItems() {
        if (synchronizing)
            return;
        synchronizing = true;
        const focused = group.currentMember as TrayCell;
        const focusedItem = focused ? focused.trayItem : null;
        const quietFocus = focused ? focused.tooltip.quietFocus : true;
        const focusedIndex = group.currentIndex;
        const menuOwnerDeparted = menuOpen && !current(selectedItem);
        const hadFocus = focused && focused.activeFocus || menuOwnerDeparted;
        if (menuOwnerDeparted)
            keyboardMode = keyboardMenu;
        if (selectedItem && !current(selectedItem))
            closeDropdown();
        const next = Tray.slots(visibleItems, items, frozen);
        // Frozen departures clear the role in place, releasing the QObject while
        // preserving that slot and every surviving delegate's coordinates.
        if (frozen && next.length) {
            for (let i = 0; i < next.length; ++i)
                if (appRows.get(i).trayItem !== next[i])
                    appRows.setProperty(i, "trayItem", next[i]);
        } else {
            for (let i = appRows.count - 1; i >= 0; --i)
                if (next.indexOf(appRows.get(i).trayItem) < 0)
                    appRows.remove(i);
            for (let i = 0; i < next.length; ++i) {
                if (i < appRows.count && appRows.get(i).trayItem === next[i])
                    continue;
                let found = -1;
                for (let j = i + 1; j < appRows.count; ++j)
                    if (appRows.get(j).trayItem === next[i]) {
                        found = j;
                        break;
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
        visibleItems = next;
        refreshMembers();
        let index = next.indexOf(focusedItem);
        if (index < 0 || !focusedItem) {
            index = Math.min(Math.max(0, focusedIndex), next.length - 1);
            while (index >= 0 && !next[index])
                --index;
            if (index < 0)
                index = next.findIndex(item => !!item);
        }
        group.currentIndex = index;
        if (hadFocus && index >= 0)
            focusCell(index, next[index] === focusedItem ? quietFocus : true);
        if (Tray.visibleItems(items).length) {
            hadItems = true;
        } else if (hadItems) {
            hadItems = false;
            warm = false;
            emptied();
        }
        synchronizing = false;
    }
    function refreshMembers() {
        const members = [];
        for (let i = 0; i < apps.count; ++i)
            members.push(apps.itemAt(i));
        group.members = members;
        tooltipRefresh.restart();
    }
    function refreshTooltips() {
        for (let i = 0; i < apps.count; ++i)
            cellAt(i).tooltip.updatePosition();
    }
    function focusCell(index, quiet = false) {
        const cell = cellAt(index);
        if (!cell || !cell.enabled)
            return;
        cell.tooltip.quietFocus = quiet;
        group.focusMember(index, keyboardMode ? Qt.TabFocusReason : Qt.MouseFocusReason);
    }
    function closeDropdown() {
        restoreMenuFocus = false;
        appMenu.closeDropdown();
        dropdown.close();
        selectedItem = null;
    }
    function closed() {
        touchpad.stop();
        warm = false;
        closeDropdown();
    }
    function reset() {
        closeDropdown();
        warm = false;
        touchpad.stop();
        viewportItem.contentY = 0;
        for (let i = 0; i < apps.count; ++i)
            (apps.itemAt(i) as TrayCell).failure = "";
        // PanelPopover's keyboard request can set keyboardMode before reset.
        focusCell(visibleItems.findIndex(item => !!item), true);
    }
    function handleEscape() {
        if (!menuOpen)
            return false;
        keyboardMenu = true;
        dropdown.close();
        return true;
    }
    function fail(cell, operation, message, error) {
        cell.failure = message;
        console.warn("Tray " + operation + " failed", cell.trayItem?.id || "", String(error));
    }
    function openMenu(item, keyboard = false) {
        if (!current(item))
            return;
        const cell = cellAt(visibleItems.indexOf(item));
        if (!cell)
            return;
        closeDropdown();
        cell.failure = "";
        try {
            if (!item.hasMenu || !item.menu) {
                fail(cell, "menu", "No application menu available", "missing application menu");
                return;
            }
            selectedItem = item;
            keyboardMenu = keyboard;
            restoreMenuFocus = true;
            trayMenuRequested();
            dropdown.open();
            appMenu.reset(keyboard);
        } catch (error) {
            closeDropdown();
            fail(cell, "menu", "No application menu available", error);
        }
    }
    function activate(item, keyboard = false) {
        if (!current(item))
            return;
        const cell = cellAt(visibleItems.indexOf(item));
        if (!cell)
            return;
        cell.failure = "";
        try {
            if (item.onlyMenu) {
                openMenu(item, keyboard);
                return;
            }
            closeDropdown();
            // Native Activate is asynchronous. This catch covers QML exceptions,
            // not failed D-Bus replies (those are logged by Quickshell).
            item.activate();
            activated();
        } catch (error) {
            fail(cell, "activation", "Activation failed", error);
        }
    }
    onItemsChanged: syncItems()
    onWidthChanged: tooltipRefresh.restart()
    onSelectedItemChanged: if (!selectedItem && menuOpen)
        closeDropdown()
    onFrozenChanged: {
        if (!frozen)
            syncItems();
    }
    Component.onCompleted: syncItems()
    // Owned timers drop deferred layout work when a module switch destroys us.
    Timer {
        id: tooltipRefresh
        interval: 0
        onTriggered: root.refreshTooltips()
    }
    Timer {
        id: memberRefresh
        interval: 0
        onTriggered: root.refreshMembers()
    }
    HoverHandler {
        id: hover
        margin: Style.scrollEdgeFadeSize
    }
    HoverHandler {
        onHoveredChanged: if (!hovered)
            root.warm = false
    }
    ListModel {
        id: appRows
        dynamicRoles: true
    }
    PopupFocusGroup {
        id: group
        axis: "grid"
        columns: 8
        layoutDirection: Qt.RightToLeft
        onlyStop: true
        onNavigationKey: {
            root.keyboardMode = true;
            const cell = root.cellAt(currentIndex);
            if (cell)
                cell.tooltip.quietFocus = false;
        }
        onCurrentMemberChanged: Qt.callLater(root.revealFocus)
    }
    function revealFocus() {
        const cell = group.currentMember;
        if (!cell || !cell.activeFocus)
            return;
        const inset = trayFade.revealInset;
        let position = viewportItem.contentY;
        if (cell.y + grid.y < position + inset)
            position = cell.y + grid.y - inset;
        else if (cell.y + grid.y + cell.height > position + viewportItem.height - inset)
            position = cell.y + grid.y + cell.height - viewportItem.height + inset;
        touchpad.stop();
        viewportItem.contentY = Math.max(0, Math.min(viewportItem.contentHeight - viewportItem.height, position));
    }
    contentItem: Item {
        Flickable {
            id: viewportItem
            objectName: "trayStripViewport"
            anchors.fill: parent
            contentWidth: width
            contentHeight: root.rows * Style.trayCellPitch + 2 * Style.trayFramePadding
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick
            clip: true
            onContentYChanged: {
                root.closeDropdown();
                Qt.callLater(root.refreshTooltips);
            }
            WheelHandler {
                target: null
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => {
                    if (event.pixelDelta.y !== 0 || event.phase !== Qt.NoScrollPhase || event.angleDelta.y === 0) {
                        event.accepted = false;
                        return;
                    }
                    touchpad.stop();
                    touchpad.move(event.angleDelta.y / 120 * Style.trayCellPitch);
                    event.accepted = true;
                }
            }
            TouchpadScrollController {
                id: touchpad
                flickable: viewportItem
                enabled: root.visible && viewportItem.contentHeight > viewportItem.height
            }
            PopupEdgeFade {
                id: trayFade
                view: viewportItem
            }
            Controls.ScrollBar.vertical: PopupScrollIndicator {
                id: indicator
                view: viewportItem
            }
            Grid {
                id: grid
                x: Style.trayFramePadding
                y: Style.trayFramePadding
                width: root.columns * Style.trayCellPitch
                columns: Math.max(1, root.columns)
                layoutDirection: Qt.RightToLeft
                Repeater {
                    id: apps
                    model: appRows
                    onItemAdded: memberRefresh.restart()
                    onItemRemoved: memberRefresh.restart()
                    TrayCell {
                        id: cell
                        required property int index
                        required trayItem
                        tooltip: cellTip
                        objectName: "trayStripCell-" + index
                        width: Style.trayCellPitch
                        height: Style.trayCellPitch
                        keyboardMode: root.keyboardMode
                        backing: root.backing
                        animationsEnabled: root.animationsEnabled
                        menuOpen: root.menuOpen && root.selectedItem === trayItem
                        hitLeft: index % 8 === root.columns - 1 ? Style.trayFramePadding : 0
                        hitRight: index % 8 === 0 ? Style.trayFramePadding : 0
                        hitTop: index < 8 ? Style.trayFramePadding : 0
                        hitBottom: Math.floor(index / 8) === root.rows - 1 ? Style.trayFramePadding : 0
                        onKeyUsed: {
                            root.keyboardMode = true;
                            cellTip.quietFocus = false;
                        }
                        onPointerPressed: root.keyboardMode = false
                        onActivateRequested: keyboard => root.activate(trayItem, keyboard)
                        onMenuRequested: keyboard => root.openMenu(trayItem, keyboard)
                        Item {
                            id: rowAnchor
                            y: -cell.hitTop
                            width: cell.width
                            height: cell.height + cell.hitTop + cell.hitBottom
                        }
                        PopupTooltip {
                            id: cellTip
                            target: cell
                            host: root.popupHost || Controls.Overlay.overlay
                            anchorItem: rowAnchor
                            clampItem: tooltipColumn
                            placement: "below"
                            text: Tray.tooltip(cell.trayItem)
                            descriptionPlainText: Tray.description(cell.trayItem)
                            failurePlainText: cell.failure
                            hovered: cell.hovered
                            pressed: cell.pressed
                            keyboardFocus: cell.visualFocus
                            suppressed: root.menuOpen || !cell.trayItem
                            animationsEnabled: root.animationsEnabled
                            warm: root.warm
                            immediate: cell.failure.length > 0 && (cell.hovered || cell.visualFocus)
                            onVisibleChanged: if (visible && hovered)
                                root.warm = true
                        }
                    }
                }
            }
        }
    }
    Item {
        id: tooltipColumn
        parent: root.popupHost || Controls.Overlay.overlay
        x: parent ? parent.width - Style.popupShadowPadding - width : 0
        width: Style.popupWidth
        height: parent ? parent.height : 0
    }
    Item {
        id: menuBand
        x: root.width - Style.contentWidth
        y: Style.trayFramePadding + Math.floor(Math.max(0, root.visibleItems.indexOf(root.selectedItem)) / 8) * Style.trayCellPitch - viewportItem.contentY
        width: Style.contentWidth
        height: Style.trayCellPitch + (Math.floor(Math.max(0, root.visibleItems.indexOf(root.selectedItem)) / 8) === root.rows - 1 ? Style.trayFramePadding : 0)
        Accessible.name: Tray.tooltip(root.selectedItem)
    }
    FloatingDropdown {
        id: dropdown
        objectName: "trayStripDropdown"
        trigger: menuBand
        host: root.popupHost || Controls.Overlay.overlay
        animationsEnabled: root.animationsEnabled
        entranceFadeEnabled: !root.keyboardMenu
        background: PopupSurface {
            radius: appMenu.popupRadius
        }
        onClosed: {
            appMenu.closeDropdown();
            const index = root.visibleItems.indexOf(root.selectedItem);
            if (root.restoreMenuFocus && root.current(root.selectedItem) && index >= 0) {
                root.keyboardMode = root.keyboardMenu;
                root.focusCell(index, true);
            }
            root.selectedItem = null;
        }
        contentItem: TrayMenu {
            id: appMenu
            Accessible.name: Tray.tooltip(root.selectedItem)
            selectedItem: root.selectedItem
            animationsEnabled: root.animationsEnabled
            menuSourceComponent: root.menuSourceComponent
            maximumHeight: Math.max(dropdown.above, dropdown.below) - dropdown.topPadding - dropdown.bottomPadding
            onDismissRequested: {
                root.keyboardMenu = keyboardNavigation;
                dropdown.close();
            }
        }
    }
}

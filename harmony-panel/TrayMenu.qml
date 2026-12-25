pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "components"
import "components/PanelStyle.js" as Style
import "Tray.js" as Tray

Controls.Control {
    id: root
    font.family: PopupStyle.fontFamily
    property var selectedItem: null
    property Component menuSourceComponent
    property bool sourceEnabled: false
    property bool openedWithKeyboard: false
    property bool keyboardNavigation: false
    property bool animationsEnabled: true
    property real cornerScale: PopupStyle.cornerScale
    readonly property int frameContentPadding: 8
    readonly property int minimumPopupWidth: 220
    readonly property real popupWidth: implicitWidth + 2 * frameContentPadding
    readonly property real popupRadius: Style.popupOuterRadius * cornerScale
    property var currentEntry: null
    property bool rowsReady: false
    property Item scrollAnchorItem: null
    property real scrollAnchorOffset: 0
    property string errorText: ""
    property real maximumHeight: Infinity
    readonly property var menuSource: sourceLoader.item
    readonly property var entries: menuSource ? menuSource.entries : []
    readonly property var rows: menuSource && "rows" in menuSource ? menuSource.rows : entries.map(entry => ({entry: entry, level: 0, parentEntry: null, expanded: false}))
    // Presentation values outlive a collapsed remote branch; its handles do not.
    readonly property var presentationRows: rows.map(row => ({handle: row.entry, level: row.level, parentEntry: row.parentEntry, expanded: row.expanded, text: row.entry.text, enabled: row.entry.enabled, isSeparator: row.entry.isSeparator, buttonType: row.entry.buttonType, checkState: row.entry.checkState, icon: row.entry.icon, hasChildren: row.entry.hasChildren}))
    onPresentationRowsChanged: syncRows()
    signal dismissRequested
    font.pixelSize: Style.primarySize
    // Expanded descendants wrap within the width established by the root items.
    implicitWidth: Math.min(398, Math.max(minimumPopupWidth - 2 * frameContentPadding, ...rows.filter(row => row.level === 0 && !row.entry.isSeparator).map(row => Math.ceil(metrics.advanceWidth(Tray.label(row.entry.text))) + (row.entry.buttonType !== 0 || !!row.entry.icon ? 20 : 0) + (row.entry.hasChildren ? 24 : 6) + 6), actionError.visible ? 200 : 0))
    implicitHeight: contents.implicitHeight
    padding: 0

    ListModel {
        id: menuRows
        dynamicRoles: true
    }
    Timer {
        id: scrollSettled
        interval: Style.disclosureMotionDuration + 32
        onTriggered: {
            menuList.restoreScrollAnchor();
            root.scrollAnchorItem = null;
        }
    }
    Connections {
        target: root.scrollAnchorItem
        function onYChanged() {
            Qt.callLater(menuList.restoreScrollAnchor);
        }
    }
    function clearScrollAnchor() {
        scrollSettled.stop();
        scrollAnchorItem = null;
    }
    function rememberScrollAnchor(next) {
        clearScrollAnchor();
        if (menuList.userScrolling)
            return;
        let firstVisible = null;
        for (let i = 0; i < menuRows.count; ++i) {
            const item = menuList.itemAtIndex(i);
            const handle = menuRows.get(i).record.handle;
            if (!item || item.y + item.height <= menuList.contentY || item.y >= menuList.contentY + menuList.height || !next.some(row => row.handle === handle))
                continue;
            if (!firstVisible)
                firstVisible = item;
            if (handle === currentEntry) {
                firstVisible = item;
                break;
            }
        }
        scrollAnchorItem = firstVisible;
        if (scrollAnchorItem) {
            scrollAnchorOffset = scrollAnchorItem.y - menuList.contentY;
            scrollSettled.restart();
        }
    }
    function syncRows() {
        if (!menuRows || !menuList)
            return;
        const populated = menuRows.count > 0;
        const userScrolling = menuList.userScrolling;
        const scrollPosition = menuList.contentY;
        const next = presentationRows;
        rememberScrollAnchor(next);
        // Match by live handle, not index. Only new descendants get new delegates.
        for (let i = menuRows.count - 1; i >= 0; --i) {
            const previous = menuRows.get(i).record;
            if (!next.some(row => row.handle === previous.handle)) {
                // The remove animation reads only cached paint, never a retired opener.
                const snapshot = Object.assign({}, previous, {handle: null, parentEntry: null});
                cacheDeparture(menuList.itemAtIndex(i), snapshot);
                menuRows.setProperty(i, "record", snapshot);
                menuRows.remove(i);
            }
        }
        for (let i = 0; i < next.length; ++i) {
            let found = -1;
            for (let j = i; j < menuRows.count; ++j) {
                if (menuRows.get(j).record.handle === next[i].handle) {
                    found = j;
                    break;
                }
            }
            if (found < 0)
                menuRows.insert(i, {record: next[i]});
            else {
                if (found !== i)
                    menuRows.move(found, i, 1);
                menuRows.setProperty(i, "record", next[i]);
            }
        }
        menuList.forceLayout();
        menuList.restoreSelection(false);
        if (scrollAnchorItem)
            menuList.restoreScrollAnchor();
        else if (populated && !userScrolling)
            menuList.contentY = Math.max(menuList.originY, Math.min(scrollPosition, menuList.originY + menuList.contentHeight - menuList.height));
        if (next.length)
            Qt.callLater(markRowsReady);
    }
    function markRowsReady() {
        rowsReady = sourceEnabled && menuRows.count > 0;
    }
    function cacheDeparture(item, snapshot) {
        if (item)
            item.retiredRecord = snapshot;
    }
    Component.onCompleted: syncRows()

    FontMetrics {
        id: metrics
        font: root.font
    }
    Connections {
        target: root.currentEntry
        function onEnabledChanged() {
            menuList.restoreSelection();
        }
        function onIsSeparatorChanged() {
            menuList.restoreSelection();
        }
    }

    // PanelPopover calls this on dismissal/ownership transfer, so remote handles
    // never outlive their menu even though the hidden content remains loaded.
    function closeDropdown() {
        menuScroll.stop();
        clearScrollAnchor();
        rowsReady = false;
        sourceEnabled = false;
        currentEntry = null;
    }
    function reset(keyboard = openedWithKeyboard) {
        menuScroll.stop();
        clearScrollAnchor();
        rowsReady = false;
        sourceEnabled = false;
        currentEntry = null;
        keyboardNavigation = keyboard;
        errorText = "";
        sourceEnabled = selectedItem !== null;
        menuList.forceActiveFocus(keyboard ? Qt.TabFocusReason : Qt.MouseFocusReason);
    }
    function choose(entry, keyboard = false) {
        if (!entry || entries.indexOf(entry) < 0 || !entry.enabled || entry.isSeparator)
            return;
        keyboardNavigation = keyboard;
        if (entry.hasChildren) {
            menuScroll.stop();
            currentEntry = entry;
            menuSource.enter(entry);
            menuList.restoreSelection(keyboard);
            menuList.forceActiveFocus(keyboard ? Qt.TabFocusReason : Qt.MouseFocusReason);
        } else {
            try {
                entry.triggered();
            } catch (error) {
                errorText = "Application menu action failed: " + Tray.label(entry.text);
                console.warn("Tray menu action failed", selectedItem?.id || "", entry.text, String(error));
                return;
            }
            root.dismissRequested();
        }
    }
    function back(keyboard = false) {
        menuScroll.stop();
        keyboardNavigation = keyboard;
        const row = rows[entries.indexOf(currentEntry)];
        const parent = row ? row.expanded ? row.entry : row.parentEntry : null;
        if (parent && menuSource && "collapse" in menuSource) {
            currentEntry = parent;
            menuSource.collapse(parent);
        }
        menuList.restoreSelection(keyboard);
        menuList.forceActiveFocus(keyboard ? Qt.TabFocusReason : Qt.MouseFocusReason);
    }
    Loader {
        id: sourceLoader
        active: root.sourceEnabled && root.selectedItem !== null
        sourceComponent: root.menuSourceComponent
        onStatusChanged: if (status === Loader.Error)
            root.errorText = qsTr("Application menu unavailable")
        onLoaded: root.menuSource.menu = Qt.binding(() => root.selectedItem && root.selectedItem.hasMenu ? root.selectedItem.menu : null)
    }
    contentItem: Column {
        id: contents
        spacing: 0
        // A published empty model is distinct from a handle that hasn't published children.
        Item {
            width: parent.width
            implicitHeight: Style.popupDeviceHeight
            visible: root.entries.length === 0 && !actionError.visible
            PopupPending {
                id: opening
                pending: root.sourceEnabled && (sourceLoader.status === Loader.Loading || root.menuSource?.awaitingModel === true)
                readonly property var handle: root.menuSource?.menu
                onHandleChanged: if (pending) {
                    elapsed = false;
                    delay.restart();
                    menuDeadline.expired = false;
                    menuDeadline.restart();
                }
                delay.interval: 1000
            }
            Connections {
                target: opening
                function onPendingChanged() {
                    menuDeadline.expired = false;
                }
            }
            Timer {
                id: menuDeadline
                property bool expired: false
                interval: 5000
                running: opening.pending && !expired
                onTriggered: {
                    expired = true;
                    console.warn("Tray menu snapshot timed out", root.selectedItem?.id || "");
                }
            }
            PopupWaitingMark {
                anchors.centerIn: parent
                visible: opening.marked && !menuDeadline.expired
                color: PopupStyle.secondary
            }
            Controls.Label {
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                visible: menuDeadline.expired || (!!opening.handle && !opening.pending)
                text: menuDeadline.expired ? qsTr("Application menu did not respond") : qsTr("No menu items")
                wrapMode: Text.Wrap
                color: PopupStyle.secondary
                font.pixelSize: Style.secondarySize
            }
        }
        // The view and its indicator are siblings, never positioned Column children.
        Item {
            id: menuFrame
            objectName: "trayMenuFrame"
            implicitWidth: menuList.implicitWidth
            implicitHeight: menuList.implicitHeight
            width: contents.width
        }
        ListView {
            id: menuList
            parent: menuFrame
            PopupEdgeFade {
                view: menuList
            }
            objectName: "trayMenuList"
            readonly property bool userScrolling: dragging || flicking || scrollIndicator.pressed || menuScroll.active || menuScroll.mouseWheel.active || menuScroll.momentumActive || menuScroll.wheelAnimation.running
            width: parent.width
            implicitHeight: Math.min(360, contentHeight, Math.max(0, root.maximumHeight - (actionError.visible ? actionError.height : 0)))
            clip: true
            model: menuRows
            boundsBehavior: Flickable.StopAtBounds
            currentIndex: -1
            highlightMoveDuration: 0
            highlight: null
            function restoreScrollAnchor() {
                if (userScrolling) {
                    root.clearScrollAnchor();
                    return;
                }
                if (!root.scrollAnchorItem)
                    return;
                const minimum = originY;
                const maximum = Math.max(minimum, originY + contentHeight - height);
                contentY = Math.max(minimum, Math.min(maximum, root.scrollAnchorItem.y - root.scrollAnchorOffset));
            }
            onContentHeightChanged: Qt.callLater(restoreScrollAnchor)
            onHeightChanged: Qt.callLater(restoreScrollAnchor)
            onDraggingChanged: if (dragging)
                root.clearScrollAnchor()
            onFlickingChanged: if (flicking)
                root.clearScrollAnchor()
            TouchpadScrollController {
                id: menuScroll
                flickable: menuList
                enabled: root.visible && root.sourceEnabled && menuList.contentHeight > menuList.height
            }
            Connections {
                target: menuScroll
                function onWheel(event) {
                    root.clearScrollAnchor();
                }
            }
            Connections {
                target: menuScroll.mouseWheel
                function onWheel(event) {
                    root.clearScrollAnchor();
                }
            }
            function restoreSelection(reveal = true) {
                currentIndex = root.keyboardNavigation ? root.entries.indexOf(root.currentEntry) : -1;
                if (root.keyboardNavigation && (currentIndex < 0 || !root.entries[currentIndex].enabled || root.entries[currentIndex].isSeparator))
                    moveSelection(1, reveal);
                if (reveal && currentIndex >= 0) {
                    root.clearScrollAnchor();
                    menuScroll.stop();
                    positionViewAtIndex(currentIndex, ListView.Contain);
                }
            }
            function moveSelection(direction, reveal = true) {
                root.keyboardNavigation = true;
                const start = currentIndex < 0 && direction < 0 ? 0 : currentIndex;
                currentIndex = Tray.nextEnabled(root.entries, start, direction);
                root.currentEntry = currentIndex >= 0 ? root.entries[currentIndex] : null;
                if (reveal && currentIndex >= 0) {
                    root.clearScrollAnchor();
                    menuScroll.stop();
                    positionViewAtIndex(currentIndex, ListView.Contain);
                }
            }
            function chooseCurrent() {
                if (currentIndex >= 0 && currentIndex < root.entries.length)
                    root.choose(root.entries[currentIndex], true);
            }
            Keys.onDownPressed: moveSelection(1)
            Keys.onUpPressed: moveSelection(-1)
            Keys.onTabPressed: moveSelection(1)
            Keys.onBacktabPressed: moveSelection(-1)
            Keys.onReturnPressed: chooseCurrent()
            Keys.onEnterPressed: chooseCurrent()
            Keys.onSpacePressed: chooseCurrent()
            Keys.onEscapePressed: {
                root.keyboardNavigation = true;
                root.dismissRequested();
            }
            Keys.onRightPressed: {
                const row = root.rows[currentIndex];
                if (row && row.entry.hasChildren) {
                    if (!row.expanded)
                        chooseCurrent();
                    else if (root.rows[currentIndex + 1]?.level > row.level)
                        moveSelection(1);
                }
            }
            Keys.onLeftPressed: root.back(true)
            Controls.ScrollBar.vertical: PopupScrollIndicator {
                id: scrollIndicator
                view: menuList
                onPressedChanged: if (pressed)
                    root.clearScrollAnchor()
            }
            delegate: PopupActionRow {
                id: entryRow
                required property var record
                required property int index
                property var retiredRecord: null
                readonly property var entry: retiredRecord || record || ({})
                readonly property var row: entry
                readonly property real indent: row.level * 12
                property real revealAmount: 1
                property bool removing: false
                readonly property real naturalHeight: entry?.isSeparator ? 9 : implicitHeight
                clip: true
                opacity: revealAmount
                ListView.onAdd: {
                    if (root.animationsEnabled && root.rowsReady) {
                        revealAmount = 0;
                        reveal.start();
                    }
                }
                ListView.onRemove: {
                    removing = true;
                    if (root.animationsEnabled && root.rowsReady) {
                        reveal.stop();
                        ListView.delayRemove = true;
                        collapse.start();
                    }
                }
                Connections {
                    target: root
                    function onRowsReadyChanged() {
                        if (!root.rowsReady)
                            entryRow.finishDisclosure();
                    }
                    function onAnimationsEnabledChanged() {
                        if (!root.animationsEnabled)
                            entryRow.finishDisclosure();
                    }
                }
                function finishDisclosure() {
                    reveal.complete();
                    collapse.complete();
                    ListView.delayRemove = false;
                }
                NumberAnimation {
                    id: reveal
                    target: entryRow
                    property: "revealAmount"
                    to: 1
                    duration: Style.disclosureMotionDuration
                    easing.type: Easing.InOutCubic
                }
                NumberAnimation {
                    id: collapse
                    target: entryRow
                    property: "revealAmount"
                    to: 0
                    duration: Style.disclosureMotionDuration
                    easing.type: Easing.InOutCubic
                    onFinished: entryRow.ListView.delayRemove = false
                }
                property real checkAmount: entry?.checkState === Qt.Checked ? 1 : 0
                Behavior on checkAmount {
                    enabled: entryRow.motionReady && root.animationsEnabled && entryRow.enabled && entryRow.entry?.checkState !== Qt.PartiallyChecked
                    onEnabledChanged: if (!enabled) {
                        checkFade.complete();
                        entryRow.checkAmount = Qt.binding(() => entryRow.entry?.checkState === Qt.Checked ? 1 : 0);
                    }
                    NumberAnimation {
                        id: checkFade
                        duration: Style.stateMotionDuration
                        easing.type: Easing.OutCubic
                    }
                }
                objectName: "trayEntry-" + index
                width: menuList.width
                height: naturalHeight * revealAmount
                implicitHeight: Math.max(30, contentItem.implicitHeight + topPadding + bottomPadding)
                verticalPadding: Style.smallSpacing
                grouped: true
                cornerRadius: 3 * root.cornerScale
                animationsEnabled: root.animationsEnabled
                keyboardHighlighted: root.keyboardNavigation && menuList.activeFocus && menuList.currentIndex === index
                focusPolicy: Qt.NoFocus
                enabled: !entry?.isSeparator && entry?.enabled === true
                text: entry?.isSeparator ? "" : Tray.label(entry?.text)
                // Plain menus do not reserve an empty icon or submenu gutter.
                leftPadding: 6 + indent + (entry?.buttonType !== 0 || !!entry?.icon ? 20 : 0)
                rightPadding: entry?.hasChildren ? 24 : 6
                background: Rectangle {
                    radius: entryRow.cornerRadius
                    color: !entryRow.enabled ? "transparent" : entryRow.keyboardFocus ? PopupStyle.buttonFocus : entryRow.pointerMotion.mix("transparent", PopupStyle.hoverFill, PopupStyle.buttonPressed)
                }
                Accessible.role: Accessible.MenuItem
                Accessible.checkable: !!entry && !entry.isSeparator && entry.buttonType !== 0
                Accessible.checked: Accessible.checkable && entry?.checkState === Qt.Checked
                Accessible.description: entry?.hasChildren ? row.expanded ? "Expanded submenu" : "Collapsed submenu" : entry?.checkState === Qt.PartiallyChecked ? "Partially checked" : ""
                Accessible.ignored: removing
                onClicked: if (!removing)
                    root.choose(record.handle)
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width - 12
                    height: 1
                    visible: entryRow.entry?.isSeparator === true
                    color: PopupStyle.popupEdge
                }
                Text {
                    font.family: root.font.family
                    x: 6 + entryRow.indent
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !!entryRow.entry && !entryRow.entry.isSeparator && entryRow.entry.buttonType !== 0
                    text: entryRow.entry?.checkState === Qt.PartiallyChecked ? "−" : entryRow.entry?.buttonType === 2 ? "○" : "□"
                    opacity: 1 - entryRow.checkAmount
                    color: entryRow.textColor
                }
                Text {
                    font.family: root.font.family
                    objectName: "traySelectionMark"
                    x: 6 + entryRow.indent
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !!entryRow.entry && !entryRow.entry.isSeparator && entryRow.entry.buttonType !== 0
                    text: entryRow.entry?.buttonType === 2 ? "●" : "✓"
                    opacity: entryRow.checkAmount
                    color: entryRow.textColor
                }
                TrayItemIcon {
                    x: 6 + entryRow.indent
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !entryRow.entry?.isSeparator && entryRow.entry?.buttonType === 0 && !!entryRow.entry?.icon
                    source: entryRow.entry?.icon || ""
                }
                UtilityIcon {
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !entryRow.entry?.isSeparator && entryRow.entry?.hasChildren === true
                    kind: "down"
                    rotation: entryRow.row.expanded ? 0 : -90
                    Behavior on rotation {
                        enabled: root.animationsEnabled && root.rowsReady
                        NumberAnimation {
                            duration: Style.disclosureMotionDuration
                            easing.type: Easing.InOutCubic
                        }
                    }
                    color: entryRow.textColor
                }
            }
        }
        SelectableLabel {
            id: actionError
            width: parent.width
            visible: !!text
            text: root.errorText
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: PopupStyle.foreground
            font.pixelSize: Style.secondarySize
        }
    }
}

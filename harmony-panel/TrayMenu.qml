pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "components"
import "components/PanelStyle.js" as Style
import "Tray.js" as Tray

Controls.Control {
    id: root
    property var selectedItem: null
    property Component menuSourceComponent
    property bool sourceEnabled: false
    property bool openedWithKeyboard: false
    property bool keyboardNavigation: false
    property bool animationsEnabled: true
    property real cornerScale: PopupStyle.cornerScale
    readonly property real popupRadius: Style.popupOuterRadius * cornerScale
    property bool navigating: false
    property int pendingDirection: 0
    property real listOpacity: 1
    property real listOffset: 0
    property string errorText: ""
    property real maximumHeight: Infinity
    readonly property var menuSource: sourceLoader.item
    readonly property var entries: menuSource ? menuSource.entries : []
    signal dismissRequested
    implicitWidth: Style.contentWidth
    implicitHeight: contents.implicitHeight
    padding: 0

    function stopTransition() {
        incoming.stop();
        pendingDirection = 0;
        listOpacity = 1;
        listOffset = 0;
    }
    function startIncoming() {
        if (!pendingDirection || !entries.length || !menuList.count)
            return;
        if (!visible || !sourceEnabled || !animationsEnabled) {
            stopTransition();
            return;
        }
        pendingDirection = 0;
        incoming.start();
    }
    function navigate(direction, entry = null) {
        if (!menuSource)
            return;
        const depth = menuSource.depth;
        stopTransition();
        navigating = true;
        if (direction > 0)
            menuSource.enter(entry);
        else
            menuSource.back();
        navigating = false;
        if (menuSource && menuSource.depth !== depth && animationsEnabled && visible && sourceEnabled) {
            pendingDirection = direction;
            listOpacity = 0;
            listOffset = direction * Style.popupMotionOffset;
            // Coalesce synchronous opener/model changes, then wait for late rows.
            Qt.callLater(startIncoming);
        }
    }
    onEntriesChanged: {
        if (!navigating) {
            if (!pendingDirection)
                stopTransition();
            Qt.callLater(startIncoming);
        }
    }
    onMenuSourceChanged: stopTransition()
    onSelectedItemChanged: stopTransition()
    onSourceEnabledChanged: if (!sourceEnabled)
        stopTransition()
    onVisibleChanged: if (!visible)
        stopTransition()
    onAnimationsEnabledChanged: if (!animationsEnabled)
        stopTransition()
    Connections {
        target: root.menuSource
        function onDepthChanged() {
            if (!root.navigating)
                root.stopTransition();
        }
    }
    ParallelAnimation {
        id: incoming
        NumberAnimation {
            target: root
            property: "listOpacity"
            to: 1
            duration: Style.popupMotionDuration
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: root
            property: "listOffset"
            to: 0
            duration: Style.popupMotionDuration
            easing.type: Easing.OutCubic
        }
    }

    // PanelPopover calls this on dismissal/ownership transfer, so remote handles
    // never outlive their menu even though the hidden content remains loaded.
    function closeDropdown() {
        sourceEnabled = false;
    }
    function reset(keyboard = openedWithKeyboard) {
        sourceEnabled = false;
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
            navigate(1, entry);
            menuList.forceActiveFocus(keyboard ? Qt.TabFocusReason : Qt.MouseFocusReason);
        } else {
            try {
                entry.triggered();
            } catch (error) {
                errorText = "Application menu action failed: " + Tray.label(entry.text);
                console.warn("Tray menu action failed", Tray.title(selectedItem), entry.text, String(error));
                return;
            }
            root.dismissRequested();
        }
    }
    function back(keyboard = false) {
        keyboardNavigation = keyboard;
        navigate(-1);
        if (keyboard && menuList.currentIndex < 0)
            menuList.moveSelection(1);
        menuList.forceActiveFocus(keyboard ? Qt.TabFocusReason : Qt.MouseFocusReason);
    }
    Loader {
        id: sourceLoader
        active: root.sourceEnabled && root.selectedItem !== null
        sourceComponent: root.menuSourceComponent
        onLoaded: root.menuSource.menu = Qt.binding(() => root.selectedItem && root.selectedItem.hasMenu ? root.selectedItem.menu : null)
    }
    contentItem: Column {
        id: contents
        spacing: Style.spacing
        PopupHeader {
            id: menuHeader
            objectName: "trayMenuHeader"
            width: parent.width
            title: Tray.title(root.selectedItem)
        }
        PopupActionRow {
            id: backButton
            objectName: "trayMenuBack"
            width: parent.width
            visible: root.menuSource && root.menuSource.depth > 0
            text: "Back · " + Tray.label(root.menuSource ? root.menuSource.heading : "")
            grouped: true
            animationsEnabled: root.animationsEnabled
            onClicked: root.back(visualFocus)
            Keys.onLeftPressed: root.back(true)
            Keys.onEscapePressed: {
                root.keyboardNavigation = true;
                root.dismissRequested();
            }
        }
        Controls.Label {
            width: parent.width
            topPadding: Style.innerInset
            bottomPadding: Style.innerInset
            leftPadding: 0
            rightPadding: 0
            visible: root.entries.length === 0
            text: "No menu items"
            wrapMode: Text.Wrap
            color: Style.secondary
            font.pixelSize: Style.secondarySize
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
            width: parent.width
            implicitHeight: Math.min(360, contentHeight, Math.max(0, root.maximumHeight - menuHeader.height - contents.spacing - (backButton.visible ? backButton.height + contents.spacing : 0) - (actionError.visible ? actionError.height + contents.spacing : 0)))
            clip: true
            model: root.entries
            // Only the clipped row content moves. Viewport, scrollbar, popup and
            // native mask stay fixed; Qt maps row input through this transform.
            contentItem.opacity: root.listOpacity
            contentItem.transform: Translate {
                x: root.listOffset
            }
            onCountChanged: Qt.callLater(root.startIncoming)
            boundsBehavior: Flickable.StopAtBounds
            currentIndex: -1
            highlightMoveDuration: 0
            highlight: Rectangle {
                visible: root.keyboardNavigation && menuList.activeFocus
                color: PopupStyle.buttonFocus
            }
            function moveSelection(direction) {
                root.keyboardNavigation = true;
                const start = currentIndex < 0 && direction < 0 ? 0 : currentIndex;
                currentIndex = Tray.nextEnabled(root.entries, start, direction);
                if (currentIndex >= 0)
                    positionViewAtIndex(currentIndex, ListView.Contain);
            }
            function chooseCurrent() {
                if (currentIndex >= 0 && currentIndex < root.entries.length)
                    root.choose(root.entries[currentIndex], true);
            }
            onModelChanged: {
                currentIndex = -1;
                if (root.keyboardNavigation)
                    moveSelection(1);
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
                if (currentIndex >= 0 && root.entries[currentIndex] && root.entries[currentIndex].hasChildren)
                    chooseCurrent();
            }
            Keys.onLeftPressed: root.back(true)
            Controls.ScrollBar.vertical: PopupScrollIndicator {
                view: menuList
            }
            delegate: PopupActionRow {
                id: entryRow
                required property var modelData
                required property int index
                readonly property var entry: modelData || ({})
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
                height: entry?.isSeparator ? 9 : implicitHeight
                grouped: true
                animationsEnabled: root.animationsEnabled
                focusPolicy: Qt.NoFocus
                enabled: !entry?.isSeparator && entry?.enabled === true
                text: entry?.isSeparator ? "" : Tray.label(entry?.text)
                // Reserve the semantic icon/check lane even for a plain entry.
                leftPadding: Style.popupMenuIdentityLaneWidth
                rightPadding: Style.popupTrailingActionWidth
                Accessible.role: Accessible.MenuItem
                Accessible.checkable: !!entry && !entry.isSeparator && entry.buttonType !== 0
                Accessible.checked: Accessible.checkable && entry?.checkState === Qt.Checked
                Accessible.description: entry?.hasChildren ? "Submenu" : entry?.checkState === Qt.PartiallyChecked ? "Partially checked" : ""
                onClicked: root.choose(modelData)
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width - 2 * Style.innerInset
                    height: 1
                    visible: entryRow.entry?.isSeparator === true
                    color: PopupStyle.popupEdge
                }
                Text {
                    x: 0
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !!entryRow.entry && !entryRow.entry.isSeparator && entryRow.entry.buttonType !== 0
                    text: entryRow.entry?.checkState === Qt.PartiallyChecked ? "−" : entryRow.entry?.buttonType === 2 ? "○" : "□"
                    opacity: 1 - entryRow.checkAmount
                    color: entryRow.textColor
                }
                Text {
                    objectName: "traySelectionMark"
                    x: 0
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !!entryRow.entry && !entryRow.entry.isSeparator && entryRow.entry.buttonType !== 0
                    text: entryRow.entry?.buttonType === 2 ? "●" : "✓"
                    opacity: entryRow.checkAmount
                    color: entryRow.textColor
                }
                TrayItemIcon {
                    x: 0
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !entryRow.entry?.isSeparator && entryRow.entry?.buttonType === 0 && !!entryRow.entry?.icon
                    source: entryRow.entry?.icon || ""
                }
                UtilityIcon {
                    anchors.right: parent.right
                    anchors.rightMargin: (Style.popupTrailingActionWidth - width) / 2
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !entryRow.entry?.isSeparator && entryRow.entry?.hasChildren === true
                    profile: "ripple"
                    kind: "down"
                    rotation: -90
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
            color: Style.foreground
            font.pixelSize: Style.secondarySize
        }
    }
}

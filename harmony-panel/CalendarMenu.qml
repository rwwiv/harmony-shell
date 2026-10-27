pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "components"
import "components/PanelStyle.js" as Style
import "components/ColorMix.js" as Colors
import "Calendar.js" as Calendar
import "components/ActionCatalogue.js" as Catalogue

Controls.Control {
    id: root
    property bool animationsEnabled: true
    property real cornerScale: PopupStyle.cornerScale
    readonly property real popupRadius: Style.popupOuterRadius * cornerScale
    property date now: new Date(NaN)
    property date selectedDate: now
    property var calendarState: null
    property var urlLauncher: url => Qt.openUrlExternally(url)
    property var accountsRunner: null
    property bool accountsPending: false
    property bool accountsFailed: false
    signal closePopupRequested
    property bool monthFadeTogether: calendarState?.monthFadeTogether ?? true
    onMonthFadeTogetherChanged: if (monthEntrance && agendaEntrance) {
        monthEntrance.settle();
        agendaEntrance.settle();
    }
    property real maximumHeight: Infinity
    readonly property var eventSnapshot: !Calendar.supportedRange(firstDate) ? Calendar.emptySnapshot("", "", "unavailable", "range") : calendarState ? calendarState.snapshot : null
    property var displayedSnapshot: null
    readonly property var presentation: Calendar.presentation(displayedSnapshot)
    readonly property int agendaDays: 5
    property var agendaRows: []
    readonly property bool hasAgendaEvents: agendaRows.some(row => row.event !== null)
    readonly property string agendaStatus: eventSnapshot?.status ?? "loading"
    readonly property color daySectionFill: "transparent"
    readonly property bool available: !isNaN(now.getTime())
    readonly property date firstDate: Calendar.gridStart(selectedDate, locale.firstDayOfWeek)
    property bool pointerSelection: false
    property bool navigating: false
    property bool awaitingNavigation: true
    property bool requestingRange: false
    property bool refreshHeld: false
    property double dayPressUntil: 0
    property bool resetting: false
    readonly property var platformHints: Qt.styleHints
    implicitWidth: Style.contentWidth
    implicitHeight: contents.implicitHeight
    padding: 0
    Accessible.role: Accessible.Dialog
    Accessible.name: "Calendar"
    Accessible.description: [header.title, header.status].filter(text => text.length).join(", ")

    function requestEvents() {
        if (calendarState && available && Calendar.supportedRange(firstDate)) {
            const changesRange = calendarState.first !== Calendar.dateKey(firstDate);
            if (changesRange)
                awaitingNavigation = true;
            requestingRange = true;
            calendarState.requestRange(firstDate);
            requestingRange = false;
        }
    }
    function eventTime(event, date) {
        return Calendar.eventTime(event, date, now, locale, selectedDate);
    }
    function openAccounts() {
        if (accountsPending)
            return;
        accountsFailed = false;
        if (!accountsRunner || accountsRunner.attempted) {
            accountsFailed = true;
            console.warn("harmony-panel: Online Accounts launch unavailable or already running");
            return;
        }
        accountsPending = true;
        accountsRunner.run(Catalogue.get("accounts.online").execution.argv);
    }
    Connections {
        target: root.accountsRunner
        function onFinished(success) {
            if (!root.accountsPending)
                return;
            root.accountsPending = false;
            if (success)
                root.closePopupRequested();
            else
                root.accountsFailed = true;
        }
    }
    function rowKey(row) {
        return row.dayKey + "/" + (row.event ? row.event.id ?? row.event.title : "empty");
    }
    function syncAgenda(force, bypassFreeze) {
        if (!agendaModel)
            return;
        const incoming = Calendar.agendaRows(eventSnapshot, selectedDate, agendaDays);
        const incomingState = Calendar.presentation(eventSnapshot);
        const loading = incomingState.loading;
        const backgroundInvalidation = ["events_changed", "sources_changed"].includes(eventSnapshot?.reason);
        const changedRows = incoming.length !== agendaRows.length || incoming.some((row, i) => row.dayKey !== agendaRows[i]?.dayKey || JSON.stringify(row.event) !== JSON.stringify(agendaRows[i]?.event));
        if (!force && !bypassFreeze && !navigating && !awaitingNavigation && incomingState.listVisible && (!loading || backgroundInvalidation) && changedRows && agendaHover.hovered) {
            refreshHeld = true;
            return;
        }
        refreshHeld = false;
        displayedSnapshot = eventSnapshot;
        const selectedKey = agenda.currentIndex >= 0 && agenda.currentIndex < agendaModel.count ? agendaModel.get(agenda.currentIndex).key : "";
        const previousY = agenda.contentY;
        agendaRows = incoming;
        for (let i = 0; i < incoming.length; ++i) {
            const key = rowKey(incoming[i]);
            const record = JSON.stringify(incoming[i]);
            let found = i;
            while (found < agendaModel.count && agendaModel.get(found).key !== key)
                ++found;
            if (found === agendaModel.count)
                agendaModel.insert(i, {
                    key: key,
                    dayKey: incoming[i].dayKey,
                    record: record
                });
            else {
                if (found !== i)
                    agendaModel.move(found, i, 1);
                if (agendaModel.get(i).record !== record)
                    agendaModel.setProperty(i, "record", record);
            }
        }
        if (agendaModel.count > incoming.length)
            agendaModel.remove(incoming.length, agendaModel.count - incoming.length);
        if (!force && !navigating) {
            const index = incoming.findIndex(row => rowKey(row) === selectedKey);
            agenda.currentIndex = Math.max(0, index);
            agenda.contentY = previousY;
        }
        if (!requestingRange && !navigating && !loading)
            awaitingNavigation = false;
    }
    onEventSnapshotChanged: syncAgenda(false)
    onFirstDateChanged: requestEvents()
    onCalendarStateChanged: requestEvents()
    Component.onCompleted: {
        requestEvents();
        syncAgenda(true);
    }
    function resetAgenda() {
        agendaTouchpad.stop();
        agenda.currentIndex = 0;
        agenda.positionViewAtBeginning();
    }
    function focusSelected(reason) {
        for (let i = 0; i < days.count; ++i) {
            const cell = days.itemAt(i);
            if (Calendar.sameDay(Calendar.addDays(firstDate, i), selectedDate)) {
                cell.forceActiveFocus(reason);
                return;
            }
        }
    }
    function closed() {
        agendaTouchpad.stop();
        accountsPending = false;
        dayClickGuard.stop();
        monthEntrance.settle();
        agendaEntrance.settle();
        refreshHeld = false;
    }
    onSelectedDateChanged: {
        syncAgenda(true);
        resetAgenda();
    }
    function reset(keyboard) {
        resetting = true;
        closed();
        pointerSelection = false;
        selectedDate = now;
        syncAgenda(true);
        resetAgenda();
        openCalendar.launchFailed = false;
        accountsFailed = false;
        dayPressUntil = 0;
        resetting = false;
        // Reacquire day focus even when reset keeps the same selected cell.
        forceActiveFocus(keyboard ? Qt.TabFocusReason : Qt.MouseFocusReason);
        focusSelected(keyboard ? Qt.TabFocusReason : Qt.MouseFocusReason);
    }
    function select(date, focusDay, keyboard) {
        const monthChanged = date.getMonth() !== selectedDate.getMonth() || date.getFullYear() !== selectedDate.getFullYear();
        const changed = !Calendar.sameDay(date, selectedDate);
        pointerSelection = !keyboard && !resetting;
        navigating = true;
        if (focusDay)
            forceActiveFocus(keyboard ? Qt.TabFocusReason : Qt.MouseFocusReason);
        selectedDate = date;
        navigating = false;
        if (keyboard) {
            monthEntrance.settle();
            agendaEntrance.settle();
        } else if (changed && monthChanged) {
            monthEntrance.restart();
            agendaEntrance.settle();
        } else if (changed) {
            monthEntrance.settle();
            if (calendarState)
                agendaEntrance.restart();
        }
        if (focusDay)
            focusSelected(keyboard ? Qt.TabFocusReason : Qt.MouseFocusReason);
    }
    onNowChanged: if (available && isNaN(selectedDate.getTime()))
        selectedDate = now

    ContentEntrance {
        id: monthEntrance
        objectName: "calendarMonthEntrance"
        animationsEnabled: root.animationsEnabled
        active: root.visible && root.enabled
    }
    ContentEntrance {
        id: agendaEntrance
        objectName: "calendarAgendaEntrance"
        animationsEnabled: root.animationsEnabled
        active: root.visible && root.enabled
    }
    PopupPending {
        id: loadingMark
        animationsEnabled: root.animationsEnabled
        pending: root.calendarState !== null && root.presentation.loading
    }
    ListModel {
        id: agendaModel
    }
    Timer {
        id: dayClickGuard
        interval: root.platformHints.mouseDoubleClickInterval
    }
    FontMetrics {
        id: monthFit
        font: header.titleLabel.font
    }
    readonly property string longestMonth: {
        let longest = "";
        let width = 0;
        for (const text of Calendar.monthTitles(selectedDate, locale)) {
            const measured = monthFit.advanceWidth(text);
            if (measured > width) {
                width = measured;
                longest = text;
            }
        }
        return longest;
    }
    Item {
        x: -Style.calendarFreezeMargin
        y: agendaGroup.y + agendaClip.y - Style.calendarFreezeMargin
        width: root.width + 2 * Style.calendarFreezeMargin
        height: agendaClip.height + 2 * Style.calendarFreezeMargin
        visible: root.calendarState !== null && root.presentation.listVisible
        HoverHandler {
            id: agendaHover
            onHoveredChanged: if (!hovered && root.refreshHeld)
                root.syncAgenda(false, true)
        }
    }
    contentItem: Column {
        id: contents
        spacing: Style.spaceGroup
        PopupHeader {
            id: header
            objectName: "calendarHeader"
            width: parent.width
            navigation: "sequence"
            navigationAnimationsEnabled: root.animationsEnabled
            enabled: root.available
            title: root.available ? root.selectedDate.toLocaleDateString(root.locale, "MMMM yyyy") : "Clock unavailable"
            titleFitText: root.longestMonth
            titleLabel.objectName: "calendarMonthHeading"
            titleLabel.font.pixelSize: Style.identitySize
            status: root.calendarState ? root.presentation.status : ""
            previousName: "Previous month"
            nextName: "Next month"
            previousDescription: Calendar.addMonths(root.selectedDate, -1).toLocaleDateString(root.locale, "MMMM yyyy")
            nextDescription: Calendar.addMonths(root.selectedDate, 1).toLocaleDateString(root.locale, "MMMM yyyy")
            onPreviousRequested: root.select(Calendar.addMonths(root.selectedDate, -1), false, backControl.visualFocus)
            onNextRequested: root.select(Calendar.addMonths(root.selectedDate, 1), false, (findNextFocus()).visualFocus)
            function findNextFocus() {
                return backControl.nextItemInFocusChain();
            }
        }
        Column {
            width: parent.width
            spacing: Style.spaceRelated
            Row {
                width: parent.width
                Repeater {
                    model: 7
                    Controls.Label {
                        required property int index
                        width: contents.width / 7
                        height: Style.calendarWeekdayHeight
                        text: root.locale.standaloneDayName((root.locale.firstDayOfWeek + index) % 7, Locale.ShortFormat)
                        font.pixelSize: Style.secondarySize
                        color: Style.secondary
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }
            Grid {
                id: grid
                opacity: monthEntrance.amount
                columns: 7
                width: parent.width
                Accessible.role: Accessible.Table
                Accessible.name: header.title
                Repeater {
                    id: days
                    model: 42
                    Controls.Button {
                        id: cell
                        required property int index
                        readonly property date date: Calendar.addDays(root.firstDate, index)
                        readonly property bool selected: Calendar.sameDay(date, root.selectedDate)
                        readonly property bool today: Calendar.sameDay(date, root.now)
                        readonly property int eventCount: root.presentation.listVisible ? Calendar.eventsOn(root.displayedSnapshot, date).length : 0
                        readonly property bool hasEvents: eventCount > 0
                        property bool motionReady: false
                        property real selectionAmount: selected ? 1 : 0
                        Component.onCompleted: motionReady = true
                        Behavior on selectionAmount {
                            enabled: cell.motionReady && root.animationsEnabled && root.pointerSelection && !root.calendarState && !root.resetting && cell.enabled
                            onEnabledChanged: if (!enabled) {
                                selectionFade.complete();
                                cell.selectionAmount = Qt.binding(() => cell.selected ? 1 : 0);
                            }
                            NumberAnimation {
                                id: selectionFade
                                duration: Style.stateMotionDuration
                                easing.type: Easing.OutCubic
                            }
                        }
                        PointerMotion {
                            id: pointer
                            animationsEnabled: root.animationsEnabled
                            interactive: cell.enabled
                            visualFocus: cell.visualFocus
                            hovered: cell.hovered
                            pressed: cell.down
                        }
                        objectName: "calendarDay" + index
                        width: contents.width / 7
                        height: Style.calendarCellHeight
                        enabled: root.available
                        hoverEnabled: true
                        focusPolicy: selected ? Qt.StrongFocus : Qt.ClickFocus
                        text: root.available ? date.getDate().toString() : ""
                        MouseArea {
                            anchors.fill: parent
                            z: 1
                            enabled: dayClickGuard.running
                            acceptedButtons: Qt.AllButtons
                        }
                        Accessible.name: root.available ? date.toLocaleDateString(root.locale, Locale.LongFormat) : "Unavailable"
                        Accessible.description: root.calendarState && root.presentation.loading ? "" : [today ? "Today" : "", eventCount ? eventCount + (eventCount === 1 ? " event" : " events") : ""].filter(text => text.length).join(", ")
                        Accessible.checkable: true
                        Accessible.checked: selected
                        onClicked: {
                            if (!visualFocus && Date.now() < root.dayPressUntil)
                                return;
                            const outside = date.getMonth() !== root.selectedDate.getMonth() || date.getFullYear() !== root.selectedDate.getFullYear();
                            if (outside && !visualFocus) {
                                root.dayPressUntil = Date.now() + root.platformHints.mouseDoubleClickInterval;
                                dayClickGuard.restart();
                            }
                            root.select(date, true, visualFocus);
                        }
                        Keys.onPressed: event => {
                            let next = root.selectedDate;
                            switch (event.key) {
                            case Qt.Key_Left:
                                next = Calendar.addDays(next, -1);
                                break;
                            case Qt.Key_Right:
                                next = Calendar.addDays(next, 1);
                                break;
                            case Qt.Key_Up:
                                next = Calendar.addDays(next, -7);
                                break;
                            case Qt.Key_Down:
                                next = Calendar.addDays(next, 7);
                                break;
                            case Qt.Key_PageUp:
                                next = Calendar.addMonths(next, event.modifiers & Qt.ControlModifier ? -12 : -1);
                                break;
                            case Qt.Key_PageDown:
                                next = Calendar.addMonths(next, event.modifiers & Qt.ControlModifier ? 12 : 1);
                                break;
                            case Qt.Key_Home:
                                next = Calendar.addDays(next, -(next.getDay() - root.locale.firstDayOfWeek + 7) % 7);
                                break;
                            case Qt.Key_End:
                                next = Calendar.addDays(next, 6 - (next.getDay() - root.locale.firstDayOfWeek + 7) % 7);
                                break;
                            case Qt.Key_Return:
                            case Qt.Key_Enter:
                            case Qt.Key_Space:
                                event.accepted = true;
                                return;
                            default:
                                return;
                            }
                            root.select(next, true, true);
                            event.accepted = true;
                        }
                        contentItem: Controls.Label {
                            id: dayNumber
                            text: cell.text
                            font.pixelSize: Style.primarySize
                            color: Colors.mix(cell.date.getMonth() === root.selectedDate.getMonth() ? Style.foreground : Style.secondary, Style.surface, cell.selectionAmount)
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                        background: Item {
                            Rectangle {
                                id: chip
                                objectName: "calendarChip"
                                anchors.centerIn: parent
                                width: Style.calendarChipWidth
                                height: Style.calendarChipHeight
                                radius: Style.calendarChipRadius * root.cornerScale
                                color: Colors.mix(pointer.mix("transparent", PopupStyle.buttonHover, PopupStyle.buttonPressed), pointer.mix(Style.foreground, PopupStyle.quietHoverText, PopupStyle.quietPressedText), cell.selectionAmount)
                                border.width: cell.today && !cell.selected ? 1 : 0
                                border.color: dayNumber.color
                                Rectangle {
                                    objectName: "calendarTodayInnerRing"
                                    anchors.fill: parent
                                    anchors.margins: Style.calendarTodayInset
                                    visible: cell.today && cell.selected
                                    radius: Math.max(0, chip.radius - Style.calendarTodayInset)
                                    color: "transparent"
                                    border.width: 1
                                    border.color: Style.surface
                                }
                                PopupFocusRing {
                                    active: cell.visualFocus
                                    targetRadius: chip.radius
                                }
                            }
                            Rectangle {
                                objectName: "calendarEventDot"
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: Style.calendarDotBottom
                                width: Style.calendarDotSize
                                height: width
                                radius: width / 2
                                visible: cell.hasEvents
                                color: dayNumber.color
                            }
                        }
                    }
                }
            }
        }
        Column {
            id: agendaGroup
            objectName: "calendarAgendaGroup"
            opacity: agendaEntrance.amount * (root.monthFadeTogether ? monthEntrance.amount : 1)
            width: parent.width
            visible: root.calendarState !== null
            spacing: Style.spaceRelated
            height: Math.max(conditions.height + (conditions.height ? Style.spaceRelated : 0) + Style.calendarAgendaMinimum, Math.min(Style.calendarContentHeight, root.maximumHeight) - y - Style.spaceGroup - footerGroup.implicitHeight)
            Column {
                id: conditions
                width: parent.width
                spacing: Style.spaceRelated
                Repeater {
                    model: root.presentation.conditions
                    Item {
                        id: conditionRow
                        required property var modelData
                        width: conditions.width
                        height: Math.max(conditionText.implicitHeight, accountsCommand.visible ? accountsCommand.implicitHeight : 0)
                        Controls.Label {
                            id: conditionText
                            objectName: "calendarCondition"
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - (accountsCommand.visible ? accountsCommand.width + Style.spaceRelated : 0)
                            text: conditionRow.modelData.accounts && root.accountsFailed ? "Couldn't open. Try again." : conditionRow.modelData.text
                            font.pixelSize: Style.secondarySize
                            color: conditionRow.modelData.error || conditionRow.modelData.accounts && root.accountsFailed ? PopupStyle.error : Style.secondary
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                        }
                        PopupDetailCommand {
                            id: accountsCommand
                            objectName: "calendarAccounts"
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            visible: conditionRow.modelData.accounts
                            animationsEnabled: root.animationsEnabled
                            tier: "quiet"
                            text: "Open Online Accounts"
                            pending: root.accountsPending
                            pendingText: "Opening…"
                            Accessible.name: text
                            Accessible.description: "Opens Online Accounts" + (root.accountsPending ? ". Pending" : "")
                            onClicked: root.openAccounts()
                        }
                    }
                }
            }
            Item {
                id: agendaClip
                x: -Style.focusRingOffset - Style.focusRingWidth
                width: parent.width - 2 * x
                height: Math.max(0, agendaGroup.height - conditions.height - (conditions.height ? Style.spaceRelated : 0))
                visible: root.presentation.listVisible
                clip: true
                ListView {
                    id: agenda
                    objectName: "calendarAgenda"
                    anchors.fill: parent
                    anchors.leftMargin: Style.focusRingOffset + Style.focusRingWidth
                    anchors.rightMargin: Style.focusRingOffset + Style.focusRingWidth
                    clip: false
                    model: agendaModel
                    activeFocusOnTab: visible && root.calendarState !== null
                    boundsBehavior: Flickable.StopAtBounds
                    spacing: 0
                    Accessible.name: "Agenda, " + root.selectedDate.toLocaleDateString(root.locale, "dddd, MMM d") + " to " + Calendar.addDays(root.selectedDate, root.agendaDays - 1).toLocaleDateString(root.locale, "dddd, MMM d")
                    Accessible.description: root.presentation.loading ? "Loading" : root.presentation.listVisible ? "" : "Events unavailable"
                    readonly property real sectionHeaderHeight: Style.calendarHeadingHeight
                    section.property: "dayKey"
                    section.criteria: ViewSection.FullString
                    section.labelPositioning: ViewSection.InlineLabels | ViewSection.CurrentLabelAtStart
                    PopupEdgeFade {
                        view: agenda
                        effectTarget: agendaClip
                    }
                    section.delegate: Item {
                        id: dayHeading
                        required property string section
                        readonly property var dayRow: root.agendaRows.find(row => row.dayKey === section)
                        readonly property bool hasEvents: dayRow !== undefined && dayRow.event !== null
                        readonly property date date: new Date(section + "T12:00:00")
                        objectName: "calendarAgendaDayHeading"
                        width: agenda.width
                        height: Style.calendarHeadingHeight
                        Controls.Label {
                            id: dayLabel
                            objectName: "calendarAgendaDayLabel"
                            anchors.left: parent.left
                            anchors.right: dayDate.left
                            anchors.rightMargin: Style.spaceRelated
                            anchors.verticalCenter: parent.verticalCenter
                            text: Calendar.dayHeading(dayHeading.date, root.now, root.locale)
                            font.pixelSize: Style.groupHeadingSize
                            font.weight: Style.groupHeadingWeight
                            color: Style.foreground
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                        }
                        Controls.Label {
                            id: dayDate
                            objectName: "calendarAgendaDayDate"
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: !dayHeading.hasEvents && dayHeading.dayRow?.status === "ready" ? "No events" : ""
                            font.pixelSize: Style.secondarySize
                            color: Style.secondary
                        }
                        PopupWaitingMark {
                            anchors.right: dayHeading.right
                            anchors.verticalCenter: dayHeading.verticalCenter
                            color: Style.secondary
                            visible: loadingMark.marked && dayHeading.section === Calendar.dateKey(root.selectedDate)
                        }
                        PopupFocusRing {
                            active: !dayHeading.hasEvents && agenda.activeFocus && root.agendaRows[agenda.currentIndex]?.dayKey === dayHeading.section
                        }
                    }
                    WheelHandler {
                        target: null
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        onWheel: event => {
                            if (event.pixelDelta.y !== 0 || event.phase !== Qt.NoScrollPhase || event.angleDelta.y === 0) {
                                event.accepted = false;
                                return;
                            }
                            agendaTouchpad.stop();
                            agendaTouchpad.move(event.angleDelta.y / 120 * 48);
                            event.accepted = true;
                        }
                    }
                    TouchpadScrollController {
                        id: agendaTouchpad
                        objectName: "calendarTouchpadScrollController"
                        flickable: agenda
                        speed: 3.5
                        enabled: root.visible && agenda.contentHeight > agenda.height
                    }
                    Controls.ScrollBar.vertical: PopupScrollIndicator {
                        id: agendaScrollBar
                        objectName: "calendarAgendaScrollBar"
                        view: agenda
                        parent: root
                        visible: agenda.visible && root.calendarState !== null && size < 1
                        anchors.top: undefined
                        anchors.bottom: undefined
                        x: agendaClip.x + agenda.x + agenda.width - width
                        y: agendaGroup.y + agendaClip.y
                        height: agenda.height
                        z: 2
                        onPressedChanged: if (pressed)
                            agendaTouchpad.stop()
                    }
                    Keys.onPressed: event => {
                        agendaTouchpad.stop();
                        switch (event.key) {
                        case Qt.Key_Up:
                            decrementCurrentIndex();
                            break;
                        case Qt.Key_Down:
                            incrementCurrentIndex();
                            break;
                        case Qt.Key_Home:
                            currentIndex = 0;
                            break;
                        case Qt.Key_End:
                            currentIndex = count - 1;
                            break;
                        case Qt.Key_PageUp:
                            agendaTouchpad.move(height);
                            event.accepted = true;
                            return;
                        case Qt.Key_PageDown:
                            agendaTouchpad.move(-height);
                            event.accepted = true;
                            return;
                        case Qt.Key_Left:
                        case Qt.Key_Right:
                        case Qt.Key_Return:
                        case Qt.Key_Enter:
                        case Qt.Key_Space:
                            event.accepted = true;
                            return;
                        default:
                            return;
                        }
                        positionViewAtIndex(currentIndex, ListView.Contain);
                        const entry = itemAtIndex(currentIndex);
                        if (entry)
                            contentY = Math.max(originY, Math.min(contentY, entry.y - sectionHeaderHeight - Style.focusRingOffset - Style.focusRingWidth));
                        event.accepted = true;
                    }
                    delegate: Item {
                        id: entry
                        required property string record
                        required property int index
                        readonly property var modelData: JSON.parse(record)
                        readonly property date date: new Date(modelData.dayKey + "T12:00:00")
                        readonly property bool lastInDay: index === root.agendaRows.length - 1 || root.agendaRows[index + 1]?.dayKey !== modelData.dayKey
                        readonly property bool onScreen: y + Style.calendarEventHeight > agenda.contentY + agenda.sectionHeaderHeight && y < agenda.contentY + agenda.height
                        width: agenda.width
                        implicitHeight: (modelData.event ? Style.calendarEventHeight + Style.spaceRelated : 0) + (lastInDay && index < root.agendaRows.length - 1 ? Style.spaceGroup : 0)
                        Accessible.role: Accessible.ListItem
                        Accessible.name: modelData.event ? modelData.event.title || "Untitled event" : date.toLocaleDateString(root.locale, "dddd, MMM d")
                        Accessible.description: modelData.event ? date.toLocaleDateString(root.locale, "dddd, MMM d") + ", " + root.eventTime(modelData.event, date) : modelData.status === "ready" ? "No events" : ""
                        Item {
                            id: entryClip
                            x: -Style.focusRingOffset - Style.focusRingWidth
                            y: Math.min(entry.height, Math.max(-Style.focusRingOffset - Style.focusRingWidth, agenda.sectionHeaderHeight - (entry.y - agenda.contentY)))
                            width: entry.width - 2 * x
                            height: Math.max(0, entry.height - y)
                            clip: true
                            Controls.Control {
                                id: eventContent
                                x: Style.focusRingOffset + Style.focusRingWidth
                                y: -entryClip.y
                                width: entry.width
                                height: Style.calendarEventHeight
                                visible: entry.modelData.event !== null
                                padding: 0
                                background: Item {
                                    PopupFocusRing {
                                        active: agenda.activeFocus && agenda.currentIndex === entry.index
                                    }
                                }
                                contentItem: Column {
                                    spacing: Style.calendarTimeGap
                                    Controls.Label {
                                        id: eventTitle
                                        width: parent.width
                                        text: entry.modelData.event?.title || "Untitled event"
                                        textFormat: Text.PlainText
                                        font.pixelSize: Style.primarySize
                                        color: Style.foreground
                                        elide: Text.ElideRight
                                    }
                                    Controls.Label {
                                        id: timeLabel
                                        width: parent.width
                                        text: entry.modelData.event ? root.eventTime(entry.modelData.event, entry.date) : ""
                                        textFormat: Text.PlainText
                                        font.pixelSize: Style.secondarySize
                                        font.family: Style.monospaceFontFamily
                                        font.styleName: "Regular"
                                        color: Style.secondary
                                        elide: Text.ElideRight
                                    }
                                }
                                HoverHandler {
                                    id: eventHover
                                }
                                PopupTooltip {
                                    objectName: "calendarEventTooltip"
                                    target: eventContent
                                    text: eventTitle.text
                                    descriptionPlainText: timeLabel.text
                                    textElided: eventTitle.truncated || timeLabel.truncated
                                    hovered: eventHover.hovered
                                    keyboardFocus: agenda.activeFocus && agenda.currentIndex === entry.index
                                    suppressed: !entry.onScreen || !textElided
                                    animationsEnabled: root.animationsEnabled
                                }
                            }
                        }
                    }
                }
            }
        }
        Column {
            id: footerGroup
            width: parent.width
            spacing: Style.spaceRelated
            Controls.Label {
                objectName: "calendarBrowserFailure"
                width: parent.width
                visible: root.calendarState !== null && openCalendar.launchFailed
                text: "Couldn't open the browser."
                font.pixelSize: Style.secondarySize
                color: PopupStyle.error
                textFormat: Text.PlainText
            }
            Item {
                id: footer
                objectName: "calendarFooter"
                width: parent.width
                implicitHeight: Style.popupDetailTargetHeight
                PopupCommand {
                    id: openCalendar
                    property bool launchFailed: false
                    objectName: "calendarWeb"
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(contentItem.implicitWidth, Math.max(0, todayButton.x - Style.spaceRelated))
                    minimumTargetHeight: Style.popupDetailTargetHeight
                    animationsEnabled: root.animationsEnabled
                    tier: "quiet"
                    visible: root.calendarState !== null
                    text: "Open Google Calendar"
                    enabled: root.available
                    Accessible.name: text
                    Accessible.description: "Opens " + root.selectedDate.toLocaleDateString(root.locale, "dddd, MMMM d") + " in your browser"
                    onClicked: {
                        launchFailed = false;
                        launchFailed = !root.urlLauncher("https://calendar.google.com/calendar/r/day/" + root.selectedDate.getFullYear() + "/" + (root.selectedDate.getMonth() + 1) + "/" + root.selectedDate.getDate());
                        if (launchFailed)
                            console.warn("harmony-panel: calendar browser launch failed");
                        else
                            root.closePopupRequested();
                    }
                }
                PopupCommand {
                    id: todayButton
                    animationsEnabled: root.animationsEnabled
                    objectName: "calendarToday"
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: contentItem.implicitWidth
                    minimumTargetHeight: Style.popupDetailTargetHeight
                    tier: "quiet"
                    text: "Go to today"
                    enabled: root.available
                    onClicked: root.select(root.now, true, visualFocus)
                }
            }
        }
    }
}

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
    font.family: PopupStyle.fontFamily
    property var adwaita: null
    readonly property int frameContentPadding: adwaita ? 18 : Style.outerInset
    readonly property color foreground: adwaita?.foreground ?? PopupStyle.foreground
    readonly property color secondary: adwaita?.secondary ?? PopupStyle.secondary
    readonly property color surface: adwaita?.surface ?? PopupStyle.popupSurface
    readonly property color separator: adwaita?.separator ?? PopupStyle.popupEdge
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
    // Schedule horizon: the selected day, then days with events over three weeks.
    readonly property int agendaDays: 21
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
    // Month on the left, agenda on the right.
    implicitWidth: Style.contentWidth + (adwaita && !calendarState ? 0 : Style.calendarPaneGap + Style.calendarAgendaWidth)
    readonly property real popupWidth: implicitWidth + 2 * frameContentPadding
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
        readonly property string rangeStart: root.calendarState?.first ?? ""
        onRangeStartChanged: if (pending) {
            elapsed = false;
            delay.restart();
        }
        animationsEnabled: root.animationsEnabled
        pending: root.visible && root.calendarState !== null && root.presentation.loading
        delay.interval: 1000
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
        x: panes.x + agendaGroup.x - Style.calendarFreezeMargin
        y: panes.y + agendaGroup.y + agendaClip.y - Style.calendarFreezeMargin
        width: agendaGroup.width + 2 * Style.calendarFreezeMargin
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
        spacing: root.adwaita ? 12 : Style.spaceGroup
        Row {
        id: panes
        width: parent.width
        spacing: Style.calendarPaneGap
        Column {
        id: monthPane
        width: Style.contentWidth
        spacing: root.adwaita ? 14 : Style.spaceGroup
        PopupHeader {
            id: header
            adwaita: root.adwaita
            objectName: "calendarHeader"
            width: parent.width
            navigation: root.adwaita ? "centered" : "sequence"
            navigationAnimationsEnabled: root.animationsEnabled
            enabled: root.available
            title: root.available ? root.selectedDate.toLocaleDateString(root.locale, "MMMM yyyy") : "Clock unavailable"
            titleFitText: root.longestMonth
            titleLabel.objectName: "calendarMonthHeading"
            titleLabel.font.pixelSize: root.adwaita ? Style.contentSize : Style.identitySize
            titleLabel.font.weight: root.adwaita ? Font.DemiBold : Font.Normal
            // Status lives at the top of the agenda so the month header never changes height.
            // Keep the default today action with its navigator.
            trailingComponent: root.adwaita ? null : legacyToday
            Component {
                id: legacyToday
                PopupCommand {
                    objectName: "calendarToday"
                    width: contentItem.implicitWidth
                    minimumTargetHeight: Style.popupDetailTargetHeight
                    animationsEnabled: root.animationsEnabled
                    tier: "quiet"
                    text: "Go to today"
                    // Hidden while today is selected; it keeps its space so the title stays put.
                    readonly property bool onToday: Calendar.sameDay(root.selectedDate, root.now)
                    enabled: root.available && !onToday
                    opacity: onToday ? 0 : 1
                    onClicked: root.select(root.now, true, visualFocus)
                }
            }
            previousName: "Previous month"
            nextName: "Next month"
            previousDescription: Calendar.addMonths(root.selectedDate, -1).toLocaleDateString(root.locale, "MMMM yyyy")
            nextDescription: Calendar.addMonths(root.selectedDate, 1).toLocaleDateString(root.locale, "MMMM yyyy")
            onPreviousRequested: root.select(Calendar.addMonths(root.selectedDate, -1), false, backControl.visualFocus)
            onNextRequested: root.select(Calendar.addMonths(root.selectedDate, 1), false, nextControl.visualFocus)
        }
        Column {
            width: parent.width
            spacing: root.adwaita ? 3 : Style.spaceRelated
            Row {
                width: parent.width
                Repeater {
                    model: 7
                    Controls.Label {
                        required property int index
                        width: monthPane.width / 7
                        height: Style.calendarWeekdayHeight
                        text: root.locale.standaloneDayName((root.locale.firstDayOfWeek + index) % 7, Locale.ShortFormat)
                        font.pixelSize: Style.secondarySize
                        color: root.secondary
                        font.weight: root.adwaita ? Font.DemiBold : Font.Normal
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
                        // Up to three distinct event colors, in agenda order.
                        readonly property var dayColors: {
                            if (!root.presentation.listVisible)
                                return [];
                            const colors = [];
                            for (const event of Calendar.eventsOn(root.displayedSnapshot, date)) {
                                const color = event.color || "";
                                if (!colors.includes(color))
                                    colors.push(color);
                            }
                            return colors.slice(0, 3);
                        }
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
                        width: monthPane.width / 7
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
                            color: root.adwaita ? (cell.today ? "#ffffff" : cell.date.getMonth() === root.selectedDate.getMonth() ? root.foreground : root.secondary)
                                : cell.today ? PopupStyle.activeForeground
                                : Colors.mix(cell.date.getMonth() === root.selectedDate.getMonth() ? PopupStyle.foreground : PopupStyle.secondary, PopupStyle.palette.surface.color, cell.selectionAmount)
                            font.weight: root.adwaita && cell.date.getMonth() === root.selectedDate.getMonth() ? Font.DemiBold : Font.Normal
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                        background: Item {
                            Rectangle {
                                id: chip
                                objectName: "calendarChip"
                                anchors.centerIn: parent
                                width: root.adwaita || cell.today ? Math.min(36, cell.width) : Style.calendarChipWidth
                                height: root.adwaita || cell.today ? width : Style.calendarChipHeight
                                radius: root.adwaita || cell.today ? width / 2 : Style.calendarChipRadius * root.cornerScale
                                color: root.adwaita
                                    ? (cell.today ? root.adwaita.accent : Colors.mix(pointer.mix("transparent", root.adwaita.hover, root.adwaita.pressed),
                                        Qt.tint(root.surface, PopupStyle.translucent(root.adwaita.accent, 0.25)), cell.selectionAmount))
                                    : cell.today ? PopupStyle.activeBackground
                                    : Colors.mix(pointer.mix("transparent", PopupStyle.buttonHover, PopupStyle.buttonPressed), pointer.mix(PopupStyle.foreground, PopupStyle.quietHoverText, PopupStyle.quietPressedText), cell.selectionAmount)
                                border.width: root.adwaita && cell.selected && !cell.today ? 1 : 0
                                border.color: root.adwaita?.focus ?? "transparent"
                                Rectangle {
                                    objectName: "calendarTodayInnerRing"
                                    anchors.fill: parent
                                    anchors.margins: Style.calendarTodayInset
                                    visible: cell.today && cell.selected
                                    radius: Math.max(0, chip.radius - Style.calendarTodayInset)
                                    color: "transparent"
                                    border.width: 1
                                    border.color: root.adwaita ? "#ccffffff" : PopupStyle.activeForeground
                                }
                                PopupFocusRing {
                                    active: cell.visualFocus
                                    targetRadius: chip.radius
                                    ringColor: root.adwaita?.focus ?? PopupStyle.focusRingColor
                                }
                            }
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: Style.calendarDotBottom
                                spacing: Style.calendarDotGap
                                visible: cell.hasEvents
                                Repeater {
                                    model: cell.dayColors
                                    Rectangle {
                                        required property string modelData
                                        required property int index
                                        objectName: index === 0 ? "calendarEventDot" : "calendarEventDot" + index
                                        width: Style.calendarDotSize
                                        height: width
                                        radius: width / 2
                                        // Events without a color keep the day number's tone. Others keep
                                        // 3:1 against whatever is behind them: the surface or the selected fill.
                                        color: modelData ? Colors.readable(modelData,
                                            root.adwaita ? (cell.today || cell.selected ? chip.color : root.surface)
                                                : cell.today || cell.selectionAmount > 0.5 ? chip.color : PopupStyle.popupSurface, Style.calendarMarkContrast) : dayNumber.color
                                    }
                                }
                            }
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
            width: Style.calendarAgendaWidth
            visible: root.calendarState !== null
            spacing: Style.spaceRelated
            // As tall as the month beside it; the agenda scrolls within.
            height: Math.max(conditions.height + (conditions.height ? spacing : 0) + Style.calendarAgendaMinimum, monthPane.height)
            Column {
                id: conditions
                width: parent.width
                spacing: Style.spaceRelated
                Controls.Label {
                    objectName: "calendarStatus"
                    width: conditions.width
                    visible: text.length > 0
                    text: root.calendarState ? root.presentation.status : ""
                    font.pixelSize: Style.secondarySize
                    font.weight: Font.DemiBold
                    color: root.secondary
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                }
                Repeater {
                    model: root.presentation.conditions
                    Column {
                        id: conditionRow
                        required property var modelData
                        width: conditions.width
                        spacing: Style.spaceAttached
                        // Messages wrap rather than ellipsize; the action follows on its own line.
                        Controls.Label {
                            id: conditionText
                            objectName: "calendarCondition"
                            width: parent.width
                            text: conditionRow.modelData.accounts && root.accountsFailed ? "Couldn't open. Try again." : conditionRow.modelData.text
                            font.pixelSize: Style.secondarySize
                            color: conditionRow.modelData.error || conditionRow.modelData.accounts && root.accountsFailed ? root.adwaita?.error ?? PopupStyle.error : root.secondary
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                        }
                        PopupDetailCommand {
                            id: accountsCommand
                            adwaita: root.adwaita
                            objectName: "calendarAccounts"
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
                height: Math.max(0, agendaGroup.height - conditions.height - (conditions.height ? agendaGroup.spacing : 0))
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
                    Accessible.description: loadingMark.marked ? "Loading" : root.presentation.loading || root.presentation.listVisible ? "" : "Events unavailable"
                    readonly property real sectionHeaderHeight: Style.calendarHeadingHeight
                    readonly property real sectionBandHeight: root.adwaita ? sectionHeaderHeight : Style.calendarDayBandHeight
                    section.property: "dayKey"
                    section.criteria: ViewSection.FullString
                    section.labelPositioning: ViewSection.InlineLabels | ViewSection.CurrentLabelAtStart
                    // No edge fade: it would wash over the sticky day bands.
                    section.delegate: Item {
                        id: dayHeading
                        required property string section
                        readonly property var dayRow: root.agendaRows.find(row => row.dayKey === section)
                        readonly property bool hasEvents: dayRow !== undefined && dayRow.event !== null
                        readonly property date date: new Date(section + "T12:00:00")
                        objectName: "calendarAgendaDayHeading"
                        width: agenda.width
                        height: Style.calendarHeadingHeight
                        // A tinted band sets each day apart from its events.
                        Rectangle {
                            id: dayBand
                            objectName: "calendarAgendaDayBand"
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            height: agenda.sectionBandHeight
                            color: root.adwaita ? root.surface : PopupStyle.tinted(PopupStyle.popupSurface, Style.popupSectionTint)
                            Rectangle {
                                visible: !!root.adwaita
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                height: 1
                                color: root.separator
                            }
                        }
                        Controls.Label {
                            id: dayLabel
                            objectName: "calendarAgendaDayLabel"
                            anchors.left: parent.left
                            anchors.leftMargin: Style.spaceRelated
                            anchors.right: dayDate.left
                            anchors.rightMargin: Style.spaceRelated
                            anchors.verticalCenter: parent.verticalCenter
                            text: Calendar.dayHeading(dayHeading.date, root.now, root.locale)
                            font.pixelSize: Style.groupHeadingSize
                            font.weight: Font.Bold
                            // Today reads in the accent color.
                            color: root.adwaita ? root.foreground : Calendar.sameDay(dayHeading.date, root.now) ? PopupStyle.activeBackground : PopupStyle.foreground
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                        }
                        Controls.Label {
                            id: dayDate
                            objectName: "calendarAgendaDayDate"
                            anchors.right: parent.right
                            anchors.rightMargin: Style.spaceRelated
                            anchors.verticalCenter: parent.verticalCenter
                            text: !dayHeading.hasEvents && dayHeading.dayRow?.status === "ready" ? "No events" : ""
                            font.pixelSize: Style.secondarySize
                            color: root.secondary
                        }
                        PopupWaitingMark {
                            anchors.right: dayHeading.right
                            anchors.verticalCenter: dayHeading.verticalCenter
                            color: root.secondary
                            visible: loadingMark.marked && dayHeading.section === Calendar.dateKey(root.selectedDate)
                        }
                        PopupFocusRing {
                            parent: dayBand
                            active: !dayHeading.hasEvents && agenda.activeFocus && root.agendaRows[agenda.currentIndex]?.dayKey === dayHeading.section
                            ringColor: root.adwaita?.focus ?? PopupStyle.focusRingColor
                        }
                    }
                    TouchpadScrollController {
                        id: agendaTouchpad
                        objectName: "calendarTouchpadScrollController"
                        flickable: agenda
                        enabled: root.visible && agenda.contentHeight > agenda.height
                    }
                    Controls.ScrollBar.vertical: PopupScrollIndicator {
                        id: agendaScrollBar
                        adwaita: root.adwaita
                        objectName: "calendarAgendaScrollBar"
                        view: agenda
                        parent: root
                        visible: agenda.visible && root.calendarState !== null && size < 1
                        anchors.top: undefined
                        anchors.bottom: undefined
                        // Parented to root: offset by the agenda's pane, not just the clip.
                        x: panes.x + agendaGroup.x + agendaClip.x + agenda.x + agenda.width - width
                        y: panes.y + agendaGroup.y + agendaClip.y
                        height: agenda.height
                        z: 2
                        onPressedChanged: if (pressed)
                            agendaTouchpad.stop()
                    }
                    function activate(index, item) {
                        const link = root.agendaRows[index]?.event?.url;
                        if (!link || !item || !item.enabled || !item.visible || itemAtIndex(index) !== item)
                            return;
                        if (root.urlLauncher(link))
                            root.closePopupRequested();
                        else
                            console.warn("harmony-panel: calendar event link launch failed");
                    }
                    function revealCurrent() {
                        if (!currentItem)
                            return;
                        agendaTouchpad.stop();
                        positionViewAtIndex(currentIndex, ListView.Contain);
                        contentY = Math.max(originY, Math.min(contentY, currentItem.y - sectionHeaderHeight));
                    }
                    onActiveFocusChanged: if (activeFocus)
                        revealCurrent()
                    function rowVisible(row) {
                        return row && row.y >= contentY + sectionHeaderHeight && row.y + Style.calendarEventHeight <= contentY + height;
                    }
                    function page(direction) {
                        // Keep the current row as overlap, then focus the far edge of the page.
                        let next = currentIndex + direction;
                        if (next < 0 || next >= count)
                            return;
                        positionViewAtIndex(currentIndex, direction > 0 ? ListView.Beginning : ListView.End);
                        if (direction > 0)
                            revealCurrent();
                        for (let i = next + direction; i >= 0 && i < count; i += direction) {
                            if (!rowVisible(itemAtIndex(i)))
                                break;
                            next = i;
                        }
                        currentIndex = next;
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
                            page(-1);
                            break;
                        case Qt.Key_PageDown:
                            page(1);
                            break;
                        case Qt.Key_Left:
                        case Qt.Key_Right:
                            event.accepted = true;
                            return;
                        case Qt.Key_Return:
                        case Qt.Key_Enter:
                        case Qt.Key_Space:
                            event.accepted = true;
                            if (!event.isAutoRepeat && currentItem) {
                                if (!rowVisible(currentItem))
                                    revealCurrent();
                                else
                                    activate(currentIndex, currentItem);
                            }
                            return;
                        default:
                            return;
                        }
                        revealCurrent();
                        event.accepted = true;
                    }
                    delegate: Item {
                        id: entry
                        required property string record
                        required property int index
                        readonly property var modelData: JSON.parse(record)
                        readonly property string link: modelData.event?.url ?? ""
                        readonly property date date: new Date(modelData.dayKey + "T12:00:00")
                        readonly property bool lastInDay: index === root.agendaRows.length - 1 || root.agendaRows[index + 1]?.dayKey !== modelData.dayKey
                        readonly property bool onScreen: y + Style.calendarEventHeight > agenda.contentY + agenda.sectionHeaderHeight && y < agenda.contentY + agenda.height
                        width: agenda.width
                        implicitHeight: (modelData.event ? Style.calendarEventHeight + (root.adwaita ? 6 : Style.spaceRelated) : 0)
                            + (lastInDay && index < root.agendaRows.length - 1 ? (root.adwaita ? 12 : Style.spaceGroup) : 0)
                        Accessible.role: link ? Accessible.Link : Accessible.ListItem
                        Accessible.onPressAction: agenda.activate(index, entry)
                        Accessible.name: modelData.event ? modelData.event.title || "Untitled event" : date.toLocaleDateString(root.locale, "dddd, MMM d")
                        Accessible.description: modelData.event ? date.toLocaleDateString(root.locale, "dddd, MMM d") + ", " + root.eventTime(modelData.event, date) : modelData.status === "ready" ? "No events" : ""
                        Item {
                            id: entryClip
                            x: -Style.focusRingOffset - Style.focusRingWidth
                            // The heading's bottom padding leaves room for the first row's ring.
                            y: Math.min(entry.height, Math.max(-Style.focusRingOffset - Style.focusRingWidth, (agenda.sectionHeaderHeight + agenda.sectionBandHeight) / 2 - (entry.y - agenda.contentY)))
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
                                        ringColor: root.adwaita?.focus ?? PopupStyle.focusRingColor
                                    }
                                }
                                contentItem: Row {
                                    spacing: Style.calendarEventBarGap
                                    Rectangle {
                                        objectName: "calendarEventBar"
                                        width: Style.calendarEventBarWidth
                                        height: parent.height
                                        radius: width / 2
                                        color: entry.modelData.event?.color ? Colors.readable(entry.modelData.event.color, root.surface, Style.calendarMarkContrast) : root.secondary
                                    }
                                Column {
                                    width: parent.width - Style.calendarEventBarWidth - Style.calendarEventBarGap
                                    spacing: root.adwaita ? 3 : Style.calendarTimeGap
                                    Controls.Label {
                                        id: eventTitle
                                        width: parent.width
                                        text: entry.modelData.event?.title || "Untitled event"
                                        textFormat: Text.PlainText
                                        font.pixelSize: Style.primarySize
                                        color: root.foreground
                                        elide: Text.ElideRight
                                    }
                                    Controls.Label {
                                        id: timeLabel
                                        width: parent.width
                                        text: entry.modelData.event ? root.eventTime(entry.modelData.event, entry.date) : ""
                                        textFormat: Text.PlainText
                                        font.pixelSize: Style.secondarySize
                                        font.family: root.adwaita ? root.font.family : PopupStyle.monospaceFontFamily
                                        font.styleName: "Regular"
                                        color: root.secondary
                                        elide: Text.ElideRight
                                    }
                                }
                                }
                                HoverHandler {
                                    id: eventHover
                                    cursorShape: entry.link ? Qt.PointingHandCursor : Qt.ArrowCursor
                                }
                                TapHandler {
                                    enabled: !!entry.link
                                    onTapped: agenda.activate(entry.index, entry)
                                }
                                PopupTooltip {
                                    objectName: "calendarEventTooltip"
                                    adwaita: root.adwaita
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
        }
        PopupDetailCommand {
            id: footer
            objectName: "calendarTodayFooter"
            adwaita: root.adwaita
            visible: !!root.adwaita
            enabled: root.available && !Calendar.sameDay(root.selectedDate, root.now)
            animationsEnabled: root.animationsEnabled
            text: qsTr("Go to today")
            tier: "quiet"
            onClicked: root.select(root.now, true, visualFocus)
        }
    }
}

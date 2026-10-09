pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "components"
import "components/PanelStyle.js" as Style
import "components/ColorMix.js" as Colors
import "Calendar.js" as Calendar

Controls.Control {
    id: root
    property bool animationsEnabled: true
    property real cornerScale: PopupStyle.cornerScale
    readonly property real popupRadius: Style.popupOuterRadius * cornerScale
    property date now: new Date(NaN)
    property date selectedDate: now
    property var calendarState: null
    // Native host supplies its available content height, independent of ours.
    property real maximumHeight: Infinity
    readonly property var eventSnapshot: calendarState ? calendarState.snapshot : null
    readonly property int agendaDays: 5
    readonly property var agendaRows: Calendar.agendaRows(eventSnapshot, selectedDate, agendaDays)
    readonly property bool hasAgendaEvents: agendaRows.some(row => row.event !== null)
    readonly property string agendaStatus: agendaRows.length && agendaRows.every(row => row.status === "ready") ? "ready" : agendaRows.some(row => row.status === "stale") ? "stale" : "unavailable"
    readonly property color daySectionFill: Qt.rgba(0.82, 0.79, 0.74, 0.12)
    readonly property bool available: !isNaN(now.getTime())
    readonly property date firstDate: Calendar.gridStart(selectedDate, locale.firstDayOfWeek)
    implicitWidth: Style.contentWidth
    implicitHeight: contents.implicitHeight
    padding: 0

    function requestEvents() {
        if (calendarState && available)
            calendarState.requestRange(firstDate);
    }
    function eventTime(event, date) {
        if (event.allDay)
            return "All day";
        const start = new Date(event.start);
        const end = new Date(event.end);
        const format = value => Calendar.sameDay(value, date) ? value.toLocaleTimeString(locale, Locale.ShortFormat) : value.toLocaleDateString(locale, "MMM d") + " " + value.toLocaleTimeString(locale, Locale.ShortFormat);
        return event.start === event.end ? format(start) : format(start) + " – " + format(end);
    }
    onFirstDateChanged: requestEvents()
    onCalendarStateChanged: requestEvents()
    Component.onCompleted: requestEvents()

    function resetAgenda() {
        agendaTouchpad.stop();
        agenda.currentIndex = 0;
        agenda.positionViewAtBeginning();
    }
    function closed() {
        agendaTouchpad.stop();
        monthEntrance.settle();
        agendaEntrance.settle();
    }
    onSelectedDateChanged: resetAgenda()

    function reset() {
        forceActiveFocus();
        selectedDate = now;
        resetAgenda();
        openCalendar.launchFailed = false;
    }
    function select(date, focusDay) {
        const previousGrid = firstDate.getTime();
        const changed = !Calendar.sameDay(date, selectedDate);
        // Release the previous roving tab stop before changing its focus policy.
        if (focusDay)
            forceActiveFocus();
        selectedDate = date;
        if (previousGrid !== firstDate.getTime())
            monthEntrance.restart();
        if (changed)
            agendaEntrance.restart();
        if (focusDay) {
            for (let i = 0; i < days.count; i++) {
                const cell = days.itemAt(i);
                if (Calendar.sameDay(Calendar.addDays(firstDate, i), selectedDate)) {
                    cell.forceActiveFocus(Qt.TabFocusReason);
                    break;
                }
            }
        }
    }
    // If the provider becomes ready after construction, initialize the selection.
    onNowChanged: if (available && isNaN(selectedDate.getTime()))
        selectedDate = now
    Keys.onPressed: event => {
        if (!available)
            return;
        let next = selectedDate;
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
            next = Calendar.addDays(next, -(next.getDay() - locale.firstDayOfWeek + 7) % 7);
            break;
        case Qt.Key_End:
            next = Calendar.addDays(next, 6 - (next.getDay() - locale.firstDayOfWeek + 7) % 7);
            break;
        default:
            return;
        }
        select(next, true);
        event.accepted = true;
    }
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
    contentItem: Column {
        id: contents
        spacing: Style.spacing
        Row {
            width: parent.width
            PopupActionRow {
                id: previousMonth
                animationsEnabled: root.animationsEnabled
                objectName: "previousMonth"
                width: 32
                height: monthHeading.height
                grouped: true
                horizontalPadding: 8
                contentItem: UtilityIcon {
                    kind: "down"
                    rotation: 90
                    color: previousMonth.textColor
                }
                Accessible.name: "Previous month"
                enabled: root.available
                onClicked: root.select(Calendar.addMonths(root.selectedDate, -1), false)
            }
            Controls.Label {
                id: monthHeading
                objectName: "calendarMonthHeading"
                width: parent.width - 64
                height: Math.max(32, implicitHeight)
                text: root.available ? root.selectedDate.toLocaleDateString(root.locale, "MMMM yyyy") : "Clock unavailable"
                font.pixelSize: Style.popupTitleSize
                wrapMode: Text.Wrap
                color: Style.foreground
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
            PopupActionRow {
                id: nextMonth
                animationsEnabled: root.animationsEnabled
                objectName: "nextMonth"
                width: 32
                height: monthHeading.height
                grouped: true
                horizontalPadding: 8
                contentItem: UtilityIcon {
                    kind: "down"
                    rotation: -90
                    color: nextMonth.textColor
                }
                Accessible.name: "Next month"
                enabled: root.available
                onClicked: root.select(Calendar.addMonths(root.selectedDate, 1), false)
            }
        }
        Column {
            width: parent.width
            Row {
                width: parent.width
                Repeater {
                    model: 7
                    Controls.Label {
                        required property int index
                        width: contents.width / 7
                        height: 28
                        text: root.locale.standaloneDayName((root.locale.firstDayOfWeek + index) % 7, Locale.ShortFormat)
                        font.pixelSize: Style.secondarySize
                        color: Style.secondary
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }
            Grid {
                opacity: monthEntrance.amount
                columns: 7
                width: parent.width
                // Six rows keep the frame stable while navigating any month.
                Repeater {
                    id: days
                    model: 42
                    Controls.Button {
                        id: cell
                        required property int index
                        readonly property date date: Calendar.addDays(root.firstDate, index)
                        readonly property bool selected: Calendar.sameDay(date, root.selectedDate)
                        readonly property bool today: Calendar.sameDay(date, root.now)
                        readonly property bool hasEvents: Calendar.eventsOn(root.eventSnapshot, date).length > 0
                        property bool motionReady: false
                        property real selectionAmount: selected ? 1 : 0
                        Component.onCompleted: motionReady = true
                        Behavior on selectionAmount {
                            enabled: cell.motionReady && root.animationsEnabled && cell.enabled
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
                        height: 36
                        enabled: root.available
                        hoverEnabled: true
                        focusPolicy: selected ? Qt.StrongFocus : Qt.ClickFocus
                        text: root.available ? date.getDate().toString() : ""
                        Accessible.name: root.available ? date.toLocaleDateString(root.locale, Locale.LongFormat) : "Unavailable"
                        Accessible.description: (today ? "Today. " : "") + (hasEvents ? "Has events" : "")
                        Accessible.checkable: true
                        Accessible.checked: selected
                        onClicked: root.select(date, true)
                        contentItem: Controls.Label {
                            text: cell.text
                            font.pixelSize: Style.primarySize
                            color: Colors.mix(cell.date.getMonth() === root.selectedDate.getMonth() ? Style.foreground : Style.secondary, Style.surface, cell.selectionAmount)
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                        background: Rectangle {
                            color: Colors.mix(pointer.mix("transparent", PopupStyle.buttonHover, PopupStyle.buttonPressed), Style.foreground, cell.selectionAmount)
                            border.width: cell.visualFocus ? 2 : cell.today ? 1 : 0
                            border.color: cell.visualFocus ? Style.sliderFocus : Style.foreground
                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 3
                                width: 4
                                height: 4
                                radius: 2
                                visible: cell.hasEvents
                                color: Colors.mix(Style.foreground, Style.surface, cell.selectionAmount)
                            }
                        }
                    }
                }
            }
        }
        Column {
            id: agendaGroup
            opacity: agendaEntrance.amount
            width: parent.width
            visible: root.calendarState !== null
            spacing: Style.compactSpacing
            Item {
                width: parent.width
                // Reserve the unchanged month and footer before sizing the agenda.
                // Extremely short hosts retain one row and use the frame's scroll.
                height: root.hasAgendaEvents ? Math.min(344, agenda.contentHeight, Math.max(64, root.maximumHeight - agendaGroup.y - contents.spacing - footer.implicitHeight)) : agendaEmpty.implicitHeight
                ListView {
                    id: agenda
                    objectName: "calendarAgenda"
                    anchors.fill: parent
                    clip: true
                    model: root.hasAgendaEvents ? root.agendaRows : []
                    activeFocusOnTab: count > 0 || activeFocus
                    onCountChanged: if (!count && activeFocus)
                        root.forceActiveFocus()
                    boundsBehavior: Flickable.StopAtBounds
                    spacing: 0
                    onContentYChanged: if (root.visible && contentHeight > height)
                        agendaScrollActivity.restart()
                    Accessible.name: "Five-day agenda"
                    Accessible.description: root.agendaStatus === "stale" ? "Events offline" : ""
                    readonly property real sectionHeaderHeight: root.agendaRows.some(row => row.dayKey === currentSection && row.event !== null) ? 38 : 36
                    section.property: "dayKey"
                    section.criteria: ViewSection.FullString
                    section.labelPositioning: ViewSection.InlineLabels | ViewSection.CurrentLabelAtStart
                    section.delegate: Rectangle {
                        id: dayHeading
                        required property string section
                        readonly property var dayRow: root.agendaRows.find(row => row.dayKey === section)
                        readonly property bool hasEvents: dayRow !== undefined && dayRow.event !== null
                        readonly property string emptyText: dayRow && dayRow.status === "ready" ? "No events" : dayRow && dayRow.status === "stale" ? "Events offline" : "Events unavailable"
                        readonly property date date: {
                            const parts = section.split("-");
                            return Calendar.day(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2]));
                        }
                        objectName: "calendarAgendaDayHeading"
                        width: agenda.width
                        height: hasEvents ? 38 : 36
                        color: root.daySectionFill
                        border.width: !hasEvents && agenda.activeFocus && root.agendaRows[agenda.currentIndex]?.dayKey === section ? 1 : 0
                        border.color: Style.sliderFocus
                        Controls.Label {
                            id: dayLabel
                            anchors.fill: parent
                            anchors.leftMargin: Style.innerInset
                            anchors.rightMargin: Style.innerInset + dayDate.implicitWidth + Style.compactSpacing
                            verticalAlignment: Text.AlignVCenter
                            text: dayHeading.date.toLocaleDateString(root.locale, "dddd") + (dayHeading.hasEvents ? "" : "  " + dayHeading.date.toLocaleDateString(root.locale, "MMM d")) + (dayHeading.hasEvents && dayHeading.dayRow.status === "stale" ? " · Offline" : "")
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            color: Style.foreground
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                        }
                        Controls.Label {
                            id: dayDate
                            anchors.right: parent.right
                            anchors.rightMargin: Style.innerInset
                            anchors.verticalCenter: parent.verticalCenter
                            text: dayHeading.hasEvents ? dayHeading.date.toLocaleDateString(root.locale, "MMM d") : dayHeading.emptyText
                            font.pixelSize: Style.secondarySize
                            color: Style.secondary
                        }
                        Rectangle {
                            visible: dayHeading.hasEvents
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.leftMargin: Style.innerInset
                            anchors.rightMargin: Style.innerInset
                            height: 1
                            color: root.daySectionFill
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
                    Controls.ScrollBar.vertical: Controls.ScrollBar {
                        id: agendaScrollBar
                        objectName: "calendarAgendaScrollBar"
                        implicitWidth: Style.scrollBarWidth
                        z: 2
                        hoverEnabled: true
                        policy: Controls.ScrollBar.AsNeeded
                        onPressedChanged: if (pressed)
                            agendaTouchpad.stop()
                        // Direct contentY writes do not set Flickable.moving. Keep
                        // native interaction activation and add actual scroll activity.
                        contentItem: Rectangle {
                            implicitWidth: 4
                            implicitHeight: 40
                            color: agendaScrollBar.pressed ? Style.foreground : Style.secondary
                            opacity: 0
                            states: State {
                                name: "active"
                                when: agendaScrollBar.size < 1 && (agendaScrollBar.active || agendaScrollActivity.running)
                                PropertyChanges {
                                    agendaScrollBar.contentItem.opacity: 0.75
                                }
                            }
                            transitions: Transition {
                                from: "active"
                                SequentialAnimation {
                                    PauseAnimation {
                                        duration: 450
                                    }
                                    NumberAnimation {
                                        target: agendaScrollBar.contentItem
                                        property: "opacity"
                                        to: 0
                                        duration: 200
                                    }
                                }
                            }
                        }
                    }
                    Timer {
                        id: agendaScrollActivity
                        interval: 100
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
                        default:
                            return;
                        }
                        positionViewAtIndex(currentIndex, ListView.Contain);
                        // Contain accounts for the viewport, not its sticky header.
                        const entry = itemAtIndex(currentIndex);
                        if (entry)
                            contentY = Math.max(originY, Math.min(contentY, entry.y - sectionHeaderHeight));
                        event.accepted = true;
                    }
                    delegate: Item {
                        id: entry
                        required property var modelData
                        required property int index
                        readonly property bool firstInDay: index === 0 || root.agendaRows[index - 1].dayKey !== modelData.dayKey
                        readonly property bool lastInDay: index === root.agendaRows.length - 1 || root.agendaRows[index + 1].dayKey !== modelData.dayKey
                        width: agenda.width
                        implicitHeight: (modelData.event ? eventContent.implicitHeight : 0) + (lastInDay && index < root.agendaRows.length - 1 ? 16 : 0)
                        Accessible.role: Accessible.ListItem
                        Accessible.name: modelData.event ? modelData.event.title + ". " + root.eventTime(modelData.event, modelData.date) : emptyText
                        readonly property string emptyText: modelData.status === "ready" ? "No events" : modelData.status === "stale" ? "Events offline" : "Events unavailable"
                        Item {
                            id: entryClip
                            // Clip both ink and fill beneath the sticky label, so its
                            // translucent section surface is never composited twice.
                            y: Math.min(entry.height, Math.max(0, agenda.sectionHeaderHeight - (entry.y - agenda.contentY)))
                            width: entry.width
                            height: Math.max(0, entry.height - y)
                            clip: true
                            Controls.Control {
                                id: eventContent
                                y: -entryClip.y
                                width: entry.width
                                visible: entry.modelData.event !== null
                                padding: Style.innerInset
                                topPadding: entry.firstInDay ? 8 : 0
                                bottomPadding: entry.lastInDay ? 12 : 8
                                background: Rectangle {
                                    color: root.daySectionFill
                                    border.width: agenda.activeFocus && agenda.currentIndex === entry.index ? 1 : 0
                                    border.color: Style.sliderFocus
                                }
                                contentItem: Column {
                                    spacing: 0
                                    Controls.Label {
                                        width: parent.width
                                        text: entry.modelData.event ? entry.modelData.event.title : entry.emptyText
                                        textFormat: Text.PlainText
                                        font.pixelSize: entry.modelData.event ? Style.primarySize - 1 : Style.secondarySize
                                        color: entry.modelData.event ? Style.foreground : Style.secondary
                                        wrapMode: Text.Wrap
                                    }
                                    Controls.Label {
                                        width: parent.width
                                        visible: entry.modelData.event !== null
                                        text: entry.modelData.event ? root.eventTime(entry.modelData.event, entry.modelData.date) : ""
                                        textFormat: Text.PlainText
                                        font.pixelSize: Style.secondarySize
                                        font.family: Style.fontFamily
                                        font.styleName: "Regular"
                                        color: Style.secondary
                                        wrapMode: Text.Wrap
                                    }
                                }
                            }
                        }
                    }
                }
                Controls.Label {
                    id: agendaEmpty
                    objectName: "calendarAgendaEmpty"
                    x: Style.innerInset
                    width: parent.width - 2 * Style.innerInset
                    visible: !root.hasAgendaEvents
                    text: root.agendaStatus === "ready" ? "No events" : root.agendaStatus === "stale" ? "Events offline" : "Events unavailable"
                    font.pixelSize: Style.secondarySize
                    color: Style.secondary
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                }
            }
        }
        Item {
            id: footer
            width: parent.width
            implicitHeight: Math.max(openCalendar.visible ? openCalendar.implicitHeight : 0, todayButton.implicitHeight)
            PopupActionRow {
                id: openCalendar
                property bool launchFailed: false
                objectName: "calendarWeb"
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, Math.max(0, todayButton.x - Style.compactSpacing))
                animationsEnabled: root.animationsEnabled
                compact: true
                visible: root.calendarState !== null
                text: launchFailed ? "Couldn't open browser" : "Open calendar"
                enabled: root.available
                Accessible.name: launchFailed ? text : "Open Google Calendar"
                Accessible.description: "Open calendar in your browser for editing"
                onClicked: {
                    launchFailed = !Qt.openUrlExternally("https://calendar.google.com/calendar/r/day/" + root.selectedDate.getFullYear() + "/" + (root.selectedDate.getMonth() + 1) + "/" + root.selectedDate.getDate());
                    if (launchFailed)
                        console.warn("harmony-panel: calendar browser launch failed");
                }
            }
            PopupActionRow {
                id: todayButton
                animationsEnabled: root.animationsEnabled
                objectName: "calendarToday"
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                compact: true
                text: "Today"
                enabled: root.available
                onClicked: root.select(root.now, true)
            }
        }
    }
}

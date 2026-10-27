import QtQuick
import QtTest
import ".."
import "../components"
import "../Calendar.js" as Calendar
import "../components/PanelStyle.js" as Style

TestCase {
    id: testCase
    name: "Calendar"
    visible: true
    when: windowShown
    width: 420
    height: 700
    Component {
        id: menuComponent
        CalendarMenu {
            urlLauncher: url => false
            background: Rectangle {
                color: "#25211d"
            }
        }
    }
    Component {
        id: fillReferenceComponent
        Item {
            required property var view
            required property var menu
            required property var fade
            width: 8
            height: view.height
            Rectangle {
                anchors.fill: parent
                color: parent.menu.background.color
            }
            Item {
                id: swatches
                anchors.fill: parent
                layer.enabled: parent.view.parent.layer.enabled
                layer.effect: ListEdgeFade {
                    fadeSize: Style.scrollEdgeFadeSize
                    fadeTop: swatches.parent.fade.fadeTop
                    fadeBottom: swatches.parent.fade.fadeBottom
                }
                Rectangle {
                    width: 4
                    height: parent.height
                    color: swatches.parent.menu.daySectionFill
                }
            }
        }
    }
    Component {
        id: clockComponent
        ClockButton {}
    }
    Component {
        id: frameComponent
        PanelPopupFrame {
            id: frame
            width: 360
            height: 520
            contentComponent: Component {
                CalendarMenu {
                    urlLauncher: url => false
                    now: new Date(2026, 9, 1)
                    maximumHeight: frame.height - 2 * frame.contentPadding
                }
            }
        }
    }
    Component {
        id: eventStateComponent
        QtObject {
            property int requests: 0
            property bool monthFadeTogether: true
            property string requestedFirst: ""
            property string first: ""
            property var requestedSnapshot: null
            property var snapshot: ({
                    first: "2026-09-27",
                    last: "2026-11-08",
                    status: "ready",
                    events: []
                })
            function requestRange(date) {
                requests++;
                requestedFirst = Calendar.dateKey(date);
                first = requestedFirst;
                if (requestedSnapshot !== null)
                    snapshot = requestedSnapshot;
            }
        }
    }
    function test_agenda_dots_ranges_staleness_and_keyboard_scroll() {
        const state = createTemporaryObject(eventStateComponent, testCase);
        const menu = createTemporaryObject(menuComponent, testCase, {
            now: new Date(2026, 9, 1),
            locale: Qt.locale("en_US"),
            calendarState: state
        });
        compare(state.requestedFirst, "2026-09-27");
        wait(0);
        const height = menu.implicitHeight;
        compare(findChild(menu, "calendarAgenda").count, 5);
        compare(findChild(menu, "calendarAgendaDayDate").text, "No events");
        compare(findChild(menu, "calendarAgenda").itemAtIndex(0).Accessible.name, "Thursday, Oct 1");
        compare(findChild(menu, "calendarAgenda").itemAtIndex(0).Accessible.description, "No events");
        const entries = [];
        for (let i = 0; i < 12; i++)
            entries.push({
                id: String(i).padStart(64, "0"),
                title: "<b>Synthetic event</b> " + i,
                allDay: true,
                start: 0,
                end: 0,
                first: "2026-10-01",
                last: "2026-10-03"
            });
        state.snapshot = {
            first: "2026-09-27",
            last: "2026-11-08",
            status: "ready",
            events: entries
        };
        const agenda = findChild(menu, "calendarAgenda");
        tryCompare(agenda, "count", 27);
        compare(agenda.Accessible.name, "Agenda, Thursday, Oct 1 to Monday, Oct 5");
        compare(agenda.itemAtIndex(0).Accessible.name, "<b>Synthetic event</b> 0");
        compare(agenda.itemAtIndex(0).Accessible.description, "Thursday, Oct 1, " + menu.eventTime(entries[0], new Date(2026, 9, 1)));
        verify(findChild(menu, "calendarDay4").hasEvents);
        compare(findChild(menu, "calendarDay4").Accessible.description, "Today, 12 events");
        verify(findChild(menu, "calendarDay5").hasEvents);
        verify(!findChild(menu, "calendarDay6").hasEvents);
        compare(menu.implicitHeight, height);
        compare(agenda.height, 326);
        verify(agenda.contentHeight > agenda.height);
        agenda.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_End);
        compare(agenda.currentIndex, 26);
        assertDate(menu.selectedDate, 2026, 9, 1);
        state.snapshot = {
            first: "2026-09-27",
            last: "2026-11-08",
            status: "stale",
            events: entries
        };
        compare(menu.agendaStatus, "stale");
        compare(menu.agendaRows.filter(row => row.event !== null).length, 24);
        compare(findChild(menu, "calendarHeader").status, "Offline");
        verify(!findChild(menu, "calendarAgendaDayLabel").text.includes("Offline"));
        state.snapshot = {
            first: "2026-09-27",
            last: "2026-11-08",
            status: "stale",
            events: []
        };
        compare(agenda.count, 5);
        compare(findChild(menu, "calendarHeader").status, "Offline");
        tryCompare(menu, "implicitHeight", height);
        state.snapshot = {
            first: "2026-09-27",
            last: "2026-11-08",
            status: "unavailable",
            events: []
        };
        verify(!menu.hasAgendaEvents);
        compare(findChild(menu, "calendarCondition").text, "Events unavailable");
        verify(!agenda.visible);
        verify(!findChild(menu, "calendarDay4").hasEvents);
        menu.select(new Date(2026, 10, 1), false);
        compare(state.requestedFirst, "2026-11-01");
        compare(menu.implicitHeight, height);
    }
    function test_event_protocol_and_exclusive_end() {
        const event = {
            id: "1".repeat(64),
            title: "Fixture",
            allDay: false,
            start: 1,
            end: 2,
            first: "2026-10-01",
            last: "2026-10-02"
        };
        const snapshot = {
            version: 1,
            id: 1,
            first: "2026-09-27",
            last: "2026-11-08",
            status: "ready",
            events: [event]
        };
        verify(Calendar.validSnapshot(snapshot));
        compare(Calendar.eventsOn(snapshot, new Date(2026, 9, 1)).length, 1);
        compare(Calendar.eventsOn(snapshot, new Date(2026, 9, 2)).length, 0);
        event.title = "bad\ntext";
        verify(!Calendar.validSnapshot(snapshot));
        event.title = "Fixture";
        event.end = -1;
        verify(!Calendar.validSnapshot(snapshot));
        event.end = 2;
        event.title = "x".repeat(160);
        verify(Calendar.validSnapshot(snapshot));
        event.title += "x";
        verify(!Calendar.validSnapshot(snapshot));
    }
    function test_month_navigation_keeps_rendered_agenda() {
        const state = createTemporaryObject(eventStateComponent, testCase);
        state.snapshot = {
            first: "2026-09-01",
            last: "2027-01-01",
            status: "ready",
            events: [
                {
                    title: "Rendered transition appointment",
                    allDay: true,
                    start: 0,
                    end: 0,
                    first: "2026-09-01",
                    last: "2027-01-01"
                }
            ]
        };
        const menu = createTemporaryObject(menuComponent, testCase, {
            now: new Date(2026, 9, 1),
            calendarState: state,
            monthFadeTogether: false,
            locale: Qt.locale("en_US")
        });
        const agenda = findChild(menu, "calendarAgenda");
        waitForRendering(menu);
        compare(agenda.height, 326);
        for (const date of [new Date(2026, 10, 1), new Date(2026, 9, 1)]) {
            agenda.forceActiveFocus(Qt.TabFocusReason);
            agenda.positionViewAtEnd();
            waitForRendering(menu);
            menu.select(date, true);
            const image = grabImage(menu);
            compare(agenda.height, 326, "Navigation collapsed the populated agenda");
            compare(agenda.currentIndex, 0);
            fuzzyCompare(agenda.contentY, agenda.originY, 1);
            let focusedDays = 0;
            for (let i = 0; i < 42; ++i) {
                const cell = findChild(menu, "calendarDay" + i);
                if (cell.activeFocus) {
                    verify(Calendar.sameDay(cell.date, date));
                    focusedDays++;
                }
            }
            compare(focusedDays, 1);
            const origin = agenda.mapToItem(menu, 0, 0);
            const base = image.pixel(0, 0);
            let ink = 0;
            for (let y = 50; y < 300; y++)
                for (let x = 12; x < agenda.width - 12; x++)
                    if (image.pixel(origin.x + x, origin.y + y) !== base)
                        ink++;
            verify(ink > 1000, "Rendered event list was blank after navigation: " + ink);
        }
    }
    function test_rolling_days_cover_boundaries_and_unknown_days() {
        const cases = [
            {
                first: new Date(2024, 1, 27),
                keys: ["2024-02-27", "2024-02-28", "2024-02-29", "2024-03-01", "2024-03-02"]
            },
            {
                first: new Date(2026, 11, 30),
                keys: ["2026-12-30", "2026-12-31", "2027-01-01", "2027-01-02", "2027-01-03"]
            },
            {
                first: new Date(2026, 2, 7),
                keys: ["2026-03-07", "2026-03-08", "2026-03-09", "2026-03-10", "2026-03-11"]
            },
            {
                first: new Date(2026, 9, 31),
                keys: ["2026-10-31", "2026-11-01", "2026-11-02", "2026-11-03", "2026-11-04"]
            }
        ];
        for (const sample of cases) {
            const rows = Calendar.agendaRows(null, sample.first, 5);
            compare(rows.length, 5);
            for (let i = 0; i < 5; i++) {
                compare(rows[i].dayKey, sample.keys[i]);
                compare(rows[i].status, "unavailable");
            }
        }
        // A selected date's five-day range always fits its own six-week grid,
        // including the longest month starting on the last weekday column.
        for (let month = 0; month < 12; month++) {
            for (let weekday = 0; weekday < 7; weekday++) {
                const last = Calendar.day(2024, month + 1, 0);
                verify(Calendar.addDays(last, 5) <= Calendar.addDays(Calendar.gridStart(last, weekday), 42));
            }
        }
        const rows = Calendar.agendaRows({
            first: "2026-12-30",
            last: "2027-01-01",
            status: "ready",
            events: []
        }, new Date(2026, 11, 30), 5);
        compare(rows[1].status, "ready");
        compare(rows[2].dayKey, "2027-01-01");
        compare(rows[2].status, "unavailable");
    }
    function test_v2_protocol_accounts_reasons_spans_and_codepoint_title_bound() {
        const event = {
            id: "a".repeat(64),
            title: "👩".repeat(160),
            allDay: true,
            start: 0,
            end: 0,
            first: "2026-10-01",
            last: "2026-10-02",
            spanFirst: "2026-09-28",
            spanLast: "2026-10-03"
        };
        const snapshot = {
            version: 2,
            id: 1,
            first: "2026-10-01",
            last: "2026-11-12",
            status: "ready",
            events: [event],
            accounts: [],
            offline: false,
            unreadable: 0
        };
        verify(Calendar.validSnapshot(snapshot), "160 astral codepoints fit the helper's title bound");
        event.title += "x";
        verify(!Calendar.validSnapshot(snapshot));
        event.title = "bad\ud800";
        verify(!Calendar.validSnapshot(snapshot));
        event.title = "Fixture";
        event.spanFirst = "2026-10-02";
        verify(!Calendar.validSnapshot(snapshot));
        event.spanFirst = "2026-09-28";
        snapshot.accounts = [
            {
                provider: "google",
                state: "signin",
                selected: false
            }
        ];
        verify(Calendar.validSnapshot(snapshot));
        snapshot.accounts[0].name = "Private account";
        verify(!Calendar.validSnapshot(snapshot));
        delete snapshot.accounts[0].name;
        snapshot.accounts[0].selected = "false";
        verify(!Calendar.validSnapshot(snapshot));
        snapshot.accounts[0].selected = false;
        snapshot.offline = "false";
        verify(!Calendar.validSnapshot(snapshot));
        snapshot.offline = true;
        snapshot.unreadable = -1;
        verify(!Calendar.validSnapshot(snapshot));
        snapshot.unreadable = 1;
        snapshot.status = "stale";
        verify(!Calendar.validSnapshot(snapshot));
        snapshot.reason = "calendar_read_failed";
        verify(Calendar.validSnapshot(snapshot));
        snapshot.reason = "private native message";
        verify(!Calendar.validSnapshot(snapshot));
        snapshot.status = "loading";
        snapshot.reason = "sources_changed";
        verify(Calendar.validSnapshot(snapshot));
    }
    function test_v2_state_mapping_preserves_signin_selection_and_other_conditions() {
        const snapshot = {
            version: 2,
            status: "ready",
            accounts: [],
            offline: false,
            unreadable: 0,
            events: []
        };
        compare(Calendar.snapshotState(snapshot).kind, "ready");
        snapshot.offline = true;
        compare(Calendar.snapshotState(snapshot).kind, "offline");
        snapshot.accounts = [
            {
                provider: "google",
                state: "signin",
                selected: false
            }
        ];
        let state = Calendar.snapshotState(snapshot);
        compare(state.kind, "needs-action");
        compare(state.accounts.length, 1);
        compare(state.accounts[0].provider, "google");
        compare(state.accounts[0].selected, false);
        snapshot.accounts.push({
            provider: "other",
            state: "signin",
            selected: true
        });
        state = Calendar.snapshotState(snapshot);
        compare(state.accounts.length, 2);
        compare(state.accounts[1].provider, "other");
        compare(state.accounts[1].selected, true);
        snapshot.accounts = [];
        snapshot.offline = false;
        snapshot.status = "stale";
        snapshot.reason = "calendar_read_failed";
        compare(Calendar.snapshotState(snapshot).kind, "refresh-failed");
        snapshot.status = "ready";
        snapshot.unreadable = 2;
        compare(Calendar.snapshotState(snapshot).kind, "unreadable");
        compare(Calendar.snapshotState(snapshot).unreadable, 2);
        snapshot.status = "unavailable";
        snapshot.reason = "no_calendars";
        compare(Calendar.snapshotState(snapshot).kind, "no-calendars");
        snapshot.reason = "registry_unavailable";
        compare(Calendar.snapshotState(snapshot).kind, "unavailable");
        snapshot.status = "loading";
        compare(Calendar.snapshotState(snapshot).kind, "unknown");
    }
    function test_range_cache_reducer_is_bounded_lru_and_does_not_mutate_inputs() {
        let cache = [];
        const snapshots = [];
        for (let i = 0; i < 4; ++i)
            snapshots.push({
                first: "range" + i,
                last: "end" + i,
                status: "ready",
                events: []
            });
        for (let i = 0; i < 3; ++i)
            cache = Calendar.cacheRange(cache, snapshots[i]);
        const before = cache;
        compare(Calendar.heldRange(cache, "range0", "end0"), snapshots[0]);
        cache = Calendar.cacheRange(cache, snapshots[0]);
        cache = Calendar.cacheRange(cache, snapshots[3]);
        compare(cache.length, 3);
        compare(before.length, 3);
        compare(before[0], snapshots[0]);
        compare(Calendar.heldRange(cache, "range1", "end1"), null);
        compare(Calendar.heldRange(cache, "range0", "end0"), snapshots[0]);
        compare(Calendar.cacheRange(cache, {
            status: "loading"
        }), cache);
        verify(Calendar.supportedRange(new Date(2026, 9, 1)));
        verify(!Calendar.supportedRange(new Date(1970, 11, 1)));
        verify(!Calendar.supportedRange(new Date(2101, 0, 1)));
        verify(!Calendar.supportedRange(new Date(NaN)));
    }
    function test_preload_cache_has_independent_record_byte_and_chunk_bounds() {
        let cache = [];
        for (let i = 0; i < 30; ++i)
            cache = Calendar.cachePreload(cache, {
                first: String(i),
                last: "end",
                events: []
            });
        compare(cache.length, 25);
        compare(cache[0].first, "5");
        const previous = cache;
        cache = Calendar.cachePreload(cache, cache[0]);
        compare(previous[0].first, "5");
        compare(cache[24].first, "5");
        cache = [];
        const records = Array.from({
            length: 2048
        }, () => ({
                    title: "Bounded"
                }));
        for (let i = 0; i < 5; ++i)
            cache = Calendar.cachePreload(cache, {
                first: String(i),
                last: "end",
                events: records
            });
        compare(cache.length, 4);
        compare(cache[0].first, "1");
        cache = [];
        const large = Array.from({
            length: 2000
        }, () => ({
                    id: "a".repeat(64),
                    title: "👩".repeat(160),
                    allDay: true,
                    first: "2026-10-01",
                    last: "2026-10-02",
                    spanFirst: "2026-10-01",
                    spanLast: "2026-10-02",
                    start: 0,
                    end: 0
                }));
        for (let i = 0; i < 4; ++i)
            cache = Calendar.cachePreload(cache, {
                first: String(i),
                last: "end",
                events: large
            });
        verify(cache.length < 4, "Byte budget must apply before the event-record budget");
        verify(cache.reduce((sum, value) => sum + JSON.stringify(value.events).length * 2, 0) <= 8 * 1024 * 1024);
    }
    function test_agenda_sticky_sections_wheel_and_reset() {
        const state = createTemporaryObject(eventStateComponent, testCase);
        const events = [];
        for (let i = 0; i < 10; i++)
            events.push({
                title: "Synthetic " + i,
                allDay: true,
                start: 0,
                end: 0,
                first: "2026-10-01",
                last: "2026-10-02"
            });
        state.snapshot = {
            first: "2026-09-27",
            last: "2026-11-08",
            status: "ready",
            events: events
        };
        const menu = createTemporaryObject(menuComponent, testCase, {
            now: new Date(2026, 9, 1),
            calendarState: state
        });
        const agenda = findChild(menu, "calendarAgenda");
        const controller = findChild(menu, "calendarTouchpadScrollController");
        tryCompare(agenda, "count", 14);
        compare(controller.flickable, agenda);
        compare(controller.speed, 3.5);
        wait(50);
        compare(agenda.currentSection, "2026-10-01");
        mouseWheel(agenda, 40, 80, 0, -120);
        tryVerify(() => agenda.contentY > agenda.originY);
        agenda.cancelFlick();
        agenda.contentY = agenda.originY + 80;
        wait(50);
        function pinnedHeading(item) {
            if (item.objectName === "calendarAgendaDayHeading" && Math.abs(item.mapToItem(agenda, 0, 0).y) < 1)
                return item;
            for (const child of item.children || []) {
                const found = pinnedHeading(child);
                if (found)
                    return found;
            }
            return null;
        }
        const heading = pinnedHeading(agenda);
        verify(heading !== null);
        compare(heading.section, "2026-10-01");
        // Transparent headings must not expose event ink while pinned.
        const origin = agenda.mapToItem(menu, 0, 0);
        const before = grabImage(menu);
        agenda.contentY += 5;
        wait(30);
        const after = grabImage(menu);
        for (let y = 1; y < Math.floor(heading.height); y++)
            for (let x = 12; x < agenda.width - 16; x++)
                compare(before.pixel(origin.x + x, origin.y + y), after.pixel(origin.x + x, origin.y + y), "Event ink leaked beneath sticky heading");
        agenda.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_End);
        for (let index = 12; index >= 0; index--) {
            keyClick(Qt.Key_Up);
            compare(agenda.currentIndex, index);
            wait(0);
            const entry = agenda.itemAtIndex(index);
            verify(entry.y - agenda.contentY >= agenda.sectionHeaderHeight, "Keyboard selection hidden beneath sticky header");
        }
        controller.velocity = -500;
        controller.momentum.running = true;
        menu.closed();
        verify(!controller.momentumActive);
        menu.select(new Date(2026, 9, 2), false);
        tryCompare(agenda, "count", 5);
        menu.reset();
        tryCompare(agenda, "count", 14);
        tryVerify(() => Math.abs(agenda.contentY - agenda.originY) < 1);
    }
    function test_nested_agenda_wheel_does_not_scroll_popup() {
        const state = createTemporaryObject(eventStateComponent, testCase);
        state.snapshot = {
            first: "2026-09-27",
            last: "2026-11-08",
            status: "ready",
            events: [
                {
                    title: "Synthetic multi-day",
                    allDay: true,
                    start: 0,
                    end: 0,
                    first: "2026-10-01",
                    last: "2026-10-06"
                }
            ]
        };
        const frame = createTemporaryObject(frameComponent, testCase);
        frame.menu.calendarState = state;
        const agenda = findChild(frame, "calendarAgenda");
        const viewport = findChild(frame, "popupViewport");
        wait(50);
        verify(viewport.contentHeight <= viewport.height);
        verify(agenda.contentHeight > agenda.height);
        mouseWheel(agenda, 40, 40, 0, -120);
        tryVerify(() => agenda.contentY > agenda.originY);
        compare(viewport.contentY, 0);
        const position = agenda.contentY;
        mouseWheel(agenda, 40, 40, 0, 120);
        tryVerify(() => agenda.contentY < position);
        compare(viewport.contentY, 0);
    }
    function test_scrollbar_pixels_controller_fade_interrupt_drag_and_keyboard() {
        const state = createTemporaryObject(eventStateComponent, testCase);
        state.snapshot = {
            first: "2026-09-27",
            last: "2026-11-08",
            status: "ready",
            events: Array.from({
                length: 30
            }, (_, i) => ({
                        title: "Synthetic appointment " + i,
                        allDay: true,
                        start: 0,
                        end: 0,
                        first: "2026-10-01",
                        last: "2026-10-02"
                    }))
        };
        const menu = createTemporaryObject(menuComponent, testCase, {
            now: new Date(2026, 9, 1),
            calendarState: state
        });
        const agenda = findChild(menu, "calendarAgenda");
        const controller = findChild(menu, "calendarTouchpadScrollController");
        const bar = findChild(menu, "calendarAgendaScrollBar");
        compare(bar.parent, menu, "The indicator must stay outside the clipped agenda texture");
        compare(bar.mapToItem(menu, 0, 0).y, agenda.mapToItem(menu, 0, 0).y);
        compare(bar.mapToItem(menu, bar.width, 0).x, agenda.mapToItem(menu, agenda.width, 0).x);
        mouseMove(testCase, 410, 690);
        wait(850);
        compare(bar.contentItem.opacity, 0);
        controller.move(-48);
        compare(agenda.moving, false); // Regression: native activation never occurs.
        tryVerify(() => bar.contentItem.opacity > 0.7);
        wait(30);
        const shown = grabImage(menu);
        tryCompare(bar.contentItem, "opacity", 0, 1200);
        wait(30);
        const hidden = grabImage(menu);
        const barOrigin = bar.mapToItem(menu, 0, 0);
        let changedPixels = 0;
        for (let y = Math.ceil(barOrigin.y); y < barOrigin.y + bar.height; y++)
            for (let x = Math.ceil(barOrigin.x); x < barOrigin.x + bar.width; x++)
                if (shown.pixel(x, y) !== hidden.pixel(x, y))
                    changedPixels++;
        verify(changedPixels > 20, "Actual thumb pixels must appear and disappear");

        // A fresh scroll shows full ink at once, and momentum keeps it visible.
        controller.move(-20);
        compare(bar.contentItem.opacity, 1);
        controller.move(-20);
        tryVerify(() => bar.contentItem.opacity > 0.7);
        controller.velocity = -150;
        controller.momentum.running = true;
        wait(800);
        verify(controller.momentumActive);
        verify(bar.contentItem.opacity > 0.7);

        mouseMove(bar, bar.width / 2, bar.contentItem.y + bar.contentItem.height / 2);
        const beforeDrag = agenda.contentY;
        const thumbY = bar.contentItem.y + bar.contentItem.height / 2;
        mousePress(bar, bar.width / 2, thumbY);
        verify(bar.pressed);
        verify(!controller.momentumActive);
        mouseMove(bar, bar.width / 2, thumbY + 25, 50);
        verify(agenda.contentY > beforeDrag);
        mouseRelease(bar, bar.width / 2, thumbY + 25);
        mouseMove(testCase, 410, 690);
        tryCompare(bar.contentItem, "opacity", 0, 1200);
        verify(!bar.hovered);
        verify(!bar.pressed);
        verify(!bar.held);

        agenda.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Home);
        tryVerify(() => bar.contentItem.opacity > 0.7);
        tryCompare(bar.contentItem, "opacity", 0, 1200);
        const beforeWheel = agenda.contentY;
        mouseWheel(agenda, 40, 80, 0, -120);
        compare(agenda.contentY - beforeWheel, 48); // One owner, no native double-step.
        tryVerify(() => bar.contentItem.opacity > 0.7);
        tryCompare(bar.contentItem, "opacity", 0, 1200);
        // Native hover activation still works after repeated custom scrolls.
        mouseMove(bar, bar.width / 2, bar.height / 2);
        tryVerify(() => bar.contentItem.opacity > 0.7);
        mouseMove(testCase, 410, 690);
        tryCompare(bar.contentItem, "opacity", 0, 1200);
    }
    function test_agenda_edge_fade_tracks_extent_with_sticky_heading() {
        const state = createTemporaryObject(eventStateComponent, testCase);
        state.snapshot = {
            first: "2026-09-27",
            last: "2026-11-08",
            status: "ready",
            events: Array.from({
                length: 30
            }, (_, index) => ({
                        id: "fade-" + index,
                        title: "Fade event " + index,
                        allDay: true,
                        start: 0,
                        end: 0,
                        first: "2026-10-01",
                        last: "2026-10-02"
                    }))
        };
        const menu = createTemporaryObject(menuComponent, testCase, {
            now: new Date(2026, 9, 1),
            calendarState: state
        });
        const agenda = findChild(menu, "calendarAgenda");
        tryVerify(() => agenda.contentHeight > agenda.height);
        if (agenda.GraphicsInfo.api === GraphicsInfo.Software) {
            skip("Popup edge fade rendering requires the shader backend");
            return;
        }
        const fade = findChild(menu, "popupEdgeFadeEffect");
        verify(fade !== null);
        verify(agenda.parent.layer.enabled);
        verify(agenda.parent.clip);
        verify(!agenda.clip);
        verify(!fade.fadeTop);
        verify(fade.fadeBottom);
        agenda.positionViewAtIndex(Math.floor(agenda.count / 2), ListView.Beginning);
        tryVerify(() => fade.fadeTop && fade.fadeBottom);
        function pinnedHeading(item) {
            if (item.objectName === "calendarAgendaDayHeading" && Math.abs(item.mapToItem(agenda, 0, 0).y) < 1)
                return item;
            for (const child of item.children || []) {
                const found = pinnedHeading(child);
                if (found)
                    return found;
            }
            return null;
        }
        verify(pinnedHeading(agenda) !== null);
        agenda.positionViewAtEnd();
        // Variable-height delegates refine contentHeight while they are created.
        tryVerify(() => {
            agenda.contentY = Math.max(agenda.originY - agenda.topMargin, agenda.originY + agenda.contentHeight - agenda.height + agenda.bottomMargin);
            return agenda.atYEnd && fade.fadeTop && !fade.fadeBottom;
        });
    }
    Component {
        id: escapeHost
        Item {
            property int dismissals: 0
            Keys.onEscapePressed: dismissals++
            CalendarMenu {
                objectName: "menu"
                urlLauncher: url => false
                now: new Date(2024, 1, 29, 12)
            }
        }
    }
    function assertDate(date, year, month, day) {
        compare(date.getFullYear(), year);
        compare(date.getMonth(), month);
        compare(date.getDate(), day);
    }
    function test_civil_months_and_leap_years() {
        assertDate(Calendar.addMonths(new Date(2024, 0, 31), 1), 2024, 1, 29);
        assertDate(Calendar.addMonths(new Date(2023, 0, 31), 1), 2023, 1, 28);
        assertDate(Calendar.addMonths(new Date(2024, 1, 29), 12), 2025, 1, 28);
        assertDate(Calendar.addMonths(new Date(2024, 0, 31), -1), 2023, 11, 31);
        assertDate(Calendar.addDays(new Date(2024, 2, 10), 1), 2024, 2, 11);
        assertDate(Calendar.addDays(new Date(2024, 10, 3), 1), 2024, 10, 4);
    }
    function test_locale_week_start_and_adjacent_dates() {
        const menu = createTemporaryObject(menuComponent, testCase, {
            now: new Date(2024, 8, 15),
            locale: Qt.locale("en_US")
        });
        assertDate(menu.firstDate, 2024, 8, 1);
        menu.locale = Qt.locale("en_GB");
        assertDate(menu.firstDate, 2024, 7, 26);
        mouseClick(findChild(menu, "calendarDay0"));
        assertDate(menu.selectedDate, 2024, 7, 26);
        compare(findChild(menu, "calendarDay41").date.getDay(), 0);
    }
    function test_midnight_time_only_and_fixed_width() {
        const clock = createTemporaryObject(clockComponent, testCase, {
            now: new Date(2026, 8, 29, 23, 59)
        });
        compare(clock.timeText, "11:59 PM");
        const width = clock.width;
        const previousHint = clock.hint;
        clock.now = new Date(2026, 8, 30, 0, 0);
        compare(clock.timeText, "12:00 AM");
        compare(clock.width, width);
        verify(clock.hint !== previousHint);
        clock.now = new Date(2026, 8, 30, 12, 1);
        compare(clock.timeText, "12:01 PM");
        verify(!clock.timeText.includes("2026"));
    }
    function test_selection_today_midnight_and_stable_month_height() {
        const menu = createTemporaryObject(menuComponent, testCase, {
            now: new Date(2024, 1, 29, 23, 59),
            locale: Qt.locale("en_US")
        });
        menu.reset();
        wait(0);
        const height = menu.implicitHeight;
        mouseClick(findChild(menu, "headerNext"));
        assertDate(menu.selectedDate, 2024, 2, 29);
        compare(menu.implicitHeight, height);
        menu.now = new Date(2024, 2, 1, 0, 0);
        assertDate(menu.selectedDate, 2024, 2, 29);
        const today = findChild(menu, "calendarDay5");
        verify(today.today && !today.selected);
        mouseClick(findChild(menu, "calendarToday"));
        assertDate(menu.selectedDate, 2024, 2, 1);
        verify(today.today && today.selected && today.activeFocus);
        menu.reset();
        verify(today.activeFocus);
        verify(!today.visualFocus);
    }
    function test_keyboard_week_month_year_and_escape_once() {
        const host = createTemporaryObject(escapeHost, testCase);
        const menu = findChild(host, "menu");
        menu.locale = Qt.locale("en_GB");
        menu.reset();
        keyClick(Qt.Key_Right);
        assertDate(menu.selectedDate, 2024, 2, 1);
        keyClick(Qt.Key_Up);
        assertDate(menu.selectedDate, 2024, 1, 23);
        keyClick(Qt.Key_Home);
        assertDate(menu.selectedDate, 2024, 1, 19);
        keyClick(Qt.Key_End);
        assertDate(menu.selectedDate, 2024, 1, 25);
        keyClick(Qt.Key_PageDown);
        assertDate(menu.selectedDate, 2024, 2, 25);
        keyClick(Qt.Key_PageUp, Qt.ControlModifier);
        assertDate(menu.selectedDate, 2023, 2, 25);
        keyClick(Qt.Key_Escape);
        compare(host.dismissals, 1);
    }
    function test_unavailable_then_ready() {
        const menu = createTemporaryObject(menuComponent, testCase);
        verify(!menu.available);
        verify(!findChild(menu, "calendarToday").enabled);
        compare(findChild(menu, "calendarMonthHeading").text, "Clock unavailable");
        verify(!findChild(menu, "calendarWeb").enabled);
        verify(!findChild(menu, "headerPrevious").enabled);
        verify(!findChild(menu, "headerNext").enabled);
        menu.now = new Date(2026, 8, 29);
        verify(menu.available);
        assertDate(menu.selectedDate, 2026, 8, 29);
    }
    function test_quiet_controls_retain_hover_focus_and_activation() {
        const menu = createTemporaryObject(menuComponent, testCase, {
            now: new Date(2026, 9, 1),
            locale: Qt.locale("en_US"),
            animationsEnabled: false
        });
        menu.reset();
        compare(findChild(menu, "calendarMonthHeading").font.pixelSize, 18);
        compare(menu.popupRadius, 8);
        mouseMove(testCase, 410, 510);
        for (const name of ["headerPrevious", "headerNext", "calendarToday"]) {
            const button = findChild(menu, name);
            compare(button.background.color.a, 0);
            if (name === "calendarToday")
                compare(button.width, button.contentItem.implicitWidth);
            else
                compare(button.width, Style.popupTrailingActionWidth);
            verify(!findChild(button, "popupFocusRing").visible);
            mouseMove(button);
            verify(button.hovered);
            compare(button.background.color, PopupStyle.hoverFill);
            compare(button.textColor, PopupStyle.quietHoverText);
            mouseMove(testCase, 410, 510);
            button.forceActiveFocus(Qt.TabFocusReason);
            verify(button.visualFocus);
            const ring = findChild(button, "popupFocusRing");
            verify(ring.visible);
            compare(ring.border.width, Style.focusRingWidth);
            compare(ring.border.color, Style.focusRingColor);
            fuzzyCompare(button.background.color.a, 0.03, 0.001);
            compare(button.textColor, PopupStyle.quietHoverText);
            menu.reset();
        }
        const previous = findChild(menu, "headerPrevious");
        previous.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        assertDate(menu.selectedDate, 2026, 8, 1);
        mouseClick(findChild(menu, "headerNext"));
        assertDate(menu.selectedDate, 2026, 9, 1);
        mouseClick(findChild(menu, "headerNext"));
        assertDate(menu.selectedDate, 2026, 10, 1);
        findChild(menu, "calendarToday").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        assertDate(menu.selectedDate, 2026, 9, 1);
        verify(findChild(menu, "calendarDay4").activeFocus);
    }
    Component {
        id: closeSpyComponent
        SignalSpy {
            signalName: "closePopupRequested"
        }
    }
    Component {
        id: accountsRunnerComponent
        QtObject {
            signal finished(bool success)
            property bool attempted: false
            property bool started: false
            property int requests: 0
            property var command: []
            function run(argv) {
                attempted = true;
                started = false;
                requests++;
                command = argv;
            }
            function complete(success) {
                attempted = false;
                finished(success);
            }
        }
    }
    function handoffMenu(runner) {
        const state = createTemporaryObject(eventStateComponent, testCase);
        state.snapshot = Object.assign({}, state.snapshot, {
            version: 2,
            accounts: [
                {
                    provider: "google",
                    state: "signin",
                    selected: false
                }
            ],
            offline: false,
            unreadable: 0
        });
        return createTemporaryObject(menuComponent, testCase, {
            now: new Date(2026, 9, 1),
            locale: Qt.locale("en_US"),
            calendarState: state,
            accountsRunner: runner,
            animationsEnabled: false
        });
    }
    function test_browser_failure_retry_success_and_today_keep_fixed_footer() {
        const menu = handoffMenu(null);
        const spy = createTemporaryObject(closeSpyComponent, testCase, {
            target: menu
        });
        verify(spy.valid);
        const footer = findChild(menu, "calendarFooter");
        const web = findChild(menu, "calendarWeb");
        const today = findChild(menu, "calendarToday");
        const calls = [];
        let accepted = false;
        menu.urlLauncher = url => {
            verify(!web.launchFailed, "A retry clears the previous failure before dispatch");
            calls.push(url);
            return accepted;
        };
        wait(0);
        const footerY = footer.mapToItem(menu, 0, 0).y;
        const viewport = findChild(menu, "calendarAgenda");
        const viewportHeight = viewport.height;
        menu.select(new Date(2026, 9, 2), false, true);
        mouseClick(web);
        compare(calls, ["https://calendar.google.com/calendar/r/day/2026/10/2"]);
        compare(spy.count, 0);
        verify(web.launchFailed);
        const failure = findChild(menu, "calendarBrowserFailure");
        verify(failure.visible);
        compare(failure.text, "Couldn't open the browser.");
        compare(failure.color, PopupStyle.error);
        verify(waitForRendering(menu));
        verify(failure.mapToItem(menu, 0, failure.height).y <= footerY, "Failure bottom " + failure.mapToItem(menu, 0, failure.height).y + ", footer top " + footerY);
        verify(viewport.height < viewportHeight);
        compare(footer.mapToItem(menu, 0, 0).y, footerY);
        compare(menu.implicitHeight, 680);
        compare(web.text, "Open Google Calendar");
        compare(today.text, "Go to today");
        mouseClick(today);
        assertDate(menu.selectedDate, 2026, 9, 1);
        compare(spy.count, 0);
        accepted = true;
        mouseClick(web);
        compare(spy.count, 1);
        verify(!web.launchFailed);
        menu.closed();
        menu.reset();
        accepted = false;
        mouseClick(web);
        verify(web.launchFailed);
        compare(spy.count, 1);
        menu.closed();
        menu.reset();
        verify(!web.launchFailed);
        verify(!failure.visible);
        accepted = true;
        mouseClick(web);
        compare(calls.length, 4);
        compare(spy.count, 2);
        verify(!web.launchFailed);
        wait(0);
        compare(footer.mapToItem(menu, 0, 0).y, footerY);
        compare(menu.implicitHeight, 680);
    }
    function test_accounts_wait_for_completion_refuse_duplicates_and_retry_failure() {
        const runner = createTemporaryObject(accountsRunnerComponent, testCase);
        const menu = handoffMenu(runner);
        const spy = createTemporaryObject(closeSpyComponent, testCase, {
            target: menu
        });
        const button = findChild(menu, "calendarAccounts");
        const condition = findChild(menu, "calendarCondition");
        verify(button !== null && button.visible);
        compare(button.text, "Open Online Accounts");
        compare(button.Accessible.description, "Opens Online Accounts");
        compare(button.height, 32);
        compare(button.tier, "quiet");
        compare(button.font.pixelSize, Style.secondarySize);
        compare(condition.text, "Google events aren't shown.");
        verify(condition.mapToItem(menu, condition.width, 0).x <= button.mapToItem(menu, 0, 0).x);
        compare(button.mapToItem(menu, button.width, 0).x, menu.width);
        wait(0);
        const footer = findChild(menu, "calendarFooter");
        const footerY = footer.mapToItem(menu, 0, 0).y;
        mouseClick(button);
        compare(runner.requests, 1);
        compare(runner.command, ["launch-or-focus", "gnome-online-accounts-gtk"]);
        verify(menu.accountsPending);
        verify(!menu.accountsFailed);
        compare(spy.count, 0);
        runner.started = true;
        compare(spy.count, 0, "Starting the helper is not a successful handoff");
        mouseClick(button);
        menu.openAccounts();
        compare(runner.requests, 1);
        runner.complete(false);
        verify(!menu.accountsPending);
        verify(menu.accountsFailed);
        compare(spy.count, 0);
        compare(condition.text, "Couldn't open. Try again.");
        compare(condition.color, PopupStyle.error);
        compare(button.text, "Open Online Accounts");
        wait(0);
        compare(footer.mapToItem(menu, 0, 0).y, footerY);
        compare(menu.implicitHeight, 680);
        mouseClick(button);
        compare(runner.requests, 2);
        verify(!menu.accountsFailed);
        runner.complete(true);
        verify(!menu.accountsPending);
        compare(spy.count, 1);
        runner.finished(true);
        runner.finished(false);
        compare(spy.count, 1);
        verify(!menu.accountsFailed);
    }
    function test_accounts_pending_label_waits_for_delay_without_moving_targets() {
        const runner = createTemporaryObject(accountsRunnerComponent, testCase);
        const menu = handoffMenu(runner);
        const spy = createTemporaryObject(closeSpyComponent, testCase, {
            target: menu
        });
        const button = findChild(menu, "calendarAccounts");
        const footer = findChild(menu, "calendarFooter");
        verify(waitForRendering(menu));
        const position = button.mapToItem(menu, 0, 0);
        const width = button.width;
        const footerY = footer.mapToItem(menu, 0, 0).y;
        compare(Style.pendingDelay, 200);
        mouseClick(button);
        verify(menu.accountsPending);
        compare(button.text, "Open Online Accounts");
        compare(button.label.text, "Open Online Accounts");
        compare(button.Accessible.description, "Opens Online Accounts. Pending");
        runner.started = true;
        wait(120);
        compare(button.label.text, "Open Online Accounts");
        compare(spy.count, 0);
        wait(Style.pendingDelay - 120 + 20);
        compare(button.label.text, "Opening…");
        compare(button.text, "Open Online Accounts");
        compare(button.mapToItem(menu, 0, 0), position);
        compare(button.width, width);
        compare(footer.mapToItem(menu, 0, 0).y, footerY);
        compare(menu.implicitHeight, 680);
        compare(spy.count, 0);
        runner.complete(true);
        compare(button.label.text, "Open Online Accounts");
        compare(button.Accessible.description, "Opens Online Accounts");
        compare(spy.count, 1);
    }
    function test_accounts_fresh_open_clears_both_failures_and_late_results_are_ignored_data() {
        return [
            {
                tag: "late-failure",
                success: false
            },
            {
                tag: "late-success",
                success: true
            }
        ];
    }
    function test_accounts_fresh_open_clears_both_failures_and_late_results_are_ignored(data) {
        const runner = createTemporaryObject(accountsRunnerComponent, testCase);
        const menu = handoffMenu(runner);
        const spy = createTemporaryObject(closeSpyComponent, testCase, {
            target: menu
        });
        const web = findChild(menu, "calendarWeb");
        const button = findChild(menu, "calendarAccounts");
        mouseClick(web);
        mouseClick(button);
        runner.complete(false);
        verify(web.launchFailed && menu.accountsFailed);
        menu.closed();
        menu.reset();
        verify(!web.launchFailed && !menu.accountsFailed);
        mouseClick(button);
        compare(runner.requests, 2);
        menu.closed();
        verify(!menu.accountsPending);
        menu.reset();
        runner.complete(data.success);
        compare(spy.count, 0);
        verify(!menu.accountsFailed);
        verify(!web.launchFailed);
        compare(findChild(menu, "calendarCondition").text, "Google events aren't shown.");
        mouseClick(button);
        compare(runner.requests, 3);
        runner.complete(true);
        compare(spy.count, 1);
    }
    function test_footer_labels_remain_stable_without_overlapping_today() {
        const state = createTemporaryObject(eventStateComponent, testCase);
        const menu = createTemporaryObject(menuComponent, testCase, {
            now: new Date(2026, 8, 30),
            locale: Qt.locale("pt_BR"),
            width: 280,
            calendarState: state
        });
        wait(0);
        const heading = findChild(menu, "calendarMonthHeading");
        const footer = findChild(menu, "calendarWeb");
        const today = findChild(menu, "calendarToday");
        compare(footer.text, "Open Google Calendar");
        compare(footer.Accessible.name, footer.text);
        compare(today.text, "Go to today");
        footer.launchFailed = true;
        wait(0);
        compare(findChild(menu, "calendarBrowserFailure").text, "Couldn't open the browser.");
        verify(findChild(menu, "calendarBrowserFailure").visible);
        compare(footer.text, "Open Google Calendar");
        verify(footer.x + footer.width < today.x);
        verify(footer.height <= footer.parent.height);
        verify(today.x + today.width <= menu.width);
        const height = menu.implicitHeight;
        const gridY = findChild(menu, "calendarDay0").mapToItem(menu, 0, 0).y;
        mouseClick(findChild(menu, "headerNext"));
        compare(heading.text, menu.selectedDate.toLocaleDateString(menu.locale, "MMMM yyyy"));
        compare(footer.text, "Open Google Calendar");
        compare(menu.implicitHeight, height);
        compare(findChild(menu, "calendarDay0").mapToItem(menu, 0, 0).y, gridY);
    }
    function test_height_cap_keeps_month_and_footer_visible() {
        const state = createTemporaryObject(eventStateComponent, testCase);
        state.snapshot = {
            first: "2026-09-27",
            last: "2026-11-08",
            status: "ready",
            events: Array.from({
                length: 30
            }, (_, i) => ({
                        title: "Synthetic " + i,
                        allDay: true,
                        start: 0,
                        end: 0,
                        first: "2026-10-01",
                        last: "2026-10-06"
                    }))
        };
        const menu = createTemporaryObject(menuComponent, testCase, {
            now: new Date(2026, 9, 1),
            locale: Qt.locale("en_US"),
            calendarState: state
        });
        wait(50);
        compare(menu.implicitHeight + 32, 712);
        const positions = [];
        for (let i = 0; i < 42; i++) {
            const cell = findChild(menu, "calendarDay" + i);
            compare(cell.height, Style.calendarCellHeight);
            compare(cell.width, Style.contentWidth / 7);
            positions.push(cell.mapToItem(menu, 0, 0));
            compare(findChild(cell, "calendarEventDot").visible, cell.hasEvents);
            compare(findChild(cell, "calendarEventDot").width, Style.calendarDotSize);
            const chip = findChild(cell, "calendarChip");
            compare(chip.width, Style.calendarChipWidth);
            compare(chip.height, Style.calendarChipHeight);
            compare(chip.y, (cell.height - chip.height) / 2);
            compare(chip.radius, Style.calendarChipRadius * menu.cornerScale);
        }
        for (const limit of [600, 488, 680]) {
            menu.maximumHeight = limit;
            wait(50);
            verify(menu.implicitHeight <= limit);
            const today = findChild(menu, "calendarToday");
            verify(today.mapToItem(menu, 0, today.height).y <= limit);
            for (let i = 0; i < 42; i++)
                compare(findChild(menu, "calendarDay" + i).mapToItem(menu, 0, 0), positions[i]);
        }
        menu.maximumHeight = 100;
        wait(50);
        compare(findChild(menu, "calendarAgenda").height, Style.calendarAgendaMinimum);
    }
    function test_single_line_titles_all_day_rows_and_day_heading_changes() {
        const state = createTemporaryObject(eventStateComponent, testCase);
        const base = {
            start: 0,
            end: 0,
            first: "2026-10-01",
            last: "2026-10-06"
        };
        state.snapshot = {
            first: "2026-09-27",
            last: "2026-11-08",
            status: "ready",
            events: [Object.assign({}, base, {
                    title: "Studio day",
                    allDay: true
                }), Object.assign({}, base, {
                    title: "A deliberately long synthetic appointment title that must be elided on one line",
                    allDay: false,
                    start: new Date(2026, 9, 1, 9).getTime(),
                    end: new Date(2026, 9, 5, 10).getTime()
                })]
        };
        const menu = createTemporaryObject(menuComponent, testCase, {
            now: new Date(2026, 9, 1),
            locale: Qt.locale("en_US"),
            calendarState: state,
            maximumHeight: 488
        });
        const agenda = findChild(menu, "calendarAgenda");
        tryCompare(agenda, "count", 10);
        wait(50);
        const eventContent = agenda.itemAtIndex(0).children[0].children[0];
        const longContent = agenda.itemAtIndex(1).children[0].children[0];
        compare(longContent.height, Style.calendarEventHeight);
        compare(longContent.height, eventContent.height);
        const title = longContent.contentItem.children[0];
        const time = longContent.contentItem.children[1];
        compare(title.wrapMode, Text.NoWrap);
        compare(time.wrapMode, Text.NoWrap);
        compare(title.elide, Text.ElideRight);
        verify(title.truncated);
        compare(time.font.family, Style.monospaceFontFamily);
        const tooltip = findChild(longContent, "calendarEventTooltip");
        compare(tooltip.text, title.text);
        compare(tooltip.descriptionPlainText, time.text);
        verify(tooltip.textElided);
        const dayLabel = findChild(findChild(menu, "calendarAgendaDayHeading"), "calendarAgendaDayLabel");
        compare(eventContent.contentItem.mapToItem(agenda, 0, 0).x, dayLabel.mapToItem(agenda, 0, 0).x);
        agenda.positionViewAtIndex(2, ListView.Beginning);
        tryCompare(agenda, "currentSection", "2026-10-02");
        // A transparent sticky heading remains legible after the day changes too.
        agenda.contentY += 12;
        wait(50);
        const origin = agenda.mapToItem(menu, 0, 0);
        const before = grabImage(menu);
        agenda.contentY += 5;
        wait(50);
        const after = grabImage(menu);
        for (let y = 1; y < agenda.sectionHeaderHeight; y++)
            for (let x = 12; x < agenda.width - 16; x++)
                compare(before.pixel(origin.x + x, origin.y + y), after.pixel(origin.x + x, origin.y + y));
    }
    function test_tab_chain_has_one_day_stop() {
        const menu = createTemporaryObject(menuComponent, testCase, {
            now: new Date(2024, 1, 29),
            locale: Qt.locale("en_US")
        });
        findChild(menu, "headerPrevious").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Tab);
        verify(findChild(menu, "headerNext").activeFocus);
        keyClick(Qt.Key_Tab);
        verify(findChild(menu, "calendarDay32").activeFocus);
        keyClick(Qt.Key_Tab);
        verify(findChild(menu, "calendarToday").activeFocus);
    }
    function test_events_tab_chain_keeps_empty_agenda_stop() {
        const state = createTemporaryObject(eventStateComponent, testCase);
        const menu = createTemporaryObject(menuComponent, testCase, {
            now: new Date(2026, 9, 1),
            locale: Qt.locale("en_US"),
            calendarState: state
        });
        findChild(menu, "headerPrevious").forceActiveFocus(Qt.TabFocusReason);
        for (const name of ["headerNext", "calendarDay4", "calendarAgenda", "calendarWeb", "calendarToday"]) {
            keyClick(Qt.Key_Tab);
            verify(findChild(menu, name).activeFocus, name + " must be a single Tab stop");
        }
        for (const name of ["calendarWeb", "calendarAgenda", "calendarDay4", "headerNext", "headerPrevious"]) {
            keyClick(Qt.Key_Tab, Qt.ShiftModifier);
            verify(findChild(menu, name).activeFocus, name + " must be reachable in reverse");
        }
    }
    function test_date_keys_are_scoped_to_selected_day_and_never_fade() {
        const state = createTemporaryObject(eventStateComponent, testCase);
        const menu = createTemporaryObject(menuComponent, testCase, {
            now: new Date(2026, 9, 1),
            locale: Qt.locale("en_US"),
            calendarState: state
        });
        menu.reset();
        verify(findChild(menu, "calendarDay4").activeFocus);
        verify(!findChild(menu, "calendarDay4").visualFocus);
        for (let i = 0; i < 35; ++i) {
            keyClick(Qt.Key_Right);
            compare(findChild(menu, "calendarMonthEntrance").amount, 1);
            compare(findChild(menu, "calendarAgendaEntrance").amount, 1);
        }
        assertDate(menu.selectedDate, 2026, 10, 5);
        verify(findChild(menu, "calendarDay4").activeFocus);
        verify(findChild(menu, "calendarDay4").visualFocus);
        compare(findChild(menu, "calendarDay4").selectionAmount, 1);
        for (const name of ["headerPrevious", "headerNext", "calendarWeb", "calendarToday", "calendarAgenda"]) {
            findChild(menu, name).forceActiveFocus(Qt.TabFocusReason);
            for (const key of [Qt.Key_Left, Qt.Key_Right]) {
                keyClick(key);
                assertDate(menu.selectedDate, 2026, 10, 5);
            }
        }
        const agenda = findChild(menu, "calendarAgenda");
        const index = agenda.currentIndex;
        for (const key of [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space]) {
            keyClick(key);
            compare(agenda.currentIndex, index);
            assertDate(menu.selectedDate, 2026, 10, 5);
        }
        menu.reset(true);
        wait(0);
        const today = findChild(menu, "calendarDay4");
        verify(today.activeFocus && today.visualFocus);
        const ring = findChild(today, "calendarTodayInnerRing");
        verify(ring.visible);
        compare(ring.width, Style.calendarChipWidth - 2 * Style.calendarTodayInset);
        compare(ring.height, Style.calendarChipHeight - 2 * Style.calendarTodayInset);
        mouseClick(findChild(menu, "calendarDay5"));
        verify(!findChild(menu, "calendarDay5").visualFocus);
        verify(!ring.visible);
        compare(findChild(today, "calendarChip").border.width, 1);
    }
    function test_keyboard_reset_has_today_focus_and_ring_before_the_first_frame_pointer_clears_it() {
        const menu = createTemporaryObject(menuComponent, testCase, {
            now: new Date(2026, 9, 1),
            locale: Qt.locale("en_US")
        });
        menu.select(new Date(2026, 10, 12), true, true);
        menu.reset(true);
        const today = findChild(menu, "calendarDay4");
        const ring = findChild(today, "popupFocusRing");
        verify(today.today && today.selected && today.activeFocus);
        compare(today.focusReason, Qt.TabFocusReason);
        verify(today.visualFocus && ring.visible);
        waitForRendering(today);
        verify(today.visualFocus && ring.visible);
        menu.reset(false);
        verify(today.activeFocus);
        compare(today.focusReason, Qt.MouseFocusReason);
        verify(!today.visualFocus && !ring.visible);
        waitForRendering(today);
        verify(!today.visualFocus && !ring.visible);
    }
    function test_outside_day_double_click_is_guarded_but_month_arrows_repeat() {
        const menu = createTemporaryObject(menuComponent, testCase, {
            now: new Date(2026, 9, 1),
            locale: Qt.locale("en_US"),
            animationsEnabled: false
        });
        const outside = findChild(menu, "calendarDay35");
        wait(0);
        const position = outside.mapToItem(menu, outside.width / 2, outside.height / 2);
        mouseClick(menu, position.x, position.y);
        assertDate(menu.selectedDate, 2026, 10, 1);
        mouseClick(menu, position.x, position.y);
        assertDate(menu.selectedDate, 2026, 10, 1);
        verify(findChild(menu, "calendarDay0").activeFocus);
        verify(!findChild(menu, "calendarDay0").visualFocus);
        const next = findChild(menu, "headerNext");
        mouseClick(next);
        mouseClick(next);
        assertDate(menu.selectedDate, 2027, 0, 1);
        verify(next.activeFocus);
    }
    function test_month_fade_together_is_default_and_comparison_is_explicit() {
        const state = createTemporaryObject(eventStateComponent, testCase);
        const menu = createTemporaryObject(menuComponent, testCase, {
            now: new Date(2026, 9, 1),
            calendarState: state
        });
        verify(menu.monthFadeTogether);
        const month = findChild(menu, "calendarMonthEntrance");
        const day = findChild(menu, "calendarAgendaEntrance");
        const group = findChild(menu, "calendarAgendaGroup");
        menu.select(new Date(2026, 10, 1), true, false);
        compare(month.amount, 0);
        compare(day.amount, 1);
        compare(group.opacity, month.amount);
        tryCompare(month, "amount", 1);
        menu.monthFadeTogether = false;
        menu.select(new Date(2026, 9, 1), true, false);
        compare(month.amount, 0);
        compare(day.amount, 1);
        compare(group.opacity, 1);
        menu.closed();
        compare(month.amount, 1);
        compare(group.opacity, 1);
    }
    function test_page_scroll_keeps_current_row_and_hides_its_tooltip_offscreen() {
        const state = createTemporaryObject(eventStateComponent, testCase);
        const events = Array.from({
            length: 30
        }, (_, i) => ({
                    id: "tooltip-" + i,
                    title: "A long synthetic appointment title whose complete text needs a tooltip " + i,
                    allDay: true,
                    start: 0,
                    end: 0,
                    first: "2026-10-01",
                    last: "2026-10-02"
                }));
        events[0] = Object.assign({}, events[0], {
            title: "Meeting",
            allDay: false,
            start: new Date(2026, 9, 1, 22, 5).getTime(),
            end: new Date(2026, 9, 5, 4, 40).getTime(),
            last: "2026-10-06"
        });
        state.snapshot = Object.assign({}, state.snapshot, {
            events: events
        });
        const menu = createTemporaryObject(menuComponent, testCase, {
            now: new Date(2026, 9, 1),
            calendarState: state,
            animationsEnabled: false,
            locale: Qt.locale("en_US"),
            width: 240
        });
        const agenda = findChild(menu, "calendarAgenda");
        mouseMove(testCase, 410, 690);
        agenda.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Home);
        wait(0);
        const tooltip = findChild(agenda.itemAtIndex(0), "calendarEventTooltip");
        const content = agenda.itemAtIndex(0).children[0].children[0].contentItem;
        verify(!content.children[0].truncated, "A short title must not cause this tooltip");
        verify(content.children[1].truncated, "The time line alone must qualify the tooltip");
        compare(tooltip.text, content.children[0].text);
        compare(tooltip.descriptionPlainText, content.children[1].text);
        verify(tooltip.textElided);
        verify(!tooltip.suppressed);
        tryCompare(tooltip, "visible", true);
        keyClick(Qt.Key_PageDown);
        compare(agenda.currentIndex, 0);
        verify(tooltip.suppressed);
        verify(!tooltip.visible);
        keyClick(Qt.Key_PageUp);
        compare(agenda.currentIndex, 0);
        verify(!tooltip.suppressed);
        tryCompare(tooltip, "visible", true);
    }
    function calendarHeadings(item) {
        let result = item.objectName === "calendarAgendaDayHeading" ? [item] : [];
        for (const child of item.children || [])
            result = result.concat(calendarHeadings(child));
        return result;
    }
    function test_unknown_slots_pending_delay_fast_reply_and_held_navigation() {
        const state = createTemporaryObject(eventStateComponent, testCase);
        state.snapshot = Object.assign({}, state.snapshot, {
            version: 2,
            status: "loading"
        });
        const menu = createTemporaryObject(menuComponent, testCase, {
            now: new Date(2026, 9, 1),
            calendarState: state,
            animationsEnabled: false,
            locale: Qt.locale("en_US")
        });
        const agenda = findChild(menu, "calendarAgenda");
        function checkUnknown(marked) {
            compare(agenda.count, 5);
            compare(agenda.Accessible.description, "Loading");
            const headings = calendarHeadings(agenda);
            const keys = new Set();
            let visibleMarks = 0;
            for (const heading of headings) {
                keys.add(heading.section);
                compare(findChild(heading, "calendarAgendaDayDate").text, "");
                const dot = findChild(heading, "waitingDot");
                verify(dot !== null);
                if (dot.visible) {
                    compare(heading.section, "2026-10-01", "Only the first heading may carry the waiting mark");
                    visibleMarks++;
                }
            }
            compare(keys.size, 5);
            compare(visibleMarks > 0, marked);
            for (let i = 0; i < 42; ++i)
                verify(!findChild(menu, "calendarDay" + i).hasEvents);
        }
        wait(0);
        checkUnknown(false);
        wait(120);
        checkUnknown(false);
        state.snapshot = Object.assign({}, state.snapshot, {
            status: "ready"
        });
        wait(Style.pendingDelay);
        compare(agenda.Accessible.description, "");
        for (const heading of calendarHeadings(agenda)) {
            compare(findChild(heading, "calendarAgendaDayDate").text, "No events");
            verify(!findChild(heading, "waitingDot").visible, "A 120ms reply must never reveal a late mark");
        }
        state.snapshot = Object.assign({}, state.snapshot, {
            status: "loading"
        });
        wait(0);
        checkUnknown(false);
        wait(Style.pendingDelay + 20);
        checkUnknown(true);
        const dot = calendarHeadings(agenda).map(heading => findChild(heading, "waitingDot")).find(item => item.visible);
        const position = dot.mapToItem(menu, 0, 0);
        const opacity = dot.opacity;
        wait(60);
        compare(dot.mapToItem(menu, 0, 0), position);
        compare(dot.opacity, opacity, "The waiting mark must remain static");
        const event = {
            id: "held",
            title: "Held appointment",
            allDay: true,
            start: 0,
            end: 0,
            first: "2026-10-01",
            last: "2026-10-06"
        };
        state.snapshot = Object.assign({}, state.snapshot, {
            status: "ready",
            events: [event]
        });
        // CalendarState exposes the held ready snapshot while a read runs.
        menu.select(new Date(2026, 9, 2), true, true);
        wait(Style.pendingDelay + 20);
        compare(agenda.Accessible.description, "");
        compare(menu.agendaRows.filter(row => row.event !== null).length, 4);
        for (const heading of calendarHeadings(agenda))
            verify(!findChild(heading, "waitingDot").visible, "A held range must stay unmarked");
    }
    function test_all_months_and_data_states_keep_card_and_footer_geometry() {
        const state = createTemporaryObject(eventStateComponent, testCase);
        const menu = createTemporaryObject(menuComponent, testCase, {
            now: new Date(2026, 0, 1),
            locale: Qt.locale("en_US"),
            calendarState: state,
            animationsEnabled: false
        });
        const states = [
            {
                status: "ready",
                events: []
            },
            {
                status: "ready",
                offline: true,
                events: []
            },
            {
                status: "ready",
                accounts: [
                    {
                        provider: "google",
                        state: "signin",
                        selected: false
                    }
                ],
                events: []
            },
            {
                status: "ready",
                unreadable: 1,
                events: []
            },
            {
                status: "stale",
                reason: "calendar_read_failed",
                events: []
            },
            {
                status: "loading",
                events: []
            },
            {
                status: "unavailable",
                reason: "registry_unavailable",
                events: []
            },
            {
                status: "unavailable",
                reason: "no_calendars",
                events: []
            },
            {
                status: "ready",
                events: [
                    {
                        id: "stable",
                        title: "Studio day",
                        allDay: true,
                        start: 0,
                        end: 0,
                        first: "2026-01-01",
                        last: "2027-01-01"
                    }
                ]
            }
        ];
        let footerY = -1;
        for (const sample of states) {
            state.snapshot = Object.assign({
                version: 2,
                first: "2025-12-01",
                last: "2027-02-01",
                accounts: [],
                offline: false,
                unreadable: 0
            }, sample);
            let headerHeight = -1;
            let gridY = -1;
            for (let month = 0; month < 12; ++month) {
                menu.select(new Date(2026, month, 1), false, true);
                wait(0);
                compare(menu.implicitHeight, Style.calendarContentHeight);
                const footer = findChild(menu, "calendarFooter");
                compare(footer.mapToItem(menu, 0, 0).y, Style.calendarContentHeight - footer.height);
                const header = findChild(menu, "calendarHeader");
                const dayY = findChild(menu, "calendarDay0").mapToItem(menu, 0, 0).y;
                if (footerY < 0)
                    footerY = footer.mapToItem(menu, 0, 0).y;
                if (headerHeight < 0) {
                    headerHeight = header.height;
                    gridY = dayY;
                }
                compare(footer.mapToItem(menu, 0, 0).y, footerY, "Footer moved for " + sample.status + ", month " + month);
                compare(header.height, headerHeight, "Status wrap changed across months");
                compare(dayY, gridY, "Grid moved across months within one status");
                compare(findChild(menu, "calendarAgenda").count, 5);
                const indicator = findChild(menu, "calendarAgendaScrollBar");
                compare(indicator.visible, findChild(menu, "calendarAgenda").visible && indicator.size < 1);
                const web = findChild(menu, "calendarWeb");
                web.launchFailed = true;
                menu.accountsFailed = true;
                verify(waitForRendering(menu));
                compare(menu.implicitHeight, 680, "Failures must remain inside the reserved content height");
                compare(footer.mapToItem(menu, 0, 0).y, footerY, "Failures moved the footer for " + sample.status);
                const failure = findChild(menu, "calendarBrowserFailure");
                verify(failure.visible);
                verify(failure.mapToItem(menu, 0, failure.height).y <= footerY, "Failure bottom " + failure.mapToItem(menu, 0, failure.height).y + ", footer top " + footerY);
                compare(web.text, "Open Google Calendar");
                compare(findChild(menu, "calendarToday").text, "Go to today");
                web.launchFailed = false;
                menu.accountsFailed = false;
            }
        }
    }
    function test_comparison_setting_changes_live_without_replaying_motion() {
        const state = createTemporaryObject(eventStateComponent, testCase);
        const menu = createTemporaryObject(menuComponent, testCase, {
            now: new Date(2026, 9, 1),
            calendarState: state
        });
        const month = findChild(menu, "calendarMonthEntrance");
        const group = findChild(menu, "calendarAgendaGroup");
        verify(menu.monthFadeTogether);
        menu.select(new Date(2026, 10, 1), false);
        compare(group.opacity, 0);
        state.monthFadeTogether = false;
        compare(month.amount, 1);
        compare(group.opacity, 1);
        menu.select(new Date(2026, 11, 1), false);
        compare(month.amount, 0);
        compare(group.opacity, 1);
        state.monthFadeTogether = true;
        compare(month.amount, 1);
        compare(group.opacity, 1);
        menu.select(new Date(2027, 0, 1), false);
        compare(group.opacity, 0);
        menu.animationsEnabled = false;
        compare(group.opacity, 1);
    }
    function test_unsupported_year_replaces_previous_conditions_without_a_request() {
        const state = createTemporaryObject(eventStateComponent, testCase);
        state.snapshot = Object.assign({}, state.snapshot, {
            version: 2,
            accounts: [
                {
                    provider: "google",
                    state: "signin",
                    selected: false
                }
            ],
            offline: false,
            unreadable: 0
        });
        const menu = createTemporaryObject(menuComponent, testCase, {
            now: new Date(2026, 9, 1),
            calendarState: state,
            animationsEnabled: false
        });
        compare(findChild(menu, "calendarHeader").status, "Google needs sign-in");
        const requests = state.requests;
        menu.select(new Date(2101, 0, 1), true, true);
        compare(state.requests, requests);
        compare(findChild(menu, "calendarHeader").status, "");
        compare(findChild(menu, "calendarCondition").text, "Events unavailable");
        verify(!findChild(menu, "calendarAgenda").visible);
        compare(menu.implicitHeight, Style.calendarContentHeight);
        for (let i = 0; i < 42; ++i)
            verify(!findChild(menu, "calendarDay" + i).hasEvents);
    }
    function test_refresh_holds_in_the_margin_outside_the_clipped_viewport() {
        const state = createTemporaryObject(eventStateComponent, testCase);
        const event = {
            id: "first",
            title: "First",
            allDay: true,
            start: 0,
            end: 0,
            first: "2026-10-01",
            last: "2026-10-02"
        };
        state.snapshot = Object.assign({}, state.snapshot, {
            events: [event]
        });
        const menu = createTemporaryObject(menuComponent, testCase, {
            now: new Date(2026, 9, 1),
            calendarState: state,
            animationsEnabled: false
        });
        wait(0);
        const agenda = findChild(menu, "calendarAgenda");
        const top = agenda.mapToItem(menu, 0, 0).y;
        mouseMove(menu, 40, top - Style.calendarFreezeMargin / 2);
        state.snapshot = Object.assign({}, state.snapshot, {
            events: [event, Object.assign({}, event, {
                    id: "second",
                    title: "Second"
                })]
        });
        verify(menu.refreshHeld);
        compare(agenda.count, 5);
        mouseMove(menu, 40, top - Style.calendarFreezeMargin - 1);
        tryCompare(agenda, "count", 6);
        verify(!menu.refreshHeld);
    }
    function test_middle_event_focus_ring_has_a_rendered_top_border() {
        const state = createTemporaryObject(eventStateComponent, testCase);
        state.snapshot = Object.assign({}, state.snapshot, {
            events: Array.from({
                length: 8
            }, (_, i) => ({
                        id: "ring-" + i,
                        title: "Ring " + i,
                        allDay: true,
                        start: 0,
                        end: 0,
                        first: "2026-10-01",
                        last: "2026-10-02"
                    }))
        });
        const menu = createTemporaryObject(menuComponent, testCase, {
            now: new Date(2026, 9, 1),
            calendarState: state,
            animationsEnabled: false
        });
        const agenda = findChild(menu, "calendarAgenda");
        wait(0);
        agenda.currentIndex = 4;
        verify(waitForRendering(menu));
        const before = grabImage(menu);
        agenda.forceActiveFocus(Qt.TabFocusReason);
        verify(waitForRendering(menu));
        const entry = agenda.itemAtIndex(4);
        verify(entry !== null);
        const origin = entry.mapToItem(menu, 0, 0);
        const after = grabImage(menu);
        let changed = 0;
        const extent = Style.focusRingOffset + Style.focusRingWidth;
        for (let y = Math.ceil(origin.y - extent); y < origin.y - Style.focusRingOffset; ++y)
            for (let x = Style.spaceRelated; x < entry.width - Style.spaceRelated; ++x)
                if (before.pixel(origin.x + x, y) !== after.pixel(origin.x + x, y))
                    ++changed;
        verify(changed > entry.width / 2, "The complete ring top must paint above its row");
    }
    function test_refresh_keeps_model_identity_selection_and_scroll_and_freezes_under_pointer() {
        const state = createTemporaryObject(eventStateComponent, testCase);
        const events = Array.from({
            length: 24
        }, (_, i) => ({
                    id: "stable-" + i,
                    title: "Appointment " + i,
                    allDay: true,
                    start: 0,
                    end: 0,
                    first: "2026-10-01",
                    last: "2026-10-02"
                }));
        state.snapshot = Object.assign({}, state.snapshot, {
            events: events
        });
        const menu = createTemporaryObject(menuComponent, testCase, {
            now: new Date(2026, 9, 1),
            calendarState: state,
            animationsEnabled: false
        });
        const agenda = findChild(menu, "calendarAgenda");
        mouseMove(testCase, 410, 690);
        agenda.forceActiveFocus(Qt.TabFocusReason);
        for (let i = 0; i < 5; ++i)
            keyClick(Qt.Key_Down);
        wait(0);
        const model = agenda.model;
        const current = agenda.itemAtIndex(agenda.currentIndex);
        const index = agenda.currentIndex;
        const eventId = current.modelData.event.id;
        const position = agenda.contentY;
        state.snapshot = Object.assign({}, state.snapshot);
        wait(0);
        compare(agenda.model, model);
        compare(agenda.itemAtIndex(index), current);
        compare(agenda.currentIndex, index);
        compare(agenda.contentY, position);
        mouseMove(agenda, 40, 80);
        const changed = events.slice();
        changed.unshift(Object.assign({}, events[0], {
            id: "arrived",
            title: "Arrived while hovered"
        }));
        state.snapshot = Object.assign({}, state.snapshot, {
            events: changed
        });
        wait(0);
        verify(menu.refreshHeld);
        compare(agenda.count, 28);
        compare(agenda.itemAtIndex(index), current);
        compare(agenda.contentY, position);
        mouseMove(testCase, 410, 690);
        tryCompare(agenda, "count", 29);
        verify(!menu.refreshHeld);
        compare(agenda.model, model);
        // The refresh may insert above us, but keeps the current event identity.
        compare(agenda.itemAtIndex(agenda.currentIndex), current);
        compare(agenda.itemAtIndex(agenda.currentIndex).modelData.event.id, eventId);
        compare(agenda.currentIndex, index + 1);
        compare(agenda.contentY, position);
    }
    function test_background_invalidations_freeze_presentation_and_dots_until_pointer_leaves() {
        const state = createTemporaryObject(eventStateComponent, testCase);
        const event = {
            id: "freeze",
            title: "Held appointment",
            allDay: true,
            start: 0,
            end: 0,
            first: "2026-10-01",
            last: "2026-10-02"
        };
        const ready = Object.assign({}, state.snapshot, {
            version: 2,
            status: "ready",
            events: [event]
        });
        state.snapshot = ready;
        const menu = createTemporaryObject(menuComponent, testCase, {
            now: new Date(2026, 9, 1),
            calendarState: state,
            animationsEnabled: false,
            locale: Qt.locale("en_US")
        });
        const agenda = findChild(menu, "calendarAgenda");
        for (const reason of ["events_changed", "sources_changed"]) {
            mouseMove(testCase, 410, 690);
            state.snapshot = Object.assign({}, ready);
            wait(0);
            verify(findChild(menu, "calendarDay4").hasEvents);
            mouseMove(agenda, 40, 80);
            state.snapshot = Object.assign({}, ready, {
                status: "loading",
                reason: reason,
                events: []
            });
            wait(0);
            verify(menu.refreshHeld, reason + " must wait while the pointer uses the agenda");
            verify(menu.hasAgendaEvents);
            compare(agenda.Accessible.description, "");
            verify(findChild(menu, "calendarDay4").hasEvents, "Held dots and rows must describe the same snapshot");
            compare(findChild(menu, "calendarAgendaDayDate").text, "");
            mouseMove(testCase, 410, 690);
            tryCompare(menu, "refreshHeld", false);
            verify(!menu.hasAgendaEvents);
            verify(!findChild(menu, "calendarDay4").hasEvents);
            compare(agenda.Accessible.description, "Loading");
            for (const heading of calendarHeadings(agenda))
                compare(findChild(heading, "calendarAgendaDayDate").text, "");
        }
    }
    function test_cached_navigation_reply_bypasses_pointer_freeze() {
        const state = createTemporaryObject(eventStateComponent, testCase);
        const held = {
            version: 2,
            first: "2026-09-01",
            last: "2027-01-01",
            status: "ready",
            events: [
                {
                    id: "held",
                    title: "Held appointment",
                    allDay: true,
                    start: 0,
                    end: 0,
                    first: "2026-09-01",
                    last: "2027-01-01"
                }
            ]
        };
        state.snapshot = held;
        const menu = createTemporaryObject(menuComponent, testCase, {
            now: new Date(2026, 9, 1),
            calendarState: state,
            animationsEnabled: false
        });
        state.requestedSnapshot = Object.assign({}, held);
        menu.select(new Date(2026, 10, 1), true, true);
        const agenda = findChild(menu, "calendarAgenda");
        wait(0);
        compare(menu.agendaRows[0].event.id, "held");
        mouseMove(agenda, 40, 80);
        state.snapshot = Object.assign({}, held, {
            events: [Object.assign({}, held.events[0], {
                    id: "fresh",
                    title: "Fresh navigation reply"
                })]
        });
        wait(0);
        verify(!menu.refreshHeld, "A reply to navigation must not wait behind the pointer");
        compare(menu.agendaRows[0].event.id, "fresh");
        compare(agenda.itemAtIndex(0).modelData.event.title, "Fresh navigation reply");
        mouseMove(testCase, 410, 690);
    }
    function test_day_sections_gaps_empty_status_and_transparent_fill() {
        const state = createTemporaryObject(eventStateComponent, testCase);
        state.snapshot = {
            first: "2026-09-27",
            last: "2026-10-05",
            status: "ready",
            events: [
                {
                    title: "Planning session",
                    allDay: true,
                    start: 0,
                    end: 0,
                    first: "2026-10-01",
                    last: "2026-10-02"
                },
                {
                    title: "Design review",
                    allDay: true,
                    start: 0,
                    end: 0,
                    first: "2026-10-01",
                    last: "2026-10-02"
                },
                {
                    title: "Review",
                    allDay: true,
                    start: 0,
                    end: 0,
                    first: "2026-10-02",
                    last: "2026-10-03"
                },
                {
                    title: "Studio day",
                    allDay: true,
                    start: 0,
                    end: 0,
                    first: "2026-10-04",
                    last: "2026-10-05"
                }
            ]
        };
        const menu = createTemporaryObject(menuComponent, testCase, {
            now: new Date(2026, 9, 1),
            locale: Qt.locale("en_US"),
            calendarState: state,
            animationsEnabled: false
        });
        const agenda = findChild(menu, "calendarAgenda");
        tryCompare(agenda, "count", 6);
        wait(50);
        const first = agenda.itemAtIndex(0);
        const second = agenda.itemAtIndex(1);
        const firstContent = first.children[0].children[0];
        const secondContent = second.children[0].children[0];
        compare(secondContent.contentItem.mapToItem(agenda, 0, 0).y - firstContent.contentItem.mapToItem(agenda, 0, firstContent.contentItem.height).y, Style.spaceRelated);
        compare(firstContent.padding, 0);
        compare(firstContent.contentItem.mapToItem(agenda, 0, 0).x, 0);
        compare(firstContent.height, Style.calendarEventHeight);
        compare(firstContent.contentItem.children[1].text, "All day");
        verify(firstContent.contentItem.children[1].visible);
        const origin = agenda.mapToItem(menu, 0, 0);
        const initial = grabImage(menu);
        function pixel(image, x, y) {
            return image.pixel(origin.x + x, origin.y + y);
        }
        const fill = pixel(initial, 2, 2);
        const gapY = Math.round(second.y + secondContent.height - agenda.contentY);
        const base = pixel(initial, 2, gapY + 1);
        compare(menu.daySectionFill.a, 0);
        compare(fill, base, "Headings, rows and gaps share the transparent ground");
        for (let y = gapY; y < gapY + Style.spaceGroup; y++)
            compare(pixel(initial, 2, y), base, "Interday gap must stay transparent");
        compare(pixel(initial, 2, gapY + Style.spaceGroup), fill);

        // Sweep through event, gap, and empty-day transitions. Each scanline has
        // no section fill, including beneath the inline and sticky headings.
        menu.maximumHeight = 432;
        wait(50);
        if (agenda.GraphicsInfo.api !== GraphicsInfo.Software)
            verify(agenda.parent.layer.enabled);
        const reference = createTemporaryObject(fillReferenceComponent, testCase, {
            view: agenda,
            menu: menu,
            fade: findChild(menu, "popupEdgeFadeEffect"),
            x: menu.x + menu.width + 4,
            y: agenda.mapToItem(testCase, 0, 0).y
        });
        const controller = findChild(menu, "calendarTouchpadScrollController");
        function hideInk(item) {
            if (item.text !== undefined && item.font !== undefined)
                item.opacity = 0;
            for (const child of item.children || [])
                hideInk(child);
        }
        for (let offset = 0; offset <= controller.maximumY - controller.minimumY; offset += 7) {
            agenda.contentY = agenda.originY + offset;
            // No inset remains, so remove text ink only for this fill sweep.
            hideInk(agenda);
            wait(20);
            const image = grabImage(menu);
            const expected = grabImage(reference);
            for (let y = 0; y < agenda.height; y++)
                compare(pixel(image, 2, y), expected.pixel(6, y), "Section fill at scroll " + offset + ", y " + y);
        }
        agenda.positionViewAtEnd();
        wait(50);
        function headingFor(item, section) {
            if (item.objectName === "calendarAgendaDayHeading" && item.section === section)
                return item;
            for (const child of item.children || []) {
                const found = headingFor(child, section);
                if (found)
                    return found;
            }
            return null;
        }
        const empty = headingFor(agenda, "2026-10-03");
        verify(empty !== null);
        compare(empty.height, Style.calendarHeadingHeight);
        compare(findChild(empty, "calendarAgendaDayLabel").text, "Saturday, Oct 3");
        compare(findChild(empty, "calendarAgendaDayLabel").font.pixelSize, Style.groupHeadingSize);
        compare(findChild(empty, "calendarAgendaDayLabel").font.weight, Style.groupHeadingWeight);
        compare(findChild(empty, "calendarAgendaDayLabel").x, 0);
        compare(findChild(empty, "calendarAgendaDayDate").text, "No events");
        const unknown = headingFor(agenda, "2026-10-05");
        verify(unknown !== null);
        compare(findChild(unknown, "calendarAgendaDayDate").text, "");
        agenda.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_End);
        compare(agenda.currentIndex, 5);
        keyClick(Qt.Key_Home);
        compare(agenda.currentIndex, 0);
        tryVerify(() => Math.abs(agenda.contentY - agenda.originY) < 1);
    }
}

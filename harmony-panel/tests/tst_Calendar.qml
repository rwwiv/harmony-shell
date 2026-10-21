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
                layer.enabled: parent.view.layer.enabled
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
            property string requestedFirst: ""
            property var snapshot: ({
                    first: "2026-09-27",
                    last: "2026-11-08",
                    status: "ready",
                    events: []
                })
            function requestRange(date) {
                requests++;
                requestedFirst = Calendar.dateKey(date);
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
        compare(findChild(menu, "calendarAgendaEmpty").text, "No events");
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
        verify(findChild(menu, "calendarDay4").hasEvents);
        verify(findChild(menu, "calendarDay5").hasEvents);
        verify(!findChild(menu, "calendarDay6").hasEvents);
        tryVerify(() => menu.implicitHeight > height);
        compare(agenda.height, 344);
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
        verify(findChild(findChild(menu, "calendarAgendaDayHeading"), "calendarAgendaDayLabel").text.includes("Offline"));
        state.snapshot = {
            first: "2026-09-27",
            last: "2026-11-08",
            status: "stale",
            events: []
        };
        compare(findChild(menu, "calendarAgendaEmpty").text, "Events offline");
        tryCompare(menu, "implicitHeight", height);
        state.snapshot = {
            first: "2026-09-27",
            last: "2026-11-08",
            status: "unavailable",
            events: []
        };
        verify(!menu.hasAgendaEvents);
        compare(findChild(menu, "calendarAgendaEmpty").text, "Events unavailable");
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
            locale: Qt.locale("en_US")
        });
        const agenda = findChild(menu, "calendarAgenda");
        waitForRendering(menu);
        compare(agenda.height, 344);
        for (const date of [new Date(2026, 10, 1), new Date(2026, 9, 1)]) {
            agenda.forceActiveFocus(Qt.TabFocusReason);
            agenda.positionViewAtEnd();
            waitForRendering(menu);
            menu.select(date, true);
            const image = grabImage(menu);
            compare(agenda.height, 344, "Navigation collapsed the populated agenda");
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
        // Translucent headings must not expose event ink while pinned.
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
        tryCompare(agenda, "count", 0);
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
        verify(agenda.layer.enabled);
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
        mouseClick(findChild(menu, "nextMonth"));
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
        verify(menu.activeFocus);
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
        verify(!findChild(menu, "previousMonth").enabled);
        verify(!findChild(menu, "nextMonth").enabled);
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
        for (const name of ["previousMonth", "nextMonth", "calendarToday"]) {
            const button = findChild(menu, name);
            compare(button.background.color.a, 0);
            compare(button.background.border.width, 0);
            verify(button.width < 80);
            mouseMove(button);
            verify(button.hovered);
            compare(button.background.color, PopupStyle.hoverFill);
            compare(button.textColor, PopupStyle.quietHoverText);
            mouseMove(testCase, 410, 510);
            button.forceActiveFocus(Qt.TabFocusReason);
            verify(button.visualFocus);
            compare(button.background.border.width, 1);
            fuzzyCompare(button.background.color.a, 0.03, 0.001);
            compare(button.textColor, PopupStyle.quietHoverText);
            menu.reset();
        }
        const previous = findChild(menu, "previousMonth");
        previous.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        assertDate(menu.selectedDate, 2026, 8, 1);
        mouseClick(findChild(menu, "nextMonth"));
        assertDate(menu.selectedDate, 2026, 9, 1);
        mouseClick(findChild(menu, "nextMonth"));
        assertDate(menu.selectedDate, 2026, 10, 1);
        findChild(menu, "calendarToday").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        assertDate(menu.selectedDate, 2026, 9, 1);
        verify(findChild(menu, "calendarDay4").activeFocus);
    }
    function test_footer_failure_wraps_without_overlapping_today() {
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
        compare(footer.text, "Open calendar");
        footer.launchFailed = true;
        wait(0);
        compare(footer.text, "Couldn't open browser");
        verify(footer.x + footer.width < today.x);
        verify(footer.height <= footer.parent.height);
        verify(today.x + today.width <= menu.width);
        const height = menu.implicitHeight;
        const gridY = findChild(menu, "calendarDay0").mapToItem(menu, 0, 0).y;
        mouseClick(findChild(menu, "nextMonth"));
        compare(heading.text, menu.selectedDate.toLocaleDateString(menu.locale, "MMMM yyyy"));
        compare(footer.text, "Couldn't open browser");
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
            compare(cell.height, 36);
            compare(cell.width, 328 / 7);
            positions.push(cell.mapToItem(menu, 0, 0));
            compare(findChild(cell, "calendarEventDot").visible, cell.hasEvents);
            compare(findChild(cell, "calendarEventDot").width, 4);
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
        compare(findChild(menu, "calendarAgenda").height, 64);
    }
    function test_wrapped_titles_all_day_rows_and_day_heading_changes() {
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
                    title: "A deliberately long synthetic appointment title that wraps onto more than one line",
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
        verify(agenda.itemAtIndex(1).height > agenda.itemAtIndex(0).height + 20);
        const eventContent = agenda.itemAtIndex(0).children[0].children[0];
        const dayLabel = findChild(findChild(menu, "calendarAgendaDayHeading"), "calendarAgendaDayLabel");
        compare(eventContent.contentItem.mapToItem(agenda, 0, 0).x, dayLabel.mapToItem(agenda, 0, 0).x);
        agenda.positionViewAtIndex(2, ListView.Beginning);
        tryCompare(agenda, "currentSection", "2026-10-02");
        // A translucent sticky heading remains legible after the day changes too.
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
        findChild(menu, "previousMonth").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Tab);
        verify(findChild(menu, "nextMonth").activeFocus);
        keyClick(Qt.Key_Tab);
        verify(findChild(menu, "calendarDay32").activeFocus);
        keyClick(Qt.Key_Tab);
        verify(findChild(menu, "calendarToday").activeFocus);
    }
    function test_day_sections_gaps_empty_status_and_single_layer_fill() {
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
        compare(secondContent.contentItem.mapToItem(agenda, 0, 0).y - firstContent.contentItem.mapToItem(agenda, 0, firstContent.contentItem.height).y, 8);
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
        verify(fill !== base, "Fill/gap colors: " + fill + "/" + base + "; second y/height/content/y: " + second.y + "/" + second.height + "/" + secondContent.height + "/" + agenda.contentY + "; gap " + gapY);
        for (let y = gapY; y < gapY + 16; y++)
            compare(pixel(initial, 2, y), base, "Interday gap must stay transparent");
        compare(pixel(initial, 2, gapY + 16), fill);

        // Sweep through event, gap, and empty-day transitions. Each scanline has
        // zero or one section fill, never stacked inline/sticky backgrounds.
        menu.maximumHeight = 432;
        wait(50);
        if (agenda.GraphicsInfo.api !== GraphicsInfo.Software)
            verify(agenda.layer.enabled);
        const reference = createTemporaryObject(fillReferenceComponent, testCase, {
            view: agenda,
            menu: menu,
            fade: findChild(menu, "popupEdgeFadeEffect"),
            x: menu.x + menu.width + 4,
            y: agenda.mapToItem(testCase, 0, 0).y
        });
        const controller = findChild(menu, "calendarTouchpadScrollController");
        for (let offset = 0; offset <= controller.maximumY - controller.minimumY; offset += 7) {
            agenda.contentY = agenda.originY + offset;
            wait(20);
            const image = grabImage(menu);
            const expected = grabImage(reference);
            for (let y = 0; y < agenda.height; y++)
                verify(pixel(image, 2, y) === expected.pixel(2, y) || pixel(image, 2, y) === expected.pixel(6, y), "Double fill at scroll " + offset + ", y " + y);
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
        compare(empty.height, 36);
        compare(findChild(empty, "calendarAgendaDayLabel").text, "Saturday  Oct 3");
        compare(findChild(empty, "calendarAgendaDayDate").text, "No events");
        const unknown = headingFor(agenda, "2026-10-05");
        verify(unknown !== null);
        compare(findChild(unknown, "calendarAgendaDayDate").text, "Events unavailable");
        agenda.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_End);
        compare(agenda.currentIndex, 5);
        keyClick(Qt.Key_Home);
        compare(agenda.currentIndex, 0);
        tryVerify(() => Math.abs(agenda.contentY - agenda.originY) < 1);
    }
}

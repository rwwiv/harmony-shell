import QtQuick
import QtTest
import "../Calendar.js" as Calendar

TestCase {
    name: "CalendarPresentation"

    readonly property var locale: Qt.locale("en_US")

    function timed(first, last) {
        return {allDay: false, start: first.getTime(), end: last.getTime()};
    }

    function test_event_time_data() {
        const date = Calendar.day(2026, 9, 8);
        const start = new Date(2026, 9, 8, 9);
        const end = new Date(2026, 9, 8, 10, 45);
        const span = timed(new Date(2026, 9, 8, 22, 5), new Date(2026, 9, 10, 4, 40));
        const allDay = {allDay: true, first: "2026-10-08", last: "2026-10-10",
            spanFirst: "2026-10-06", spanLast: "2026-10-10"};
        return [
            {tag: "one day", event: timed(start, end), date: date, now: new Date(2026, 9, 8, 8), expected: "09:00 AM \u2013 10:45 AM"},
            {tag: "zero length", event: timed(start, start), date: date, now: start, expected: "09:00 AM"},
            {tag: "in progress", event: timed(start, end), date: date, now: new Date(2026, 9, 8, 10), expected: "Now · until 10:45 AM"},
            {tag: "starts now", event: timed(start, end), date: date, now: start, expected: "Now · until 10:45 AM"},
            {tag: "ended now", event: timed(start, end), date: date, now: end, expected: "09:00 AM \u2013 10:45 AM"},
            {tag: "ended today", event: timed(start, end), date: date, now: new Date(2026, 9, 8, 12), expected: "09:00 AM \u2013 10:45 AM"},
            {tag: "not today", event: timed(start, end), date: date, now: Calendar.addDays(date, 1), expected: "09:00 AM \u2013 10:45 AM"},
            {tag: "next midnight", event: timed(new Date(2026, 9, 8, 22), new Date(2026, 9, 9)), date: date, now: date, expected: "10:00 PM \u2013 12:00 AM"},
            {tag: "span first", event: span, date: date, now: date, expected: "10:05 PM · ends Sat, Oct 10, 04:40 AM"},
            {tag: "span middle", event: span, date: Calendar.addDays(date, 1), now: date, expected: "All day"},
            {tag: "span last", event: span, date: Calendar.addDays(date, 2), now: date, expected: "Until 04:40 AM"},
            {tag: "span exclusive midnight", event: timed(new Date(2026, 9, 8, 22), new Date(2026, 9, 10)), date: Calendar.addDays(date, 1), now: date, expected: "Until 12:00 AM"},
            {tag: "all day", event: {allDay: true, first: "2026-10-08", last: "2026-10-09"}, date: date, now: date, expected: "All day"},
            {tag: "unclipped all day", event: allDay, date: date, now: date, selected: date, expected: "All day · ends Fri, Oct 9"},
            {tag: "all day later", event: allDay, date: Calendar.addDays(date, 1), now: date, selected: date, expected: "All day"},
            {tag: "all day starts after selection", event: allDay, date: Calendar.day(2026, 9, 6), now: date, selected: Calendar.day(2026, 9, 5), expected: "All day · ends Fri, Oct 9"},
            {tag: "all day default first", event: allDay, date: Calendar.day(2026, 9, 6), now: date, expected: "All day · ends Fri, Oct 9"}
        ];
    }

    function test_event_time(data) {
        compare(Calendar.eventTime(data.event, data.date, data.now, locale, data.selected), data.expected);
    }

    function test_day_heading_data() {
        return [
            {tag: "today", date: Calendar.day(2026, 9, 8), expected: "Today · Thursday, Oct 8"},
            {tag: "tomorrow", date: Calendar.day(2026, 9, 9), expected: "Tomorrow · Friday, Oct 9"},
            {tag: "other day", date: Calendar.day(2026, 9, 10), expected: "Saturday, Oct 10"}
        ];
    }

    function test_day_heading(data) {
        compare(Calendar.dayHeading(data.date, Calendar.day(2026, 9, 8), locale), data.expected);
    }

    function test_day_heading_year_boundary() {
        compare(Calendar.dayHeading(Calendar.day(2027, 0, 1), Calendar.day(2026, 11, 31), locale), "Tomorrow · Friday, Jan 1");
    }

    function test_month_titles_use_locale_and_shown_year() {
        for (const language of ["en_US", "de_DE", "ja_JP"]) {
            const selectedLocale = Qt.locale(language);
            const titles = Calendar.monthTitles(Calendar.day(2027, 9, 31), selectedLocale);
            compare(titles.length, 12);
            for (let month = 0; month < 12; ++month)
                compare(titles[month], Calendar.day(2027, month, 1).toLocaleDateString(selectedLocale, "MMMM yyyy"));
        }
    }

    function snapshot(changes) {
        return Object.assign({version: 2, status: "ready", accounts: [], offline: false, unreadable: 0, events: []}, changes);
    }

    function test_signin_data() {
        return [
            {tag: "google missing", accounts: [{provider: "google", selected: false, state: "signin"}], status: "Google needs sign-in", text: "Google events aren't shown."},
            {tag: "google selected", accounts: [{provider: "google", selected: true, state: "signin"}], status: "Google needs sign-in", text: "Google events can't update."},
            {tag: "other missing", accounts: [{provider: "other", selected: false, state: "signin"}], status: "Account needs sign-in", text: "Account events aren't shown."},
            {tag: "other selected", accounts: [{provider: "other", selected: true, state: "signin"}], status: "Account needs sign-in", text: "Account events can't update."},
            {tag: "multiple missing", accounts: [{provider: "google", selected: false, state: "signin"}, {provider: "other", selected: false, state: "signin"}], status: "2 accounts need sign-in", text: "Some events aren't shown."},
            {tag: "multiple selected", accounts: [{provider: "google", selected: false, state: "signin"}, {provider: "other", selected: true, state: "signin"}], status: "2 accounts need sign-in", text: "Some events can't update."}
        ];
    }

    function test_signin(data) {
        const result = Calendar.presentation(snapshot({accounts: data.accounts, offline: true}));
        compare(result.status, data.status);
        compare(result.conditions, [{text: data.text, error: false, accounts: true}]);
        verify(result.listVisible);
        verify(!result.loading);
    }

    function test_presentation_data() {
        return [
            {tag: "ready", input: snapshot(), status: "", conditions: [], list: true, loading: false},
            {tag: "unknown", input: null, status: "", conditions: [], list: true, loading: true},
            {tag: "loading", input: snapshot({status: "loading", offline: true}), status: "", conditions: [], list: true, loading: true},
            {tag: "offline", input: snapshot({offline: true}), status: "Offline", conditions: [], list: true, loading: false},
            {tag: "refresh failed", input: snapshot({status: "stale", reason: "calendar_read_failed"}), status: "", conditions: [{text: "Couldn't refresh events.", error: true, accounts: false}], list: true, loading: false},
            {tag: "unreadable one", input: snapshot({unreadable: 1}), status: "", conditions: [{text: "Couldn't read 1 calendar.", error: true, accounts: false}], list: true, loading: false},
            {tag: "unreadable two", input: snapshot({unreadable: 2}), status: "", conditions: [{text: "Couldn't read 2 calendars.", error: true, accounts: false}], list: true, loading: false},
            {tag: "read failed", input: snapshot({status: "unavailable", reason: "calendar_read_failed"}), status: "", conditions: [{text: "Couldn't read calendars.", error: true, accounts: false}], list: false, loading: false},
            {tag: "no calendars", input: snapshot({reason: "no_calendars"}), status: "", conditions: [{text: "No calendars to show.", error: false, accounts: true}], list: false, loading: false},
            {tag: "unavailable", input: snapshot({status: "unavailable", reason: "bridge_unavailable"}), status: "", conditions: [{text: "Events unavailable", error: false, accounts: false}], list: false, loading: false},
            {tag: "range", input: snapshot({status: "unavailable", reason: "range"}), status: "", conditions: [{text: "Events unavailable", error: false, accounts: false}], list: false, loading: false},
            {tag: "legacy offline", input: {version: 1, status: "stale"}, status: "Offline", conditions: [], list: true, loading: false},
            {tag: "legacy ready", input: {version: 1, status: "ready"}, status: "", conditions: [], list: true, loading: false},
            {tag: "legacy unavailable", input: {version: 1, status: "unavailable"}, status: "", conditions: [{text: "Events unavailable", error: false, accounts: false}], list: false, loading: false}
        ];
    }

    function test_presentation(data) {
        compare(Calendar.presentation(data.input), {status: data.status, conditions: data.conditions, listVisible: data.list, loading: data.loading});
    }

    function test_failures_precede_recovery_and_conditions_are_bounded() {
        const account = {provider: "google", state: "signin", selected: true};
        const input = snapshot({status: "stale", reason: "calendar_read_failed", accounts: [account], offline: true});
        compare(Calendar.presentation(input).conditions, [
            {text: "Couldn't refresh events.", error: true, accounts: false},
            {text: "Google events can't update.", error: false, accounts: true}
        ]);
        input.unreadable = 2;
        const result = Calendar.presentation(input);
        compare(result.conditions, [
            {text: "Couldn't refresh events.", error: true, accounts: false},
            {text: "Couldn't read 2 calendars.", error: true, accounts: false}
        ]);
        compare(result.status, "Google needs sign-in");
    }

    function test_terminal_unavailable_overrides_account_and_offline_facts() {
        const result = Calendar.presentation(snapshot({status: "unavailable", reason: "registry_unavailable",
            accounts: [{provider: "google", state: "signin", selected: true}], offline: true, unreadable: 2}));
        compare(result, {status: "", conditions: [{text: "Events unavailable", error: false, accounts: false}], listVisible: false, loading: false});
    }

    function test_read_failure_without_snapshot_keeps_signin_recovery_but_hides_list() {
        const result = Calendar.presentation(snapshot({status: "unavailable", reason: "calendar_read_failed",
            accounts: [{provider: "google", state: "signin", selected: true}]}));
        compare(result.status, "Google needs sign-in");
        verify(!result.listVisible);
        compare(result.conditions, [
            {text: "Couldn't read calendars.", error: true, accounts: false},
            {text: "Google events can't update.", error: false, accounts: true}
        ]);
    }

    function test_connected_accounts_are_not_signin_conditions() {
        compare(Calendar.presentation(snapshot({accounts: [{provider: "google", state: "connected", selected: true}]})).conditions, []);
    }

    function test_presentation_does_not_mutate_snapshot_or_state_contract() {
        const input = snapshot({status: "stale", reason: "calendar_read_failed", accounts: [{provider: "google", state: "signin", selected: false}]});
        const before = JSON.stringify(input);
        const state = Calendar.snapshotState(input);
        Calendar.presentation(input);
        compare(JSON.stringify(input), before);
        compare(Calendar.snapshotState(input), state);
    }
}

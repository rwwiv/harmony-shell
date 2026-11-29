.pragma library

// Local noon avoids DST transitions at midnight. Calendar steps use civil dates,
// never elapsed 24-hour durations.
function day(year, month, date) {
    return new Date(year, month, date, 12);
}

function sameDay(left, right) {
    return left.getFullYear() === right.getFullYear()
        && left.getMonth() === right.getMonth() && left.getDate() === right.getDate();
}

function addDays(date, count) {
    return day(date.getFullYear(), date.getMonth(), date.getDate() + count);
}

function addMonths(date, count) {
    const first = day(date.getFullYear(), date.getMonth() + count, 1);
    const last = day(first.getFullYear(), first.getMonth() + 1, 0).getDate();
    return day(first.getFullYear(), first.getMonth(), Math.min(date.getDate(), last));
}

function gridStart(date, firstWeekday) {
    const first = day(date.getFullYear(), date.getMonth(), 1);
    return addDays(first, -(first.getDay() - firstWeekday + 7) % 7);
}

function dateKey(date) {
    if (isNaN(date.getTime()))
        return "";
    return String(date.getFullYear()).padStart(4, "0") + "-"
        + String(date.getMonth() + 1).padStart(2, "0") + "-" + String(date.getDate()).padStart(2, "0");
}

function eventsOn(snapshot, date) {
    const key = dateKey(date);
    if (!snapshot || !key || key < snapshot.first || key >= snapshot.last)
        return [];
    return snapshot.events.filter(event => event.first <= key && key < event.last);
}

// Schedule: the selected day always (an empty one reads "No events"), then
// only days with events, until `maxEvents` events or `count` days.
function agendaRows(snapshot, first, count, maxEvents = 8) {
    const rows = [];
    if (!dateKey(first))
        return rows;
    let events = 0;
    for (let i = 0; i < count && events < maxEvents; i++) {
        const date = addDays(first, i);
        const key = dateKey(date);
        const status = snapshot && key >= snapshot.first && key < snapshot.last ? snapshot.status : "unavailable";
        const dayEvents = eventsOn(snapshot, date);
        if (i > 0 && !dayEvents.length)
            continue;
        for (const event of dayEvents.length ? dayEvents : [null])
            rows.push({ dayKey: key, date: date, status: status, event: event });
        events += dayEvents.length;
    }
    return rows;
}

function dayHeading(date, now, locale) {
    const prefix = sameDay(date, now) ? "Today · "
        : sameDay(date, addDays(now, 1)) ? "Tomorrow · " : "";
    return prefix + date.toLocaleDateString(locale, "dddd, MMM d");
}

function monthTitles(date, locale) {
    return Array.from({length: 12}, (_, month) =>
        day(date.getFullYear(), month, 1).toLocaleDateString(locale, "MMMM yyyy"));
}

function eventTime(event, date, now, locale, selectedDate) {
    if (event.allDay) {
        const first = event.spanFirst || event.first;
        const last = event.spanLast || event.last;
        const parts = last.split("-").map(Number);
        const inclusiveEnd = addDays(day(parts[0], parts[1] - 1, parts[2]), -1);
        const firstAgendaDay = selectedDate ? dateKey(selectedDate) : first;
        if (first < dateKey(inclusiveEnd) && dateKey(date) === (first > firstAgendaDay ? first : firstAgendaDay))
            return "All day · ends " + inclusiveEnd.toLocaleDateString(locale, "ddd, MMM d");
        return "All day";
    }
    const start = new Date(event.start);
    const end = new Date(event.end);
    const time = value => value.toLocaleTimeString(locale, "hh:mm AP");
    if (event.start === event.end)
        return time(start);
    // The exclusive end at midnight still belongs to the preceding day.
    const lastDay = new Date(event.end - 1);
    if (!sameDay(start, lastDay)) {
        if (sameDay(date, start))
            return time(start) + " · ends " + end.toLocaleDateString(locale, "ddd, MMM d") + ", " + time(end);
        return sameDay(date, lastDay) ? "Until " + time(end) : "All day";
    }
    if (sameDay(date, now) && event.start <= now.getTime() && now.getTime() < event.end)
        return "Now · until " + time(end);
    return time(start) + " \u2013 " + time(end);
}

function presentation(snapshot) {
    const state = snapshotState(snapshot);
    const result = {status: "", conditions: [], listVisible: true, loading: state.kind === "unknown"};
    const condition = (text, error, accounts) => ({text: text, error: error, accounts: accounts});
    if (result.loading)
        return result;
    result.listVisible = snapshot.status !== "unavailable";
    if (state.kind === "unavailable" || state.kind === "no-calendars") {
        result.listVisible = false;
        result.conditions.push(state.kind === "no-calendars"
            ? condition("No calendars to show.", false, true)
            : snapshot.reason === "calendar_read_failed"
                ? condition("Couldn't read calendars.", true, false)
                : condition("Events unavailable", false, false));
        return result;
    }
    if (state.accounts.length) {
        const provider = state.accounts[0].provider === "google" ? "Google" : "Account";
        result.status = state.accounts.length > 1 ? state.accounts.length + " accounts need sign-in"
            : provider + " needs sign-in";
    } else if (state.kind === "offline") {
        result.status = "Offline";
    }
    if (snapshot.status === "unavailable" && snapshot.reason === "calendar_read_failed")
        result.conditions.push(condition("Couldn't read calendars.", true, false));
    else if (state.refreshFailed && snapshot.version !== 1)
        result.conditions.push(condition("Couldn't refresh events.", true, false));
    if (state.unreadable)
        result.conditions.push(condition("Couldn't read " + state.unreadable
            + (state.unreadable === 1 ? " calendar." : " calendars."), true, false));
    if (state.accounts.length) {
        const subject = state.accounts.length > 1 ? "Some" : state.accounts[0].provider === "google" ? "Google" : "Account";
        result.conditions.push(condition(subject + (state.accounts.some(account => account.selected)
            ? " events can't update." : " events aren't shown."), false, true));
    }
    result.conditions = result.conditions.slice(0, 2);
    return result;
}

function validSnapshot(value) {
    const datePattern = /^\d{4}-\d{2}-\d{2}$/;
    return value && [1, 2].includes(value.version) && Number.isInteger(value.id)
        && datePattern.test(value.first) && datePattern.test(value.last)
        && (value.version === 2 ? ["loading", "ready", "stale", "unavailable"] : ["ready", "stale", "unavailable"]).includes(value.status)
        && (value.version === 1 || (typeof value.offline === "boolean"
            && (value.generation === undefined || Number.isSafeInteger(value.generation) && value.generation >= 0)
            && (value.preload === undefined || value.preload === true && Number.isSafeInteger(value.generation)
                && value.status === "ready" && value.unreadable === 0 && value.reason === undefined)
            && Number.isInteger(value.unreadable) && value.unreadable >= 0
            && Array.isArray(value.accounts) && value.accounts.every(account => account
                && Object.keys(account).sort().join(",") === "provider,selected,state"
                && ["google", "other"].includes(account.provider)
                && ["connected", "offline", "signin"].includes(account.state)
                && typeof account.selected === "boolean")
            && (!["stale", "unavailable"].includes(value.status) || validReason(value.reason))
            && (value.reason === undefined || validReason(value.reason))))
        && Array.isArray(value.events) && value.events.length <= 2048
        && value.events.every(event => typeof event.id === "string" && /^[a-f0-9]{64}$/.test(event.id)
            && typeof event.title === "string" && event.title.length <= 320 && boundedTitle(event.title)
            && !/[\x00-\x1f\x7f]/.test(event.title) && typeof event.allDay === "boolean"
            && Number.isFinite(event.start) && Number.isFinite(event.end) && event.end >= event.start
            && datePattern.test(event.first) && datePattern.test(event.last)
            && event.first >= value.first && event.last <= value.last && event.first < event.last
            && (value.version !== 2 || !event.allDay || (datePattern.test(event.spanFirst)
                && datePattern.test(event.spanLast) && event.spanFirst <= event.first
                && event.spanLast >= event.last && event.spanFirst < event.spanLast)));
}

function boundedTitle(title) {
    // Count surrogate pairs once to match the helper's 160-codepoint bound.
    let count = 0;
    for (let i = 0; i < title.length; ++i) {
        const unit = title.charCodeAt(i);
        if (unit >= 0xd800 && unit <= 0xdbff) {
            const next = title.charCodeAt(++i);
            if (!(next >= 0xdc00 && next <= 0xdfff))
                return false;
        } else if (unit >= 0xdc00 && unit <= 0xdfff) {
            return false;
        }
        if (++count > 160)
            return false;
    }
    return true;
}

function validReason(code) {
    return ["calendar_read_failed", "calendar_offline", "registry_unavailable", "output_limit",
        "bridge_unavailable", "query_timeout", "invalid_request", "range", "no_calendars",
        "sources_changed", "events_changed", "calendar_watch_failed", "prefetch_limit", "occurrence_skipped", "ssl_failed", "invalid_response"].includes(code);
}

function terminalReason(code) {
    return ["registry_unavailable", "output_limit", "bridge_unavailable"].includes(code);
}

function emptySnapshot(first, last, status, reason) {
    const value = {first: first, last: last, status: status, events: [], accounts: [], offline: false, unreadable: 0};
    if (reason)
        value.reason = reason;
    return value;
}

function snapshotState(snapshot) {
    if (!snapshot || snapshot.status === "loading")
        return {kind: "unknown"};
    const accounts = (snapshot.accounts || []).filter(account => account.state === "signin")
        .map(account => ({provider: account.provider, selected: account.selected}));
    const detail = {accounts: accounts, unreadable: snapshot.unreadable || 0,
        refreshFailed: snapshot.status === "stale", reason: snapshot.reason || ""};
    if (terminalReason(snapshot.reason) || snapshot.reason === "range")
        return Object.assign(detail, {kind: "unavailable"});
    if (accounts.length)
        return Object.assign(detail, {kind: "needs-action"});
    if (snapshot.offline || snapshot.version !== 2 && snapshot.status === "stale")
        return Object.assign(detail, {kind: "offline"});
    if (snapshot.status === "stale")
        return Object.assign(detail, {kind: "refresh-failed"});
    if (snapshot.reason === "no_calendars")
        return Object.assign(detail, {kind: "no-calendars"});
    if (snapshot.status === "unavailable")
        return Object.assign(detail, {kind: "unavailable"});
    return Object.assign(detail, {kind: detail.unreadable ? "unreadable" : "ready"});
}

function cacheRange(cache, snapshot) {
    if (!["ready", "stale"].includes(snapshot.status))
        return cache;
    return cache.filter(value => value.first !== snapshot.first || value.last !== snapshot.last)
        .concat([snapshot]).slice(-3);
}

function heldRange(cache, first, last) {
    return cache.find(value => value.first === first && value.last === last) || null;
}

function cachePreload(cache, snapshot) {
    const next = cache.filter(value => value.first !== snapshot.first || value.last !== snapshot.last)
        .concat([snapshot]).slice(-25);
    // Bound the UI's copy independently of the helper, including JS UTF-16 storage.
    let records = 0;
    let bytes = 0;
    for (let i = next.length - 1; i >= 0; --i) {
        records += next[i].events.length;
        bytes += JSON.stringify(next[i].events).length * 2;
        if (records > 8192 || bytes > 8 * 1024 * 1024)
            return next.slice(i + 1);
    }
    return next;
}

function supportedRange(date) {
    return !isNaN(date.getTime()) && date.getFullYear() >= 1971
        && addDays(date, 42).getFullYear() <= 2100;
}

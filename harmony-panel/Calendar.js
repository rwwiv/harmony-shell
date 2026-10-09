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

function agendaRows(snapshot, first, count) {
    const rows = [];
    if (!dateKey(first))
        return rows;
    for (let i = 0; i < count; i++) {
        const date = addDays(first, i);
        const key = dateKey(date);
        const status = snapshot && key >= snapshot.first && key < snapshot.last ? snapshot.status : "unavailable";
        const events = eventsOn(snapshot, date);
        for (const event of events.length ? events : [null])
            rows.push({ dayKey: key, date: date, status: status, event: event });
    }
    return rows;
}

function validSnapshot(value) {
    const datePattern = /^\d{4}-\d{2}-\d{2}$/;
    return value && value.version === 1 && Number.isInteger(value.id)
        && datePattern.test(value.first) && datePattern.test(value.last)
        && ["ready", "stale", "unavailable"].includes(value.status)
        && Array.isArray(value.events) && value.events.length <= 2048
        && value.events.every(event => typeof event.id === "string" && /^[a-f0-9]{64}$/.test(event.id)
            && typeof event.title === "string" && event.title.length <= 320
            && !/[\x00-\x1f\x7f]/.test(event.title) && typeof event.allDay === "boolean"
            && Number.isFinite(event.start) && Number.isFinite(event.end) && event.end >= event.start
            && datePattern.test(event.first) && datePattern.test(event.last)
            && event.first >= value.first && event.last <= value.last && event.first < event.last);
}

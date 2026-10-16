.pragma library

function lifetime(urgency, timeout) {
    return urgency === 2 || timeout === 0 ? 0 : timeout > 0 ? timeout : 5000;
}

function coalescingKey(value) {
    return JSON.stringify([value.appName, value.summary, value.body]);
}

function replacementKey(value) {
    const hints = value.hints || {};
    const tag = hints["x-canonical-private-synchronous"] || hints["x-dunst-stack-tag"];
    return tag ? JSON.stringify([value.appName, String(tag)]) : "";
}

function held(value, dnd, fullscreen) {
    return (dnd && value.appName !== "notify-send") || (fullscreen === true && value.urgency !== 2);
}

function missed(value, wasDrawn, hidden) {
    return !value.transient && !wasDrawn && hidden;
}

// Entries are newest first. Overflow only hides, never closes a notification.
function overflow(entries, limit, incumbents) {
    const visible = (incumbents || []).filter(entry => entries.includes(entry)).reverse();
    // Admit oldest first, preserving existing critical cards across new arrivals.
    for (const entry of entries.slice().reverse()) {
        if (visible.includes(entry))
            continue;
        if (visible.length < limit) {
            visible.push(entry);
            continue;
        }
        const replace = visible.findIndex(candidate => candidate.urgency !== 2);
        if (replace >= 0) {
            visible.splice(replace, 1);
            visible.push(entry);
        }
    }
    return entries.filter(entry => visible.includes(entry));
}

function countsHold(entry, listOpen, drawn, frozen, yielded, hidden) {
    return !listOpen && (hidden || (drawn && !frozen && !yielded));
}

function resume(remaining) {
    return Math.max(remaining, 1200);
}

function receivedTime(received, now) {
    const date = new Date(received);
    const today = new Date(now);
    const day = new Date(date.getFullYear(), date.getMonth(), date.getDate());
    const current = new Date(today.getFullYear(), today.getMonth(), today.getDate());
    const age = Math.round((current - day) / 86400000);
    if (age === 0)
        return String(date.getHours()).padStart(2, "0") + ":" + String(date.getMinutes()).padStart(2, "0");
    if (age > 0 && age <= 6)
        return ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][date.getDay()];
    return date.getDate() + " " + ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"][date.getMonth()];
}

function safeBody(body) {
    return String(body).replace(/<[^>]*>/g, function(tag) {
        return /^<\/?(?:b|i|u)>$/i.test(tag) || /^<br\s*\/?>$/i.test(tag) ? tag.toLowerCase() : "";
    });
}

function plainBody(body) {
    return String(body).replace(/<[^>]*>/g, "").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&amp;/g, "&");
}

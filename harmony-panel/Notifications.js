.pragma library

function sourceKey(value) {
    const desktop = String(value.desktopEntry || "").trim().replace(/\.desktop$/, "");
    return desktop ? "desktop:" + desktop : "app:" + String(value.appName || "").trim();
}

function sourceName(value, desktopName = "") {
    const displayName = String(desktopName || "").trim();
    if (displayName)
        return displayName;
    const name = (String(value.appName || "").trim() || String(value.desktopEntry || "").trim()).replace(/\.desktop$/, "");
    // Only shorten recognizable reverse-DNS app IDs, not human labels or
    // short dotted names such as ntfy.sh. Desktop metadata wins when available.
    const qualified = /^(?:com|org|net|io|dev|app)\.(?:[A-Za-z0-9_-]+\.)+([A-Za-z][A-Za-z0-9_-]*)$/.exec(name);
    if (qualified) {
        const label = qualified[1].replace(/[_-]+/g, " ");
        return label[0].toUpperCase() + label.slice(1);
    }
    return name || "Notifications";
}

function sourceGroups(entries) {
    const groups = new Map();
    const sorted = entries.slice().sort((a, b) => b.received - a.received || Number(b.key) - Number(a.key));
    for (const value of sorted) {
        const key = sourceKey(value);
        if (!groups.has(key))
            groups.set(key, {key: key, name: sourceName(value), entries: []});
        groups.get(key).entries.push(value);
    }
    return Array.from(groups.values());
}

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

function held(value, dnd) {
    return dnd && value.appName !== "notify-send";
}

function parseElectronApps(text) {
    const apps = JSON.parse(text);
    if (!Array.isArray(apps))
        throw new Error("expected an array");
    for (const app of apps) {
        if (!app || ![app.desktopEntries, app.appNames].every(names => Array.isArray(names)
                && names.every(name => typeof name === "string" && name.trim().length > 0)))
            throw new Error("each app needs desktopEntries and appNames arrays of nonempty strings");
        if (!app.desktopEntries.length && !app.appNames.length)
            throw new Error("each app needs at least one desktop entry or app name");
    }
    return apps;
}

function notificationIcon(entry, electronApps) {
    const desktop = String(entry.desktopEntry || "").trim().replace(/\.desktop$/, "").toLowerCase();
    const name = String(entry.appName || "").trim().toLowerCase();
    const electron = electronApps.some(app => desktop
            ? app.desktopEntries.some(id => id.trim().replace(/\.desktop$/, "").toLowerCase() === desktop)
            : app.appNames.some(id => id.trim().toLowerCase() === name));
    // notify-send sends theme icons as image-path rather than appIcon. Unwrap
    // those names so the surface's checked lookup can reject missing icons.
    // Actual files and image-data remain attachments for unlisted clients.
    const themeIcon = themeImageIcon(entry.image);
    const icon = String((electron && entry.image) || entry.appIcon || themeIcon || "");
    return themeImageIcon(icon) || icon;
}

function themeImageIcon(image) {
    if (!String(image || "").startsWith("image://icon/"))
        return "";
    const name = artworkIdentity(image);
    return name.startsWith("/") || name.includes(":") ? "" : name;
}

function artworkIdentity(source) {
    let value = String(source || "");
    // Quickshell wraps image-path hints in its icon provider, whereas appIcon
    // can still be a theme name or absolute filename. The fallback parameter
    // does not change the identity of an icon that resolved successfully.
    if (value.startsWith("image://icon/"))
        value = value.slice("image://icon/".length).split("?fallback=")[0];
    if (value.startsWith("file:///")) {
        try {
            value = decodeURIComponent(value.slice("file://".length));
        } catch (_) {
            // Preserve malformed URLs verbatim rather than guessing a match.
        }
    }
    return value;
}

function previewImage(image, appIcon, artwork) {
    const identity = artworkIdentity(image);
    return identity && (identity === artworkIdentity(appIcon) || identity === artworkIdentity(artwork)) ? "" : String(image || "");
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

// Session recovery stores presentation only, never service objects or actions.
var MAX_JOURNAL_RECORDS = 4096;
// A UTF-16 code unit needs at most three UTF-8 bytes, including replacement
// characters. This conservative text limit keeps the on-disk document <= 4 MiB.
var MAX_JOURNAL_UTF16_CODE_UNITS = Math.floor(4 * 1024 * 1024 / 3);

function journalCapacityError() {
    return "checkpoint capacity exceeded (max " + MAX_JOURNAL_RECORDS + " records, "
        + MAX_JOURNAL_UTF16_CODE_UNITS + " UTF-16 code units); pending notifications remain visible but newer state is not durable; dismiss/remove notifications or shorten their content to resume checkpoints";
}

// Bound JSON escaping without allocating an escaped copy of sender-controlled
// text. Stop at the budget; a single huge body never reaches JSON.stringify.
// Budget lone surrogates as escapes even on Qt versions that leave them raw.
function journalStringLength(text, budget) {
    if (text.length > budget)
        return budget + 1;
    let length = text.length;
    for (let index = 0; index < text.length; index++) {
        const code = text.charCodeAt(index);
        if (code === 34 || code === 92 || code === 8 || code === 9 || code === 10 || code === 12 || code === 13)
            length++;
        else if (code < 32)
            length += 5;
        else if (code >= 0xd800 && code <= 0xdbff) {
            const next = text.charCodeAt(index + 1);
            if (next >= 0xdc00 && next <= 0xdfff)
                index++;
            else
                length += 5;
        } else if (code >= 0xdc00 && code <= 0xdfff) {
            length += 5;
        }
        if (length > budget)
            return budget + 1;
    }
    return length;
}

function checkpoint(entries) {
    const selected = [];
    let history = 0;
    for (const entry of entries) {
        if (entry.transient)
            continue;
        const pending = entry.members.length > 0 || entry.recoveryPending === true;
        if (!pending && history++ >= 50)
            continue;
        selected.push(entry);
        // Check record admission before serializing any record at all.
        if (selected.length > MAX_JOURNAL_RECORDS)
            return {error: journalCapacityError()};
    }
    const prefix = '{"version":1,"entries":[';
    let length = prefix.length + 2;
    const saved = [];
    const strings = ["appName", "appIcon", "desktopEntry", "summary", "body", "image"];
    for (const entry of selected) {
        const value = {
            appName: entry.appName || "",
            appIcon: entry.appIcon || "",
            desktopEntry: entry.desktopEntry || "",
            summary: entry.summary || "",
            body: entry.body || "",
            image: String(entry.image || "").startsWith("file:") ? entry.image : "",
            urgency: entry.urgency,
            expireTimeout: entry.expireTimeout,
            received: entry.received,
            count: entry.count,
            missed: entry.missed === true,
            wasDrawn: entry.wasDrawn === true,
            remaining: Math.max(0, entry.remaining || 0),
            pending: entry.members.length > 0 || entry.recoveryPending === true
        };
        // Serialize only the small scalar skeleton, then preflight each string.
        const skeleton = Object.assign({}, value);
        for (const key of strings)
            skeleton[key] = "";
        length += JSON.stringify(skeleton).length + (saved.length ? 1 : 0);
        if (length > MAX_JOURNAL_UTF16_CODE_UNITS)
            return {error: journalCapacityError()};
        for (const key of strings) {
            length += journalStringLength(value[key], MAX_JOURNAL_UTF16_CODE_UNITS - length);
            if (length > MAX_JOURNAL_UTF16_CODE_UNITS)
                return {error: journalCapacityError()};
        }
        saved.push(JSON.stringify(value));
    }
    return {text: prefix + saved.join(",") + "]}"};
}

function recover(text) {
    if (text.length > MAX_JOURNAL_UTF16_CODE_UNITS)
        return {error: "recovery document exceeds " + MAX_JOURNAL_UTF16_CODE_UNITS + " UTF-16 code units"};
    let saved;
    try {
        saved = JSON.parse(text);
    } catch (error) {
        return {error: "invalid JSON"};
    }
    if (!saved || saved.version !== 1 || !Array.isArray(saved.entries))
        return {error: "unsupported recovery document"};
    if (saved.entries.length > MAX_JOURNAL_RECORDS)
        return {error: "recovery document exceeds " + MAX_JOURNAL_RECORDS + " records"};
    const entries = [];
    for (const value of saved.entries) {
        if (!value || ["appName", "appIcon", "desktopEntry", "summary", "body", "image"].some(key => typeof value[key] !== "string")
                || ![0, 1, 2].includes(value.urgency) || !Number.isInteger(value.expireTimeout)
                || !Number.isSafeInteger(value.received) || value.received < 0
                || !Number.isSafeInteger(value.count) || value.count < 1
                || !Number.isFinite(value.remaining) || value.remaining < 0
                || ["pending", "missed", "wasDrawn"].some(key => typeof value[key] !== "boolean"))
            return {error: "invalid notification record at index " + entries.length};
        entries.push({
            // Native notification IDs are unsigned; old IDs never alias new senders.
            key: -entries.length - 1,
            appName: value.appName,
            appIcon: value.appIcon,
            desktopEntry: value.desktopEntry,
            summary: value.summary,
            body: value.body,
            safeBody: safeBody(value.body),
            plainBody: plainBody(value.body),
            image: value.image.startsWith("file:") ? value.image : "",
            urgency: value.urgency,
            expireTimeout: value.expireTimeout,
            received: value.received,
            count: value.count,
            missed: value.missed,
            wasDrawn: value.wasDrawn,
            remaining: value.remaining,
            recoveryPending: value.pending && (lifetime(value.urgency, value.expireTimeout) === 0 || value.remaining > 0),
            transient: false,
            resident: false,
            members: [],
            actions: [],
            hints: {},
            counting: false,
            lastGeneration: true
        });
    }
    return {entries: entries};
}

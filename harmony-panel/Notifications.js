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

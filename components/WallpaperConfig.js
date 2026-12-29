.pragma library

function absolutePath(value) {
    return typeof value === "string" && value.startsWith("/") && !value.includes("\u0000");
}

function imagePath(value) {
    return absolutePath(value) && !/\.(svgz?|pdf)$/i.test(value);
}

function object(value) {
    return value !== null && typeof value === "object" && !Array.isArray(value);
}

function only(value, keys) {
    return Object.keys(value).every(key => keys.includes(key));
}

function session(value) {
    if (value === undefined)
        return {image: "", folder: "", intervalMinutes: 0};
    if (!object(value) || !only(value, ["image", "folder", "intervalMinutes"]))
        return null;
    if (imagePath(value.image) && value.folder === undefined && value.intervalMinutes === undefined)
        return {image: value.image, folder: "", intervalMinutes: 0};
    if (absolutePath(value.folder) && value.image === undefined) {
        const minutes = value.intervalMinutes === undefined ? 15 : value.intervalMinutes;
        if (Number.isInteger(minutes) && minutes >= 0 && minutes <= 1440)
            return {image: "", folder: value.folder.replace(/\/+$/, "") || "/", intervalMinutes: minutes};
    }
    return null;
}

function parse(value) {
    if (object(value) && "session" in value) {
        if (!only(value, ["session"]) || !object(value.session))
            return null;
        const settings = session(value.session);
        return settings && Object.assign(settings, {preparedCache: true});
    }
    return session(value); // Accept the original flat session settings.
}

function fileUrl(path) {
    return "file://" + encodeURIComponent(path).replace(/%2F/g, "/");
}

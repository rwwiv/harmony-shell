.pragma library

function absolutePath(value) {
    return typeof value === "string" && value.startsWith("/") && !value.includes("\u0000");
}

function parse(value) {
    if (value === undefined)
        return {image: "", folder: "", intervalMinutes: 0};
    if (!value || typeof value !== "object" || Array.isArray(value))
        return null;
    if (absolutePath(value.image) && value.folder === undefined && value.intervalMinutes === undefined)
        return {image: value.image, folder: "", intervalMinutes: 0};
    if (absolutePath(value.folder) && value.image === undefined) {
        const minutes = value.intervalMinutes === undefined ? 15 : value.intervalMinutes;
        if (Number.isInteger(minutes) && minutes >= 0 && minutes <= 1440)
            return {image: "", folder: value.folder.replace(/\/+$/, "") || "/", intervalMinutes: minutes};
    }
    return null;
}

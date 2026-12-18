function fileUrl(path) {
    return "file://" + path.split("/").map(part => encodeURIComponent(part)).join("/");
}

function resolve(icon, themeLookup, looseIcons) {
    const name = icon || "application-x-executable";
    // Desktop files may specify a path instead of a themed icon name.
    if (name.startsWith("/"))
        return fileUrl(name);
    if (name.startsWith("file://"))
        return name;
    const themed = themeLookup(name);
    if (themed)
        return themed;
    if (Object.prototype.hasOwnProperty.call(looseIcons, name))
        return looseIcons[name];
    const fallback = themeLookup("application-x-executable");
    if (fallback)
        return fallback;
    if (Object.prototype.hasOwnProperty.call(looseIcons, "application-x-executable"))
        return looseIcons["application-x-executable"];
    console.warn("harmony-launcher: icon and generic fallback unavailable:", name);
    return "";
}

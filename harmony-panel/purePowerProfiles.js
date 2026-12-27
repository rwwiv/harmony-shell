.pragma library

var genericIconPath = "M3.5 16.5 A8 8 0 1 1 18.5 16.5 Z M11 13 L14.5 9.5";

function label(id) {
    return id === "power-saver" ? "Power saver" : id === "balanced" ? "Balanced" : "Performance";
}

function fromPlatformProfile(profile) {
    switch (profile) {
    case "low-power":
    case "quiet":
    case "cool":
        return "power-saver";
    case "balanced":
    case "performance":
        return profile;
    default:
        return "";
    }
}

function iconPath(id) {
    switch (id) {
    case "power-saver":
        return "M5 16 C1 9 8 4 18 4 C18 13 14 19 7 17 M4 19 L12.5 10.5";
    case "balanced":
        return "M11 3 V18 M7 18 H15 M4.5 6 H17.5 M4.5 6 L1.5 13 H7.5 Z M17.5 6 L14.5 13 H20.5 Z";
    case "performance":
        return "M12.5 2 L4.5 12 H10 L9.5 20 L17.5 9.5 H12 Z";
    default:
        return "";
    }
}

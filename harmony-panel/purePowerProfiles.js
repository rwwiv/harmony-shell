.pragma library

function label(id) {
    return id === "power-saver" ? "Power saver" : id === "balanced" ? "Balanced" : "Performance";
}

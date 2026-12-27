.pragma library

// Waybar's configured ID groups are labels, never monitor ownership rules.
function label(id) {
    return Number.isInteger(id) && id >= 1 && id <= 30
        ? ["一", "二", "三", "四", "五", "六", "七", "八", "九", "〇"][(id - 1) % 10]
        : "余";
}

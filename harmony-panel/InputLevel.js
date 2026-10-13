function fraction(peak) {
    if (!(peak > 0))
        return 0;
    return Math.max(0, Math.min(1, 1 + Math.log10(peak)));
}

function wanted(popupActive, available, muted) {
    return popupActive && available && !muted;
}

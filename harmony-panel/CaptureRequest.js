.pragma library

function allowed(mode, active) {
    if (mode === "record")
        return active === false;
    if (mode === "screenshot")
        return active !== true;
    return false;
}

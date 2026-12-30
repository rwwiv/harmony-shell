.pragma library

// Resource directories stay beside QML. Only the installed share tree redirects
// executables; a checkout or copied offline fixture keeps its sibling helpers.
function helpers(resourceDirectory, home, dataHome, helperRoot, shareRoot) {
    const share = shareRoot || (dataHome || home + "/.local/share").replace(/\/+$/, "") + "/harmony";
    const resources = resourceDirectory.replace(/\/$/, "");
    if (helperRoot)
        return helperRoot.replace(/\/$/, "") + "/harmony-panel";
    return resources === share.replace(/\/$/, "") + "/harmony-panel"
        ? home + "/.local/lib/harmony/harmony-panel" : resources;
}

function compiledPanelHelper(resourceDirectory, home, dataHome, name) {
    const resources = resourceDirectory.replace(/\/$/, "");
    const installed = helpers(resources, home, dataHome, "", "");
    return (installed === resources ? resources + "/../build" : installed) + "/" + name;
}

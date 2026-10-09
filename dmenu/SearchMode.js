.import "MathQuery.js" as MathQuery

// Selection policy lives here, not in providers or result renderers. A future
// prefix parser can strip its prefix here; a dropdown can set selectedMode.
function resolve(input, selectedMode) {
    const query = String(input || "").trim();
    let mode = selectedMode || "auto";
    if (mode === "auto")
        mode = MathQuery.isMath(query) ? "calculator" : "mixed";
    if (!["mixed", "apps", "files", "calculator"].includes(mode))
        throw new Error("Unknown search mode");
    return {
        mode: mode,
        query: query,
        apps: mode === "mixed" || mode === "apps",
        files: mode === "mixed" || mode === "files",
        calculator: mode === "calculator"
    };
}

function results(route, apps, files, calculations) {
    if (route.calculator)
        return calculations;
    return (route.apps ? apps : []).concat(route.files ? files : []);
}

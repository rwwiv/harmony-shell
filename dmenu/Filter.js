// Return original strings unchanged; filtering never becomes shell evaluation.
function score(text, query) {
    const value = text.toLowerCase();
    const needle = query.toLowerCase().trim();
    if (!needle)
        return {kind: 0, value: 0};
    const contiguous = value.indexOf(needle);
    if (contiguous >= 0)
        return {kind: 0, value: contiguous};
    let position = -1;
    let gaps = 0;
    for (const character of needle) {
        const next = value.indexOf(character, position + 1);
        if (next < 0)
            return null;
        gaps += next - position - 1;
        position = next;
    }
    return {kind: 1, value: value.length + gaps};
}

function matching(options, query) {
    const rows = [];
    for (let index = 0; index < options.length; index++) {
        const rank = score(options[index], query);
        if (rank !== null)
            rows.push({text: options[index], index: index, rank: rank});
    }
    rows.sort((a, b) => a.rank.kind - b.rank.kind || a.rank.value - b.rank.value || a.index - b.index);
    return rows;
}

function matchingApplications(applications, query, usage = null, alphabetical = false) {
    const matches = [];
    const needle = query.trim().toLowerCase();
    for (const application of applications) {
        let best = null;
        for (let field = 0; field < application.searchFields.length; field++) {
            const rank = score(application.searchFields[field], query);
            if (rank !== null && (best === null || field < best.field))
                best = {field: field, kind: rank.kind, value: rank.value};
        }
        if (best !== null)
            matches.push({
                application: application,
                rank: best,
                exactName: application.searchFields[0].toLowerCase() === needle,
                launches: alphabetical ? 0 : usage?.get(application.desktopId) || 0
            });
    }
    const byName = (a, b) => a.application.text.localeCompare(b.application.text)
        || a.application.desktopId.localeCompare(b.application.desktopId);
    // Usage breaks ties, never promoting a weaker match over a better one.
    matches.sort(alphabetical ? byName : (a, b) => b.exactName - a.exactName || a.rank.field - b.rank.field || a.rank.kind - b.rank.kind
        || a.rank.value - b.rank.value
        || b.launches - a.launches || byName(a, b));
    return matches.map(match => match.application);
}

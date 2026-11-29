function groups(rows) {
    const grouped = new Map();
    for (const row of rows) {
        // Unicode names preserve identity when mixed-tone sequences use a
        // different ZWJ spelling from their neutral form (notably handshakes).
        const name = row.text.replace(/[:,] (?:light|medium-light|medium|medium-dark|dark) skin tone/g, "").replace(/: /g, ", ").replace(/^(kiss|couple with heart), person, person$/, "$1");
        if (!grouped.has(name))
            grouped.set(name, []);
        grouped.get(name).push(row);
    }
    return Array.from(grouped.values()).map(variants => {
        const base = variants.find(row => !/[\u{1f3fb}-\u{1f3ff}]/u.test(row.value)) || variants[0];
        return Object.assign({}, base, {
            variants: [base].concat(variants.filter(row => row !== base)),
            keywords: Array.from(new Set(variants.reduce((words, row) => words.concat(row.keywords), [])))
        });
    });
}

function preferred(row, choices) {
    const value = choices[row.value];
    return (row.variants || [row]).find(variant => variant.value === value) || row;
}

function parseChoices(text) {
    const document = JSON.parse(text);
    if (!document || document.version !== 1 || !document.choices || typeof document.choices !== "object" || Array.isArray(document.choices) || Object.keys(document.choices).length > 4096 || !Object.entries(document.choices).every(([key, value]) => key.length > 0 && key.length <= 128 && typeof value === "string" && value.length > 0 && value.length <= 128))
        throw new Error("Invalid emoji preferences");
    return document.choices;
}

function matching(rows, input) {
    const query = String(input || "").toLowerCase().trim();
    if (!query)
        return rows;
    const tokens = query.split(/\s+/);
    return rows.filter(row => {
        const fields = [row.value, row.text, row.detail].concat(row.keywords, (row.variants || []).map(variant => variant.value + " " + variant.text)).join(" ").toLowerCase();
        return tokens.every(token => fields.includes(token));
    }).sort((a, b) => {
        const rank = row => row.value === query || row.text.toLowerCase() === query ? 0 : row.text.toLowerCase().startsWith(query) ? 1 : 2;
        return rank(a) - rank(b);
    });
}

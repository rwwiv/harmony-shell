.pragma library

function parse(text) {
    // Tokenize strings first so comment markers and commas in values stay literal.
    const tokens = /"(?:[^"\\]|\\[\s\S])*"|\/\/[^\r\n]*|\/\*[\s\S]*?\*\/|[ \t\r\n]+|[\s\S]/g;
    const parts = [];
    let previous = "";
    let trailingComma = -1;
    let match;
    while ((match = tokens.exec(text)) !== null) {
        const token = match[0];
        if (token.startsWith("//") || token.startsWith("/*")) {
            // Keep tokens separated: e.g. 1/* comment */2 is not 12.
            parts.push(" ");
            continue;
        }
        if (/^[ \t\r\n]/.test(token)) {
            parts.push(token);
            continue;
        }
        if ((token === "}" || token === "]") && trailingComma !== -1)
            parts[trailingComma] = "";
        // Do not turn [,], {,} or [1,,] into valid JSON.
        trailingComma = token === "," && previous && !"[{,:".includes(previous)
            ? parts.length : -1;
        parts.push(token);
        previous = token;
    }
    return JSON.parse(parts.join(""));
}

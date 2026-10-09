function isMath(query) {
    const text = String(query || "").trim().replace(/−/g, "-");
    if (!text)
        return false;
    const conversion = text.includes("->") || text.includes("→") || /\s+to(?:\s|$)/.test(text);
    const scientific = /^[+-]?(?:\d+(?:\.\d*)?|\.\d+)[eE][+-]?\d+(?=$|[\s()+\-*/^%×÷])/.test(text);
    // Common names, paths, dates, and extensions should remain searchable.
    if (/^\d{4}[-/]\d{2}[-/]\d{2}(?:$|[\s._T])/.test(text) || /\.[A-Za-z][A-Za-z0-9]*$/.test(text))
        return false;
    if (!conversion && !scientific && (/^\d+[A-Za-z_][\w.-]*(?=\s|$)/.test(text) || /^\d[\w.-]*(?:\/[A-Za-z_][\w.-]*)+\/?$/.test(text)))
        return false;
    if (/^\d+(?:\.\d+)?-[A-Za-z_][\w-]*(?=\s|$)/.test(text) && !/^\d+(?:\.\d+)?-(?:pi|tau|e)(?=$|\s*[+*/^%-])/.test(text))
        return false;
    if (/^(sqrt|cbrt|sin|cos|tan|asin|acos|atan|atan2|ln|log|log10|log2|exp|abs|floor|ceil|round|min|max)\s*\(/.test(text))
        return true;
    const operand = text.replace(/^[\s(]+/, "");
    const startsWithOperand = /^[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?(?=$|[\s()+\-*/^%×÷])/.test(operand)
        || (conversion && /^[+-]?(?:\d+(?:\.\d*)?|\.\d+)/.test(operand))
        || /^(pi|tau|e|π|τ)(?=$|[\s+\-*/^%()])/.test(operand);
    if (!startsWithOperand)
        return false;
    return /[+*/^%×÷()\-]/.test(text) || conversion;
}

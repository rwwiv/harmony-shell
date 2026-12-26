function name(node) {
    return node ? node.nickname || node.description || node.name : "";
}

function selectable(node, microphone) {
    // Easy Effects routes applications itself and expects hardware defaults.
    return !!node && node.name !== "easyeffects_sink" && node.name !== "easyeffects_source"
        && !node.isStream && !!node.audio && (microphone ? !node.isSink : node.isSink);
}

function rows(nodes, microphone, currentId) {
    return nodes.filter(node => selectable(node, microphone)).map(node => ({
        id: node.id,
        name: name(node),
        selected: node.id === currentId
    })).sort((a, b) => a.name.localeCompare(b.name) || a.id - b.id);
}

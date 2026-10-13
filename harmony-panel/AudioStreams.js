// Discovery must not read readiness, properties, or audio before tracking.
function streams(nodes, streamType) {
    return nodes.filter(node => node && node.isStream && node.type === streamType);
}

function rows(nodes, streamType) {
    const result = streams(nodes, streamType).filter(node => node.ready && node.audio).map(node => {
        const properties = node.properties || {};
        if (node.name === "quickshell-peak-monitor" || properties["node.name"] === "quickshell-peak-monitor" || properties["application.name"] === "Quickshell Peak Detect")
            return null;
        const name = properties["application.name"] || node.description || node.name || "Application";
        const media = properties["media.name"] || "";
        return {
            id: node.id,
            name: name,
            media: media,
            label: media && media !== name ? name + " · " + media : name,
            // Bind audio fields in the delegate: reading them here rebuilds the
            // array model on feedback and destroys the slider being manipulated.
            node: node
        };
    }).filter(row => row !== null);
    // Keep separate streams, including same-app streams, independently controllable.
    const labels = result.map(row => row.label);
    for (const row of result) {
        if (labels.filter(label => label === row.label).length > 1)
            row.label += " (#" + row.id + ")";
    }
    return result.sort((a, b) => a.name.localeCompare(b.name) || a.id - b.id);
}

function setVolume(nodes, serviceReady, streamType, id, value) {
    if (!Number.isFinite(value))
        return "Invalid application volume.";
    const node = serviceReady ? streams(nodes, streamType).find(candidate => candidate.id === id) : null;
    if (!node || !node.ready || !node.audio)
        return "That application stream is no longer available.";
    node.audio.volume = Math.max(0, Math.min(1, value));
    return "";
}

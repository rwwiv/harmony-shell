// A card route is a picker entry even when its profile has no live sink.
function profileDevices(profile, mediaClass) {
    const entry = profile?.classes?.find(item => Array.isArray(item) && item[0] === mediaClass);
    return (entry?.[3] ?? []).slice().sort((a, b) => a - b).join(",");
}

function profileFor(params, route, current) {
    const candidates = (params.EnumProfile ?? []).filter(profile =>
        Number.isInteger(profile.index) && profile.available !== "no" && route.profiles.includes(profile.index));
    const oppositeDirection = route.direction === "Input" ? "Output" : "Input";
    const oppositeClass = oppositeDirection === "Input" ? "Audio/Source" : "Audio/Sink";
    const currentDevices = profileDevices(current, oppositeClass);
    const activeRoutes = (params.Route ?? []).filter(route => route.direction === oppositeDirection
        && (route.profile === undefined || route.profile === current?.index));
    const preservesOtherSide = profile => profileDevices(profile, oppositeClass) === currentDevices
        && activeRoutes.every(route => !route.profiles || route.profiles.includes(profile.index));
    return candidates.find(profile => profile.index === current?.index)
        ?? candidates.sort((a, b) => Number(preservesOtherSide(b)) - Number(preservesOtherSide(a))
            || b.priority - a.priority || a.index - b.index)[0];
}

function graph(objects, microphone) {
    if (!Array.isArray(objects))
        throw new Error("Expected a PipeWire object list");
    const direction = microphone ? "Input" : "Output";
    const mediaClass = microphone ? "Audio/Source" : "Audio/Sink";
    const nodes = [];
    const hiddenNodes = [];
    for (const object of objects) {
        const props = object.info?.props;
        if (object.type !== "PipeWire:Interface:Node" || !props)
            continue;
        // WirePlumber inserts a targeted smart filter itself. Keep ordinary
        // portless devices (including manually selected virtual devices).
        if ((props["filter.smart"] === true || props["filter.smart"] === "true")
                && props["filter.smart.target"]) {
            hiddenNodes.push(object.id);
            continue;
        }
        if (props["media.class"] === mediaClass)
            nodes.push({id: object.id, card: Number(props["device.id"]), device: Number(props["card.profile.device"])});
    }
    const routes = [];
    for (const card of objects) {
        const params = card.info?.params;
        const cardName = card.info?.props?.["device.name"];
        if (card.type !== "PipeWire:Interface:Device" || !cardName || !params?.EnumRoute)
            continue;
        const current = params.Profile?.[0];
        for (const route of params.EnumRoute) {
            if (route.direction !== direction || !Number.isInteger(route.index) || !route.name
                    || !Array.isArray(route.profiles) || !Array.isArray(route.devices))
                continue;
            const nodesForRoute = route.profiles.includes(current?.index)
                ? nodes.filter(node => node.card === card.id && route.devices.includes(node.device)) : [];
            hiddenNodes.push(...nodesForRoute.map(node => node.id));
            if (route.available === "no")
                continue;
            const profile = profileFor(params, route, current);
            if (!profile)
                continue;
            const activeNodes = nodesForRoute.filter(node => (params.Route ?? []).some(active =>
                active.direction === direction && active.device === node.device && active.index === route.index
                    && (active.profile === undefined || active.profile === current?.index)));
            routes.push({
                id: JSON.stringify([cardName, route.name]),
                name: route.description || route.name,
                cardName: card.info.props["device.description"] || cardName,
                cardId: card.id,
                routeIndex: route.index,
                profileIndex: profile.index,
                needsProfile: profile.index !== current?.index,
                nodes: nodesForRoute.map(node => node.id),
                activeNodes: activeNodes.map(node => node.id)
            });
        }
    }
    return {routes, hiddenNodes};
}

function rows(snapshot, nativeRows, currentId) {
    if (!snapshot)
        return nativeRows;
    const devices = nativeRows.filter(row => !snapshot.hiddenNodes.includes(row.id))
        .concat(snapshot.routes.map(route => ({
            id: route.id,
            name: route.name,
            cardName: route.cardName,
            selected: route.activeNodes.includes(currentId)
        })));
    return devices.map(row => ({
        id: row.id,
        name: row.cardName && devices.some(other => other !== row && other.name === row.name)
            ? row.name + " · " + row.cardName : row.name,
        selected: row.selected
    })).sort((a, b) => a.name.localeCompare(b.name) || String(a.id).localeCompare(String(b.id)));
}

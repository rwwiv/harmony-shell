.pragma library

function hasOwn(value, key) {
    return Object.prototype.hasOwnProperty.call(value, key);
}

function fields(value, required, optional) {
    if (value === null || typeof value !== "object" || Array.isArray(value))
        return false;
    const keys = Object.keys(value);
    for (let i = 0; i < keys.length; ++i) {
        if (required.indexOf(keys[i]) === -1 && optional.indexOf(keys[i]) === -1)
            return false;
    }
    for (let i = 0; i < required.length; ++i) {
        if (!hasOwn(value, required[i]))
            return false;
    }
    return true;
}

function text(value, maximum, allowEmpty) {
    return typeof value === "string" && (allowEmpty || value.length > 0)
        && value.length <= maximum && !/[\x00-\x1f\x7f]/.test(value);
}

function identifier(value) {
    return text(value, 64, false) && /^[a-z][a-z0-9_-]{0,63}$/.test(value);
}

function executable(value) {
    if (!/^\/usr\/(?:local\/)?bin\/.+/.test(value))
        return false;
    const segments = value.split("/");
    for (let i = 1; i < segments.length; ++i) {
        if (segments[i] === "." || segments[i] === ".." || segments[i] === "")
            return false;
    }
    return true;
}

function invalid() {
    // Config contents must never enter diagnostics, including unexpected fields.
    return {ok: false, error: "Invalid login configuration"};
}

function scaleFactor(value) {
    return typeof value === "number" && Number.isFinite(value) && value >= 0.5 && value <= 3;
}

function scaling(value) {
    if (!fields(value, [], ["owner", "mode", "referenceDpi", "factor", "outputs", "outputScales"]))
        return null;
    const owner = hasOwn(value, "owner") ? value.owner : "content";
    const mode = hasOwn(value, "mode") ? value.mode : "physical";
    const referenceDpi = hasOwn(value, "referenceDpi") ? value.referenceDpi : 144;
    const factor = hasOwn(value, "factor") ? value.factor : 1;
    const outputs = hasOwn(value, "outputs") ? value.outputs : [];
    const outputScales = hasOwn(value, "outputScales") ? value.outputScales : [];
    if (["content", "compositor"].indexOf(owner) === -1 || ["native", "physical"].indexOf(mode) === -1
            || typeof referenceDpi !== "number" || !Number.isFinite(referenceDpi)
            || referenceDpi < 96 || referenceDpi > 192 || !scaleFactor(factor)
            || !Array.isArray(outputs) || outputs.length > 32
            || !Array.isArray(outputScales) || outputScales.length > 32
            || (owner === "compositor" && (mode !== "physical" || outputs.length !== 0)))
        return null;
    const result = [];
    const names = [];
    for (const output of outputs) {
        if (!fields(output, ["name", "factor"], []) || !text(output.name, 128, false)
                || !scaleFactor(output.factor) || names.indexOf(output.name) !== -1)
            return null;
        names.push(output.name);
        result.push(Object.freeze({name: output.name, factor: output.factor}));
    }
    const scales = [];
    const scaleNames = [];
    for (const output of outputScales) {
        if (!fields(output, ["name", "scale"], []) || !text(output.name, 128, false)
                || !/^[A-Za-z0-9_.:-]+$/.test(output.name) || ["-", "--"].indexOf(output.name) !== -1
                || typeof output.scale !== "number" || !Number.isFinite(output.scale)
                || output.scale < 0.5 || output.scale > 4 || scaleNames.indexOf(output.name) !== -1)
            return null;
        scaleNames.push(output.name);
        scales.push(Object.freeze({name: output.name, scale: output.scale}));
    }
    return Object.freeze({owner: owner, mode: mode, referenceDpi: referenceDpi, factor: factor,
        outputs: Object.freeze(result), outputScales: Object.freeze(scales)});
}

function validate(value) {
    if (!fields(value, ["schemaVersion", "accounts", "defaultAccount", "sessions", "defaultSession"],
                ["preferredOutput", "operationTimeoutMs", "scaling", "maximumRefresh"]) || value.schemaVersion !== 1)
        return invalid();

    const outputPreference = hasOwn(value, "preferredOutput") ? value.preferredOutput : "";
    const operationTimeoutMs = hasOwn(value, "operationTimeoutMs") ? value.operationTimeoutMs : 30000;
    const displayScaling = scaling(hasOwn(value, "scaling") ? value.scaling : {});
    const maximumRefresh = hasOwn(value, "maximumRefresh") ? value.maximumRefresh : true;
    if (!text(outputPreference, 128, true)
            || displayScaling === null
            || typeof maximumRefresh !== "boolean"
            || typeof operationTimeoutMs !== "number" || !Number.isInteger(operationTimeoutMs)
            || operationTimeoutMs < 5000 || operationTimeoutMs > 120000)
        return invalid();
    if (!Array.isArray(value.accounts) || value.accounts.length < 1 || value.accounts.length > 16
            || !Array.isArray(value.sessions) || value.sessions.length < 1 || value.sessions.length > 16)
        return invalid();

    const accounts = [];
    const accountIds = [];
    const usernames = [];
    for (let i = 0; i < value.accounts.length; ++i) {
        const account = value.accounts[i];
        if (!fields(account, ["id", "label", "username"], [])
                || !identifier(account.id) || !text(account.label, 256, false)
                || !text(account.username, 256, false) || account.username.trim() !== account.username
                || accountIds.indexOf(account.id) !== -1 || usernames.indexOf(account.username) !== -1)
            return invalid();
        accountIds.push(account.id);
        usernames.push(account.username);
        accounts.push(Object.freeze({id: account.id, label: account.label, username: account.username}));
    }

    const sessions = [];
    const sessionIds = [];
    for (let i = 0; i < value.sessions.length; ++i) {
        const session = value.sessions[i];
        if (!fields(session, ["id", "label", "command", "desktop"], [])
                || !identifier(session.id) || !text(session.label, 256, false)
                || !text(session.desktop, 128, false)
                || !/^[A-Za-z0-9_-]+(?::[A-Za-z0-9_-]+)*$/.test(session.desktop)
                || sessionIds.indexOf(session.id) !== -1
                || !Array.isArray(session.command) || session.command.length < 1 || session.command.length > 32)
            return invalid();
        const command = [];
        for (let j = 0; j < session.command.length; ++j) {
            const argument = session.command[j];
            if (typeof argument !== "string" || argument.length > 4096 || argument.indexOf("\x00") !== -1)
                return invalid();
            command.push(argument);
        }
        if (!executable(command[0]))
            return invalid();
        sessionIds.push(session.id);
        sessions.push(Object.freeze({
            id: session.id,
            label: session.label,
            command: Object.freeze(command),
            desktop: session.desktop
        }));
    }

    if (accountIds.indexOf(value.defaultAccount) === -1 || sessionIds.indexOf(value.defaultSession) === -1)
        return invalid();

    // Own every launch-policy container; callers cannot mutate the input into it.
    return {ok: true, value: Object.freeze({
        schemaVersion: 1,
        preferredOutput: outputPreference || "external",
        scaling: displayScaling,
        maximumRefresh: maximumRefresh,
        accounts: Object.freeze(accounts),
        defaultAccount: value.defaultAccount,
        sessions: Object.freeze(sessions),
        defaultSession: value.defaultSession,
        operationTimeoutMs: operationTimeoutMs
    })};
}

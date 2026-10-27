.pragma library

// Hand-authored solid-cutout contours from the approved graphic-icons study.
// Coordinates are native 22×22, except battery (26×18). Counters are transparent.
const unknown = "M 7,7 C 7,2 15,2 15,7 C 15,10 12,10 12,12 H 9.5 V 10.5 C 9.5,8 12.5,8 12.5,6.8 C 12.5,5 9.5,5 9.5,7 Z M 9.5,14 H 12 V 17 H 9.5 Z";
const ethernet = "M 4,7 H 7 V 4 H 15 V 7 H 18 V 18 H 4 Z M 6,11 H 8 V 16 H 6 Z M 10,11 H 12 V 16 H 10 Z M 14,11 H 16 V 16 H 14 Z";
const wifi = ["M 2,8 C 7,2 15,2 20,8 L 18,10 C 14,5.5 8,5.5 4,10 Z", "M 5,11 C 8.5,7 13.5,7 17,11 L 15,13 C 12.5,10.5 9.5,10.5 7,13 Z", "M 8,14 Q 11,10.5 14,14 L 11,18 Z"];
const wifiOutline = ["M 2.51,7.98 C 7.352,2.501 14.648,2.501 19.49,7.98 L 18.012,9.458 C 13.921,5.178 8.079,5.178 3.988,9.458 Z", "M 5.517,10.987 C 8.8,7.502 13.2,7.502 16.483,10.987 L 14.994,12.475 C 12.472,10.173 9.528,10.173 7.006,12.475 Z", "M 8.484,14.02 C 10.206,12.16 11.794,12.16 13.516,14.02 L 11,17.375 Z"];
const slash = "M 4,3 L 19,18 L 17.5,19.5 L 2.5,4.5 Z";
const body = "M 3,8 H 6.5 L 11,4 V 18 L 6.5,14 H 3 Z";
const waves = ["M 13,9 H 15 V 13 H 13 Z", "M 16,7 H 18 V 15 H 16 Z", "M 19,5 H 21 V 17 H 19 Z"];
const bluetooth = "M 10,3 L 17,7.5 L 12.5,11 L 17,14.5 L 10,19 V 13.5 L 6,17 L 4.5,15.5 L 9,11 L 4.5,6.5 L 6,5 L 10,8.5 Z M 12,6.5 V 9 L 14,7.5 Z M 12,13 V 15.5 L 14,14 Z";
const rim = "M 2,3 H 20 V 15 H 2 Z M 4,5 H 18 V 13 H 4 Z";
// Retain the approved open terminal cutout and lower rail's x20 extent.
const badgeRim = "M 2,3 H 20 V 5 H 4 V 13 H 20 V 15 H 2 Z";
// Leave one native pixel before the hold plug's left prong at x20.
const holdRim = "M 2,3 H 19 V 5 H 4 V 13 H 20 V 15 H 2 Z";
const terminal = "M 21,6 H 23 V 12 H 21 Z";
const paths = {
    "tray-layers": ["M 11,3 L 19,7 L 11,11 L 3,7 Z M 11,5 L 7,7 L 11,9 L 15,7 Z", "M 3,9 L 11,13 L 19,9 V 11 L 11,15 L 3,11 Z", "M 3,13 L 11,17 L 19,13 V 15 L 11,19 L 3,15 Z"],
    "tray-circle": ["M 3,11 A 8,8 0 1 1 19,11 A 8,8 0 1 1 3,11 Z M 5,11 A 6,6 0 1 1 17,11 A 6,6 0 1 1 5,11 Z"],
    search: ["M 3,9.5 A 6.5,6.5 0 1 1 16,9.5 A 6.5,6.5 0 1 1 3,9.5 Z M 5,9.5 A 4.5,4.5 0 1 1 14,9.5 A 4.5,4.5 0 1 1 5,9.5 Z", "M 14.207,12.793 L 19.307,17.893 L 17.893,19.307 L 12.793,14.207 Z"],
    unknown: [unknown],
    error: ["M 9.5,4 H 12.5 L 12,12 H 10 Z M 9.5,14 H 12.5 V 17 H 9.5 Z"],
    ethernet: [ethernet],
    "ethernet-disconnected": [{d: ethernet, dim: true}],
    microphone: ["M 8,6 A 3,2 0 0 1 14,6 V 10 A 3,2 0 0 1 8,10 Z", "M 5,9 H 7 V 10 C 7,14 15,14 15,10 V 9 H 17 V 10 C 17,13 15,15 12,15 V 16 H 15 V 18 H 7 V 16 H 10 V 15 C 7,15 5,13 5,10 Z"],
    "microphone-muted": ["M 8,5.2 A 3,2 0 0 1 14,6 V 8.5 Z M 8,10.5 L 9.5,12 H 9 Q 8,11.8 8,10.5 Z", "M 5,10 H 7 Q 7,14 11,13.5 L 13,15.5 H 12 V 16 H 15 V 18 H 7 V 16 H 10 V 15 C 7,15 5,13 5,10 Z M 15,9 H 17 V 10 Q 17,12 16,13 L 14.5,11.5 Q 15,10.5 15,9 Z", slash],
    "speaker-muted": ["M 8,6.5 L 11,4 V 9.5 Z M 3,8 H 4.5 L 11,14.5 V 18 L 6.5,14 H 3 Z", slash],
    "bluetooth-on": [bluetooth],
    "bluetooth-connected": [bluetooth, "M 2,10 H 4 V 12 H 2 Z M 19,10 H 21 V 12 H 19 Z"],
    "bluetooth-off": ["M 10,3 L 17,7.5 L 14,10 L 12.5,8.5 L 14,7.5 L 12,6 V 8 L 10,6 Z M 10,14 L 7,17 L 5.5,15.5 L 8,13 Z M 10,16 L 12,18 L 10,19 Z", slash],
    "tailscale-connected": ["M 11,3 L 18,5.5 V 10 C 18,14 15,17 11,19 C 7,17 4,14 4,10 V 5.5 Z M 11,6 L 7,7.5 V 10 C 7,12.5 9,14.5 11,16 C 13,14.5 15,12.5 15,10 V 7.5 Z"],
    "tailscale-off": ["M 8,4 L 11,3 L 18,5.5 V 10 Q 18,12 17,13.5 L 14.8,11.3 Q 15,10.5 15,10 V 7.5 L 11,6 Z M 4,8 L 7,11 Q 7.5,13.5 11,16 L 12.2,15 L 14.5,17.3 L 11,19 C 7,17 4,14 4,10 Z", slash],
    dnd: ["M 9,3 C 1,4 1,16 9,18 C 15,20 19,15 19,11 C 14,15 7,10 9,3 Z"],
    awake: ["M 2,11 Q 11,-1 20,11 Q 11,23 2,11 Z M 15,11 A 4,4 0 1 1 7,11 A 4,4 0 1 1 15,11 Z M 12.5,11 A 1.5,1.5 0 1 1 9.5,11 A 1.5,1.5 0 1 1 12.5,11 Z"],
    idle: ["M 3,7 Q 11,15 19,7 L 20,9 L 17,11 L 19,14 L 17,15 L 15,12 L 12,13 V 17 H 10 V 13 L 7,12 L 5,15 L 3,14 L 5,11 L 2,9 Z"],
    "power-saver": ["M 4,17 C 0,6 13,3 19,3 C 20,15 14,19 7,17 L 14,8 L 4,19 L 2,17 Z"],
    performance: ["M 2,4 H 6 L 13,11 L 6,18 H 2 L 9,11 Z M 10,4 H 14 L 21,11 L 14,18 H 10 L 17,11 Z"]
};

function contours(kind, level) {
    if (kind.startsWith("wifi-"))
        return wifi.map((d, i) => Number(kind.slice(5)) < 3 - i ? {d: wifiOutline[i], outline: true} : {d: d});
    if (/^speaker-[0-3]$/.test(kind))
        return [body].concat(waves.slice(0, Number(kind.slice(8)))).map(d => ({d: d}));
    if (kind.startsWith("battery-")) {
        const badge = kind === "battery-charging" || kind === "battery-hold";
        const result = [{d: kind === "battery-hold" ? holdRim : badge ? badgeRim : rim}];
        if (!badge)
            result.push({d: terminal});
        if (kind === "battery-unknown") {
            result.push({d: "M 8,7 C 8,4 14,4 14,7 Q 14,8 12,9 H 10 Q 10,7.5 12,7 Q 12,6 10,6 V 7 Z M 10,10 H 12 V 12 H 10 Z"});
        } else if (Number.isFinite(level) && level > 0) {
            result.push({d: "M 6,7 H " + (6 + 10 * Math.min(1, level)) + " V 11 H 6 Z", level: true});
        }
        if (kind === "battery-charging")
            result.push({d: "M 23,4 L 19,9 H 22 L 21,14 L 26,8 H 23 Z"});
        if (kind === "battery-hold")
            result.push({d: "M 20,4 H 22 V 7 H 23 V 4 H 25 V 7 H 26 V 9 Q 26,11 24,11 V 14 H 22 V 11 Q 20,11 20,9 Z"});
        return result;
    }
    return (paths[kind] || []).map(p => typeof p === "string" ? {d: p} : p);
}

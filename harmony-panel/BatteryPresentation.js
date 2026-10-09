.pragma library

// Adapt the existing Battery.view lines without changing the service interface.
// Only recognize its exact formats; preserve every other line as a paragraph.
function view(lines) {
    const result = {
        title: "Battery",
        subtitle: "Battery unavailable",
        estimate: "",
        details: [],
        paragraphs: []
    };
    for (let i = 0; i < lines.length; i++) {
        const line = String(lines[i]);
        const heading = /^(\?|\d+%) · (.+)$/.exec(line);
        const power = /^(\d+\.\d W) · (Charging|Discharging)$/.exec(line);
        const capacity = /^(\d+\.\d Wh) capacity$/.exec(line);
        const eta = /^(<1m|\d+h(?: \d+m)?|\d+m) (until full|remaining)$/.exec(line);
        if (i === 0 && heading) {
            result.title = heading[1];
            result.subtitle = heading[2];
        } else if (i === 0 && ["Battery unavailable", "No battery"].includes(line)) {
            result.subtitle = line;
        } else if (power) {
            result.details.push({
                label: "Power",
                value: power[1]
            });
        } else if (capacity) {
            result.details.push({
                label: "Capacity",
                value: capacity[1]
            });
        } else if (eta) {
            result.estimate = line;
        } else {
            result.paragraphs.push(line);
        }
    }
    return result;
}

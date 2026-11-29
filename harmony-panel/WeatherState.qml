import QtQuick
import Quickshell
import Quickshell.Io

// Weather for the Controls footer, from weather_monitor.py (GeoClue + Open-Meteo).
Scope {
    id: root
    required property string helperPath
    property bool active: true
    property bool available: false
    property real temperature: NaN
    property real high: NaN
    property real low: NaN
    property int code: -1
    property string unit: ""
    property string reason: ""
    // WMO weather interpretation codes, grouped as Open-Meteo documents them.
    readonly property string condition: code < 0 ? "" : code === 0 ? "Clear" : code <= 2 ? "Partly cloudy" : code === 3 ? "Cloudy" : code <= 48 ? "Fog" : code <= 57 ? "Drizzle" : code <= 67 ? "Rain" : code <= 77 ? "Snow" : code <= 82 ? "Showers" : code <= 86 ? "Snow showers" : "Thunderstorm"
    // Material Design Icons in the bar's Nerd Font.
    readonly property int glyph: code < 0 ? 0xf0590 : code === 0 ? 0xf0599 : code <= 2 ? 0xf0595 : code === 3 ? 0xf0590 : code <= 48 ? 0xf0591 : code <= 67 ? 0xf0597 : code <= 77 ? 0xf0598 : code <= 82 ? 0xf0597 : code <= 86 ? 0xf0598 : 0xf0593

    // Hyprland sessions have no GeoClue agent, and GeoClue answers no client without
    // one. GeoClue's demo agent approves apps that geoclue.conf already allows.
    Process {
        id: agent
        command: ["/usr/lib/geoclue-2.0/demos/agent"]
        running: root.active
        stderr: SplitParser {
            onRead: line => console.info("harmony-panel geoclue agent", line.slice(0, 200))
        }
    }
    Process {
        id: worker
        // US locales read Fahrenheit.
        command: ["python3", "-B", root.helperPath, Qt.locale().measurementSystem === Locale.ImperialUSSystem ? "fahrenheit" : "celsius"]
        running: root.active
        stdout: SplitParser {
            onRead: line => {
                try {
                    const value = JSON.parse(line);
                    if (value.version !== 1)
                        throw new Error("version");
                    root.available = value.available === true;
                    root.reason = value.reason || "";
                    if (root.available) {
                        root.temperature = value.temperature;
                        root.high = value.high;
                        root.low = value.low;
                        root.code = value.code;
                        root.unit = value.unit;
                    }
                } catch (error) {
                    root.available = false;
                    root.reason = "invalid_response";
                }
                if (!root.available)
                    console.info("harmony-panel: weather unavailable reason=" + root.reason);
            }
        }
        stderr: SplitParser {
            onRead: line => console.warn("harmony-panel weather", line.slice(0, 256))
        }
    }
    Timer {
        // Restart a crashed helper after a minute.
        interval: 60000
        running: root.active && !worker.running
        onTriggered: worker.running = true
    }
}

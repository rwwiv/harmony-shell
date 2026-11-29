import QtQuick
import Quickshell
import Quickshell.Io

// CPU, memory, CPU temperature and root disk use. Sampled only while `active`
// (the Controls menu is open), every `interval` ms.
Scope {
    id: root
    property bool active: false
    property int interval: 2000
    property real cpu: NaN
    property real memory: NaN
    property real temperature: NaN
    property real temperatureHigh: NaN
    property real disk: NaN
    property real uptimeSeconds: NaN
    property string uptimePath: "/proc/uptime"
    property var lastCpu: null
    property string temperaturePath: ""

    function refreshUptime() {
        uptime.reload();
    }
    FileView {
        id: uptime
        path: root.uptimePath
        preload: false
        printErrors: false
        watchChanges: false
        onLoaded: {
            const value = parseFloat(text());
            root.uptimeSeconds = Number.isFinite(value) && value >= 0 ? value : NaN;
            if (!Number.isFinite(root.uptimeSeconds))
                console.warn("harmony-panel: operation=system_uptime path=" + root.uptimePath + " reason=invalid_readback");
        }
        onLoadFailed: error => {
            root.uptimeSeconds = NaN;
            console.warn("harmony-panel: operation=system_uptime path=" + root.uptimePath + " reason=load_failed error=" + error);
        }
    }

    function sample() {
        stat.reload();
        meminfo.reload();
        if (!temperatureReader.running)
            temperatureReader.running = true;
        if (!df.running)
            df.running = true;
    }
    onActiveChanged: if (active)
        sample()

    Timer {
        interval: root.interval
        repeat: true
        running: root.active
        onTriggered: root.sample()
    }
    FileView {
        id: stat
        path: "/proc/stat"
        printErrors: false
        watchChanges: false
        onLoaded: {
            const fields = text().split("\n")[0].trim().split(/\s+/).slice(1).map(Number);
            const idle = fields[3] + (fields[4] || 0);
            const total = fields.reduce((a, b) => a + b, 0);
            if (root.lastCpu && total > root.lastCpu.total)
                root.cpu = 1 - (idle - root.lastCpu.idle) / (total - root.lastCpu.total);
            root.lastCpu = {
                idle: idle,
                total: total
            };
        }
    }
    FileView {
        id: meminfo
        path: "/proc/meminfo"
        printErrors: false
        watchChanges: false
        onLoaded: {
            const value = key => Number((new RegExp("^" + key + ":\\s+(\\d+)", "m").exec(text()) || [0, NaN])[1]);
            root.memory = 1 - value("MemAvailable") / value("MemTotal");
        }
    }
    function applyTemperature(sample) {
        const fields = sample.trim().split("|");
        const degrees = value => value && /^-?\d+$/.test(value.trim()) ? Number(value) / 1000 : NaN;
        temperaturePath = fields.length === 3 ? fields[0] : "";
        temperature = temperaturePath ? degrees(fields[1]) : NaN;
        const high = temperaturePath ? degrees(fields[2]) : NaN;
        temperatureHigh = Number.isFinite(high) && high > 30 ? high : NaN;
    }
    Process {
        id: temperatureReader
        // Preserve the selected temp1 channel, pairing only its max (HIGH), never crit.
        // Rediscover each sample: hwmon numbering and available sensors can change.
        command: ["sh", "-c", "for d in /sys/class/hwmon/hwmon*; do case $(cat \"$d/name\" 2>/dev/null) in coretemp|k10temp) printf '%s|%s|%s\\n' \"$d/temp1_input\" \"$(cat \"$d/temp1_input\" 2>/dev/null)\" \"$(cat \"$d/temp1_max\" 2>/dev/null)\"; exit;; esac; done"]
        stdout: StdioCollector {
            onStreamFinished: root.applyTemperature(text)
        }
    }
    Process {
        id: df
        command: ["df", "-P", "/"]
        stdout: SplitParser {
            onRead: line => {
                const match = /\s(\d+)%\s+\/$/.exec(line);
                if (match)
                    root.disk = Number(match[1]) / 100;
            }
        }
    }
}

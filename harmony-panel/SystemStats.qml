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
        if (!df.running) {
            df.current = true;
            df.running = true;
        }
    }
    onActiveChanged: {
        lastCpu = null;
        cpu = NaN;
        memory = NaN;
        disk = NaN;
        df.current = false;
        if (active)
            sample();
    }

    function readCpu(line) {
        const previous = lastCpu;
        lastCpu = cpuCounters(line);
        if (!previous || !lastCpu) {
            cpu = NaN;
            return;
        }
        const elapsed = lastCpu.total - previous.total;
        const resting = lastCpu.idle - previous.idle;
        cpu = elapsed > 0 && resting >= 0 && resting <= elapsed ? 1 - resting / elapsed : NaN;
    }
    function cpuCounters(line) {
        if (!active || !/^cpu(?:\s+\d+){4,10}$/.test(line))
            return null;
        // Guest counters are already included in user and nice.
        const fields = line.split(/\s+/).slice(1, 9).map(Number);
        const idle = fields[3] + (fields[4] || 0);
        const total = fields.reduce((a, b) => a + b, 0);
        return Number.isSafeInteger(total) && total > 0 ? {idle: idle, total: total} : null;
    }

    Timer {
        interval: root.interval
        repeat: true
        running: root.active
        onTriggered: root.sample()
    }
    FileView {
        id: stat
        path: "/proc/stat"
        preload: false
        printErrors: false
        watchChanges: false
        onLoaded: root.readCpu(text().split("\n", 1)[0].trim())
        onLoadFailed: root.readCpu("")
    }
    function memoryUsage(data) {
        const value = key => Number((new RegExp("^" + key + ":[ \\t]+(\\d+)[ \\t]+kB[ \\t]*$", "m").exec(data) || [0, NaN])[1]);
        const total = value("MemTotal");
        const available = value("MemAvailable");
        return Number.isSafeInteger(total) && total > 0 && available <= total ? 1 - available / total : NaN;
    }
    FileView {
        id: meminfo
        path: "/proc/meminfo"
        preload: false
        printErrors: false
        watchChanges: false
        onLoaded: root.memory = root.active ? root.memoryUsage(text()) : NaN
        onLoadFailed: root.memory = NaN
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
    function diskUsage(output) {
        const rows = output.trim().split("\n");
        const match = rows.length === 2 && /^\S.*\s+\d+\s+\d+\s+-?\d+\s+(\d+)%\s+\/$/.exec(rows[1]);
        return match && Number(match[1]) <= 100 ? Number(match[1]) / 100 : NaN;
    }
    Process {
        id: df
        property bool current: false
        command: ["timeout", "--kill-after=0.5s", "1s", "df", "-P", "/"]
        stdout: StdioCollector {
            id: usage
        }
        onRunningChanged: if (!running)
            Qt.callLater(checkStopped)
        function checkStopped() {
            if (!running && current) {
                current = false;
                root.disk = NaN;
                console.warn("harmony-panel: df failed to start");
            }
        }
        // qmllint disable signal-handler-parameters
        onExited: (exitCode, exitStatus) => {
            if (!current)
                return;
            current = false;
            root.disk = exitCode === 0 && exitStatus === 0 ? root.diskUsage(usage.text) : NaN;
            if (!Number.isFinite(root.disk))
                console.warn("harmony-panel: invalid df result", exitCode, exitStatus);
        }
        // qmllint enable signal-handler-parameters
    }
}

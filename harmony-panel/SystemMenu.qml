pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "components"
import "components/PanelStyle.js" as Style

// Read-only body of Controls' System disclosure. Controls owns stats sampling.
Controls.Control {
    id: root
    property bool animationsEnabled: true
    property Item popupHost: null
    property var stats: null
    property bool active: false
    property real uptimeSeconds: stats && Number.isFinite(stats.uptimeSeconds) ? stats.uptimeSeconds : NaN
    signal uptimeRequested
    // Display range only: warning thresholds remain independent of normalization.
    readonly property bool temperatureHighAvailable: stats !== null && Number.isFinite(stats.temperatureHigh) && stats.temperatureHigh > 30
    readonly property real temperatureDisplayMaximum: temperatureHighAvailable ? stats.temperatureHigh : 85
    readonly property string temperatureScaleDescription: "Display scale: 30–" + temperatureDisplayMaximum + "°C (" + (temperatureHighAvailable ? "sensor HIGH" : "fallback; sensor HIGH unavailable") + "), not a safety limit"
    readonly property var readings: [
        {
            key: "cpu",
            label: "CPU",
            value: percent(stats ? stats.cpu : NaN),
            fraction: stats ? stats.cpu : NaN,
            warning: warning(stats ? stats.cpu : NaN, 0.85, 0.95)
        },
        {
            key: "memory",
            label: "Memory",
            value: percent(stats ? stats.memory : NaN),
            fraction: stats ? stats.memory : NaN,
            warning: warning(stats ? stats.memory : NaN, 0.85, 0.95)
        },
        {
            key: "temperature",
            label: "Temp",
            value: Number.isFinite(stats ? stats.temperature : NaN) ? Math.round(stats.temperature) + "°C" : "—",
            fraction: stats ? (stats.temperature - 30) / (temperatureDisplayMaximum - 30) : NaN,
            warning: warning(stats ? stats.temperature : NaN, 85, 95)
        },
        {
            key: "disk",
            label: "Disk",
            value: percent(stats ? stats.disk : NaN),
            fraction: stats ? stats.disk : NaN,
            warning: warning(stats ? stats.disk : NaN, 0.85, 0.95)
        }
    ]
    implicitWidth: 248
    implicitHeight: contents.implicitHeight
    padding: 0

    function known(value) {
        return Number.isFinite(value) && value >= 0;
    }
    function percent(value) {
        return known(value) ? Math.round(value * 100) + "%" : "—";
    }
    function warning(value, warm, hot) {
        return !known(value) ? 0 : value > hot ? 2 : value > warm ? 1 : 0;
    }
    function uptimeText(seconds) {
        if (!known(seconds))
            return "";
        const minutes = Math.floor(seconds / 60);
        const days = Math.floor(minutes / 1440);
        const hours = Math.floor(minutes % 1440 / 60);
        return "up " + (days ? days + "d " : "") + (days || hours ? hours + "h " : "") + minutes % 60 + "m";
    }
    onActiveChanged: if (active)
        uptimeRequested()
    Timer {
        objectName: "systemUptimeTimer"
        interval: 60000
        repeat: true
        running: root.active
        onTriggered: root.uptimeRequested()
    }

    contentItem: Column {
        id: contents
        spacing: Style.popupGroupSpacing
        Column {
            width: parent.width
            spacing: Style.spaceRelated
            Repeater {
                model: root.readings.length
                delegate: Column {
                    id: meter
                    required property int index
                    readonly property var modelData: root.readings[index]
                    objectName: "systemMeter_" + modelData.key
                    readonly property color meterColor: modelData.warning === 2 ? (PopupStyle.light ? "#A8334C" : "#DE6E7C") : modelData.warning === 1 ? (PopupStyle.light ? "#944927" : "#D68C67") : PopupStyle.foreground
                    width: parent.width
                    spacing: Style.spaceAttached
                    PropertyRow {
                        id: reading
                        width: parent.width
                        horizontalPadding: 0
                        stacked: false
                        label: meter.modelData.label
                        value: meter.modelData.value
                        valueItem.color: meter.meterColor
                        hoverEnabled: meter.modelData.key === "temperature"
                        Accessible.description: meter.modelData.key === "temperature" ? root.temperatureScaleDescription : ""
                    }
                    Rectangle {
                        objectName: "systemMeterTrack"
                        width: parent.width
                        // Passive meters keep their thickness independently of sliders.
                        height: 4
                        color: PopupStyle.controlTrackColor(false, false, false)
                        Rectangle {
                            objectName: "systemMeterFill"
                            visible: meter.modelData.key === "temperature" ? Number.isFinite(meter.modelData.fraction) : root.known(meter.modelData.fraction)
                            width: visible ? parent.width * Math.max(0, Math.min(1, meter.modelData.fraction)) : 0
                            height: parent.height
                            color: meter.meterColor
                        }
                    }
                    PopupTooltip {
                        target: reading
                        host: root.popupHost ?? reading.Controls.Overlay.overlay
                        text: meter.modelData.key === "temperature" ? root.temperatureScaleDescription : ""
                        suppressed: !root.active
                        animationsEnabled: root.animationsEnabled
                    }
                }
            }
        }
        Text {
            objectName: "systemUptime"
            width: parent.width
            visible: text.length > 0
            text: root.uptimeText(root.uptimeSeconds)
            font.pixelSize: Style.secondarySize
            color: PopupStyle.secondary
            horizontalAlignment: Text.AlignHCenter
        }
    }
}

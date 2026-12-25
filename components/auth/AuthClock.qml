import QtQuick
import "../PanelStyle.js" as Tokens

Text {
    id: root

    property bool live: false
    property date now: minuteTick.sample

    // Center on the same 34px top band as the panel.
    height: 34
    text: isNaN(now.getTime()) ? "" : Qt.formatTime(now, "hh:mm AP")
    textFormat: Text.PlainText
    font.family: Tokens.monospaceFontFamily
    font.pixelSize: 16
    font.bold: true
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter

    Timer {
        id: minuteTick
        property date sample: new Date()
        // Align to wall-clock minutes, not to when the greeter loaded.
        interval: 60000 - sample.getTime() % 60000
        repeat: true
        running: root.live
        onTriggered: sample = new Date()
    }
}

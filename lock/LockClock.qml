import QtQuick

Text {
    id: root

    required property date now

    // Center on the same 34px top band as the panel.
    height: 34
    text: isNaN(now.getTime()) ? "" : Qt.formatTime(now, "hh:mm AP")
    textFormat: Text.PlainText
    font.family: "Dank Mono"
    font.pixelSize: 16
    font.bold: true
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
}

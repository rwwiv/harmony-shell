pragma ComponentBehavior: Bound
import QtQuick
import "components" as Shared

ModuleButton {
    id: root
    // Injected shared SystemClock date; this view owns no clock or timer.
    property date now: new Date(NaN)
    property var calendarState: null
    property var adwaita: null
    property var accountsRunner: null
    property bool compactPadding: false
    leadingTrim: compactPadding ? 6 : 0
    trailingTrim: leadingTrim
    signal closePopupRequested
    readonly property bool available: !isNaN(now.getTime())
    readonly property string timeText: available ? Qt.formatTime(now, "hh:mm AP") : "--:--"
    hint: available ? now.toLocaleDateString(Qt.locale(), Locale.LongFormat) : "Clock unavailable"
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: timeText + ", Calendar"
    Accessible.description: hint
    Accessible.onPressAction: popupRequested()
    Keys.onSpacePressed: popupRequested()
    Keys.onReturnPressed: popupRequested()
    border.width: 0
    Rectangle {
        anchors.fill: parent
        anchors.leftMargin: root.pointerLeftInset
        visible: root.activeFocus
        color: "transparent"
        border.color: root.foregroundColor
    }
    contentComponent: Text {
        id: timeLabel
        readonly property rect layoutBounds: Qt.rect(0, 0, width, height)
        // Even bounds preserve the panel's pixel-aligned horizontal center.
        width: Math.ceil(metrics.width / 2) * 2
        height: Math.ceil(metrics.height)
        text: root.timeText
        font.family: Shared.PopupStyle.monospaceFontFamily
        font.pixelSize: 16
        font.bold: true
        color: root.foregroundColor
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        TextMetrics {
            id: metrics
            font: timeLabel.font
            text: "00:00 AM"
        }
    }
    menuComponent: CalendarMenu {
        adwaita: root.adwaita
        animationsEnabled: root.animationsEnabled
        now: root.now
        calendarState: root.calendarState
        accountsRunner: root.accountsRunner
        onClosePopupRequested: root.closePopupRequested()
    }
}

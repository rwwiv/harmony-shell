import QtQuick

// QML mapping of libadwaita 1.10's default blue style (src/stylesheet).
// These are paint roles, not interaction geometry or a GTK runtime dependency.
QtObject {
    property bool light: false
    readonly property color surface: light ? "#ffffff" : "#36363a"
    // A menu on top of another popup needs a visible edge even without shadows.
    readonly property color menuSurface: light ? "#f0f0f3" : "#222226"
    readonly property color menuOutline: light ? "#bfbfc5" : "#616167"
    readonly property color menuShadow: light ? "#33000000" : "#55000000"
    readonly property color dialog: light ? "#fafafb" : "#36363a"
    readonly property color group: light ? "#ffffff" : Qt.rgba(1, 1, 1, 0.08)
    readonly property color foreground: light ? "#cc000006" : "#ffffff"
    readonly property color secondary: ink(0.55)
    readonly property color disabled: ink(0.5)
    readonly property color separator: light ? "#12000006" : "#40000006"
    readonly property color outline: "#0d000000"
    readonly property color shadow: "#17000000"
    readonly property color button: ink(0.10)
    readonly property color buttonHover: ink(0.15)
    readonly property color buttonPressed: ink(0.25)
    readonly property color hover: ink(0.10)
    readonly property color pressed: ink(0.19)
    readonly property color rowHover: ink(light ? 0.03 : 0.04)
    readonly property color rowPressed: ink(0.08)
    readonly property color track: ink(0.15)
    readonly property color trackHover: ink(0.20)
    readonly property color trackPressed: ink(0.25)
    readonly property color thumb: light ? "#ffffff" : "#d2d2d2"
    readonly property color accent: "#3584e4"
    readonly property color focus: light ? "#80256abe" : "#8095cdfd"
    readonly property color error: light ? "#a51d2d" : "#ff9498"
    readonly property color destructive: light ? "#e01b24" : "#c01c28"
    readonly property int frameRadius: 15
    readonly property int groupRadius: 12
    readonly property int controlRadius: 9
    readonly property int switchWidth: 46
    readonly property int switchHeight: 26
    readonly property int switchInset: 3
    readonly property int sliderThumb: 20

    function ink(opacity) {
        return Qt.rgba(foreground.r, foreground.g, foreground.b, foreground.a * opacity);
    }
}

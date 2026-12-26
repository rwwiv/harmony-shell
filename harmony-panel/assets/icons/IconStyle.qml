pragma Singleton
import QtQuick

QtObject {
    readonly property bool heavy: false
    // Trial: Tailscale's 3x3 dot grid instead of the shield. False restores the shield.
    property bool tailscaleDots: true
    // Tailscale's own systray uses #666 on black (40%); GNOME's extension 30%.
    property real inactiveOpacity: 0.35

    function dim(c) {
        return Qt.rgba(c.r, c.g, c.b, c.a * inactiveOpacity);
    }
}

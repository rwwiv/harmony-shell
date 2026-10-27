pragma ComponentBehavior: Bound

import QtQuick
import "assets/icons" as Icons
import QtQuick.Shapes
import "Bluetooth.js" as BluetoothView

Item {
    id: root
    property var bluetoothState: BluetoothView.view(null)
    property string iconProfile: "ripple"
    property color color: "#e0e0e0"
    readonly property bool custom: iconProfile === "ripple" && !!bluetoothState.available
    readonly property bool off: bluetoothState.power === "off" || bluetoothState.power === "blocked"
    implicitWidth: 20
    implicitHeight: 18
    // Native 14px rune/dots/slash plus the bounded 16px glyph union.
    readonly property rect layoutBounds: Qt.rect((width - 16) / 2, (height - 16) / 2, 16, 16)
    readonly property rect opticalBounds: Qt.rect((width - 14) / 2, (height - 16) / 2, 14, 16)
    readonly property rect headerOpticalBounds: Icons.IconStyle.heavy ? Qt.rect(1, 1, 19, 16.5) : iconProfile === "ripple" ? Qt.rect(3, 2, 14, 14) : Qt.rect(0, 0, 0, 0)

    GlyphIcon {
        verticalInkCentered: true
        anchors.centerIn: parent
        width: 16
        height: 16
        visible: !Icons.IconStyle.heavy && root.iconProfile !== "ripple"
        text: BluetoothView.glyph(root.bluetoothState)
        color: root.color
    }
    CustomIcon {
        anchors.centerIn: parent
        width: 18
        height: 18
        visible: !Icons.IconStyle.heavy && root.iconProfile === "ripple" && !root.bluetoothState.available
        kind: "unknown"
        color: root.color
    }
    Shape {
        x: Math.round((root.width - width) / 2)
        y: Math.round((root.height - height) / 2)
        width: 16
        height: 16
        visible: !Icons.IconStyle.heavy && root.custom
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: "transparent"
            strokeWidth: 0
            fillColor: root.color
            fillRule: ShapePath.OddEvenFill
            PathSvg {
                // Native 14px rune: aligned 1.5px spine, transparent counters.
                // Off geometry is the same rune/counters clipped offline to
                // y-x <= -2.5 and y-x >= 2.5. The 1.5px slash at y=x has
                // ~1px real transparent clearance on each side, no painted mask.
                // Open counters join the outline to avoid coincident fill edges.
                // Include the round-capped slash in the same fill so startup
                // never depends on a separate transparent-to-visible stroke.
                // Capsule radius 0.75, normal offset 0.75 / sqrt(2).
                path: root.off ? "M 7,1 L 12.5,5 L 9.642857,7.142857 L 8.785714,6.285714 L 10.5,5 L 8.5,3.5 L 8.5,6 L 7,4.5 Z M 10.184211,12.684211 L 7,15 L 7,9.5 L 4,12 L 3,11 L 5.961538,8.461538 L 8.5,11 L 8.5,12.5 L 9.357143,11.857143 Z M 3.530330086,2.469669914 L 13.530330086,12.469669914 A 0.75,0.75 0 0 1 12.469669914,13.530330086 L 2.469669914,3.530330086 A 0.75,0.75 0 0 1 3.530330086,2.469669914 Z" : "M 7,1 L 12.5,5 L 8.5,8 L 12.5,11 L 7,15 L 7,9.5 L 4,12 L 3,11 L 6.5,8 L 3,5 L 4,4 L 7,6.5 Z M 8.5,3.5 L 8.5,6.5 L 10.5,5 Z M 8.5,9.5 L 8.5,12.5 L 10.5,11 Z"
            }
        }
        ShapePath {
            strokeColor: "transparent"
            strokeWidth: 0
            fillColor: root.bluetoothState.connected ? root.color : "transparent"
            PathSvg {
                path: "M 1,7 H 2.5 V 9 H 1 Z M 13.5,7 H 15 V 9 H 13.5 Z"
            }
        }
    }
    HeavyIcon {
        anchors.centerIn: parent
        visible: Icons.IconStyle.heavy
        kind: !root.bluetoothState.available ? "unknown" : root.off ? "bluetooth-off" : root.bluetoothState.connected ? "bluetooth-connected" : "bluetooth-on"
        color: root.color
    }
}

pragma ComponentBehavior: Bound
import QtQuick
import "assets/icons" as Icons
import QtQuick.Shapes
import "components/PanelStyle.js" as Style

Item {
    id: root
    property color color: "#e0e0e0"
    property bool active: false
    property int renderType: Text.NativeRendering
    property string harmonySymbol: Icons.IconStyle.heavy ? "dela" : "mochiy"
    // Keep the staggered four-tile design available while comparing silhouettes.
    property string design: "harmony"
    // Retain the original maximum envelope; only paint size follows the bar token.
    readonly property rect layoutBounds: Qt.rect(0, 0, design === "harmony" ? 23 : 18, 18)
    readonly property rect opticalBounds: design === "harmony" ? layoutBounds : Qt.rect(1, 0, 16, 18)
    implicitWidth: layoutBounds.width
    implicitHeight: 18
    // Right edge of the painted symbol, in this item's coordinates.
    readonly property real inkRight: design === "harmony" ? symbolIcon.x + symbolIcon.inkBounds.x + symbolIcon.inkBounds.width : opticalBounds.x + opticalBounds.width
    Accessible.ignored: true

    Item {
        anchors.centerIn: parent
        width: 18
        height: 18
        visible: root.design === "tiles"
        // Staggered tile heights suggest a panel of controls rather than an app grid.
        Rectangle {
            x: 2
            y: 3
            width: 6
            height: 4
            color: root.color
        }
        Rectangle {
            x: 10
            y: 3
            width: 6
            height: 7
            color: root.color
        }
        Rectangle {
            x: 2
            y: 9
            width: 6
            height: 6
            color: root.color
        }
        Rectangle {
            x: 10
            y: 12
            width: 6
            height: 3
            color: root.color
        }
    }
    Item {
        anchors.centerIn: parent
        width: 18
        height: 18
        visible: root.design === "shapes"
        Rectangle {
            x: 2.5
            y: 3
            width: 5
            height: 5
            color: root.color
        }
        Rectangle {
            x: 10.5
            y: 3
            width: 5
            height: 5
            radius: 2.5
            color: root.color
            antialiasing: true
        }
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: 0
                strokeColor: "transparent"
                fillColor: root.color
                PathSvg {
                    path: "M 5,10 L 8,15 H 2 Z M 13,10 L 15.5,12.5 L 13,15 L 10.5,12.5 Z"
                }
            }
        }
    }
    HarmonySymbolIcon {
        id: symbolIcon
        anchors.centerIn: parent
        width: parent.width
        height: Style.barHarmonyInkHeight
        visible: root.design === "harmony"
        symbol: root.harmonySymbol
        color: root.color
    }
}

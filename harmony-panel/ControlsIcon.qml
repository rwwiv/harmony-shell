pragma ComponentBehavior: Bound
import QtQuick
import "assets/icons" as Icons
import "components/PanelStyle.js" as Style

Item {
    id: root
    property color color: "#e0e0e0"
    property bool active: false
    property int renderType: Text.NativeRendering
    property string harmonySymbol: Icons.IconStyle.heavy ? "dela" : "mochiy"
    // Retain the original maximum envelope; only paint size follows the bar token.
    readonly property rect layoutBounds: Qt.rect(0, 0, 23, 18)
    readonly property rect opticalBounds: layoutBounds
    implicitWidth: layoutBounds.width
    implicitHeight: 18
    // Right edge of the painted symbol, in this item's coordinates.
    readonly property real inkRight: symbolIcon.x + symbolIcon.inkBounds.x + symbolIcon.inkBounds.width
    Accessible.ignored: true

    HarmonySymbolIcon {
        id: symbolIcon
        anchors.centerIn: parent
        width: parent.width
        height: Style.barHarmonyInkHeight
        symbol: root.harmonySymbol
        color: root.color
    }
}

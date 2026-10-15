pragma ComponentBehavior: Bound
import QtQuick
import "components"
import "components/PanelStyle.js" as Style
import "Tray.js" as Tray

Item {
    id: root
    property var trayItem: null
    property PopupTooltip tooltip: null
    property string backing: "tile"
    property bool animationsEnabled: true
    property bool menuOpen: false
    property bool keyboardMode: false
    property real hitLeft: 0
    property real hitRight: 0
    property real hitTop: 0
    property real hitBottom: 0
    property string failure: ""
    readonly property bool hovered: pointer.containsMouse
    readonly property bool pressed: pointer.pressed
    readonly property bool visualFocus: activeFocus && keyboardMode
    readonly property TrayTile tile: backing === "tile" ? paint.item as TrayTile : null
    readonly property TrayStation station: backing === "well" ? paint.item as TrayStation : null
    readonly property alias art: art
    readonly property alias dot: dot
    signal activateRequested(bool keyboard)
    signal menuRequested(bool keyboard)
    signal pointerPressed
    signal keyUsed
    implicitWidth: Style.trayCellPitch
    implicitHeight: Style.trayCellPitch
    enabled: trayItem !== null
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: Tray.tooltip(trayItem)
    Accessible.description: Tray.accessibleDescription(trayItem, failure)
    Accessible.onPressAction: activateRequested(true)
    onTrayItemChanged: failure = ""
    onHoveredChanged: clearDepartedFailure()
    onActiveFocusChanged: clearDepartedFailure()
    onVisualFocusChanged: clearDepartedFailure()
    function clearDepartedFailure() {
        if (!hovered && !visualFocus)
            failure = "";
    }
    Loader {
        id: paint
        objectName: "trayCellBacking"
        sourceComponent: root.backing === "well" ? stationPaint : tilePaint
    }
    Component {
        id: tilePaint
        TrayTile {
            objectName: "trayCellTile"
            x: Style.trayTileMargin
            y: Style.trayTileMargin
            width: Style.trayTileSize
            height: Style.trayTileSize
            visible: root.trayItem !== null
            hovered: root.hovered
            pressed: root.pressed
            menuOpen: root.menuOpen
            visualFocus: root.visualFocus
            animationsEnabled: root.animationsEnabled
        }
    }
    Component {
        id: stationPaint
        TrayStation {
            objectName: "trayCellStation"
            width: root.width
            height: root.height
            visible: root.trayItem !== null
            hovered: root.hovered
            pressed: root.pressed
            menuOpen: root.menuOpen
            visualFocus: root.visualFocus
            missingArt: art.fallback
            animationsEnabled: root.animationsEnabled
        }
    }
    TrayItemIcon {
        id: art
        objectName: "trayCellArt"
        anchors.centerIn: parent
        width: Style.trayArtSize
        height: Style.trayArtSize
        source: root.trayItem?.icon || ""
    }
    Rectangle {
        id: halo
        objectName: "trayCellAttentionHalo"
        x: dot.x - 0.6
        y: dot.y - 0.6
        width: dot.width + 1.2
        height: width
        radius: width / 2
        color: PopupStyle.osdSolid
        visible: dot.visible
    }
    Rectangle {
        id: dot
        objectName: "trayCellAttention"
        x: root.width / 2 + Style.trayArtSize / 2 + Style.trayDotOffset - width / 2
        y: root.height / 2 - Style.trayArtSize / 2 - Style.trayDotOffset - height / 2
        width: 5
        height: width
        radius: width / 2
        color: PopupStyle.attention
        visible: root.trayItem !== null && Tray.status(root.trayItem) === "Needs attention"
    }
    MouseArea {
        id: pointer
        objectName: "trayCellPointer"
        x: -root.hitLeft
        y: -root.hitTop
        width: root.width + root.hitLeft + root.hitRight
        height: root.height + root.hitTop + root.hitBottom
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: {
            root.failure = "";
            root.pointerPressed();
            root.forceActiveFocus(Qt.MouseFocusReason);
        }
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                root.menuRequested(false);
            else
                root.activateRequested(false);
        }
    }
    Keys.priority: Keys.BeforeItem
    Keys.onPressed: event => {
        root.keyUsed();
        if (event.isAutoRepeat && [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space, Qt.Key_Menu, Qt.Key_F10].includes(event.key)) {
            event.accepted = true;
            return;
        }
        if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) {
            failure = "";
            root.activateRequested(true);
            event.accepted = true;
        } else if (event.key === Qt.Key_Menu || event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier)) {
            failure = "";
            root.menuRequested(true);
            event.accepted = true;
        }
    }
}

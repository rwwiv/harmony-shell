pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "components" as Shared

// Item-only popup, clamped inside the launcher's native input mask.
Controls.Popup {
    id: root
    required property Item host
    required property PickerStyle style
    property var row: null
    property point origin: Qt.point(0, 0)
    property real anchorHeight: 0
    property int selectedIndex: 0
    property bool keyboardSelection: false
    property bool animationsEnabled: true
    readonly property var variants: row ? row.variants : []
    readonly property int columns: Math.max(1, Math.min(6, variants.length, Math.floor((host.width - padding * 2 - 16) / 48)))
    signal chosen(string base, string value)

    function showVariants(value, anchor, preferred, keyboard) {
        keyboardSelection = keyboard;
        row = value;
        origin = anchor.mapToItem(host, 0, 0);
        anchorHeight = anchor.height;
        selectedIndex = Math.max(0, variants.findIndex(variant => variant.value === preferred));
        open();
        grid.forceActiveFocus(Qt.PopupFocusReason);
    }

    function choose(index) {
        if (index < 0 || index >= variants.length)
            return;
        const base = row.value;
        const value = variants[index].value;
        close();
        chosen(base, value);
    }

    parent: host
    popupType: Controls.Popup.Item
    focus: true
    modal: true
    dim: false
    padding: 8
    width: columns * 48 + padding * 2
    height: Math.min(host.height - 16, Math.ceil(variants.length / columns) * 48 + padding * 2)
    x: Math.max(8, Math.min(origin.x, host.width - width - 8))
    y: Math.max(8, Math.min(origin.y + anchorHeight + 4 + height <= host.height - 8 ? origin.y + anchorHeight + 4 : origin.y - height - 4, host.height - height - 8))
    closePolicy: Controls.Popup.CloseOnEscape | Controls.Popup.CloseOnPressOutside
    background: Rectangle {
        radius: root.style.outerRadius
        color: root.style.base
        border.width: 1
        border.color: root.style.edge
    }
    contentItem: GridView {
        id: grid
        objectName: "emojiVariantGrid"
        clip: true
        model: root.variants
        cellWidth: 48
        cellHeight: 48
        currentIndex: root.selectedIndex
        boundsBehavior: Flickable.StopAtBounds
        Accessible.role: Accessible.List
        Accessible.name: "Skin tone variants"
        onCurrentIndexChanged: positionViewAtIndex(currentIndex, GridView.Contain)
        Keys.onPressed: event => {
            root.keyboardSelection = true;
            let delta = 0;
            if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab)
                delta = event.modifiers & Qt.ShiftModifier ? -1 : 1;
            else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab)
                delta = -1;
            else if (event.key === Qt.Key_Down)
                delta = root.columns;
            else if (event.key === Qt.Key_Up)
                delta = -root.columns;
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.choose(root.selectedIndex);
                event.accepted = true;
                return;
            } else {
                event.accepted = false;
                return;
            }
            let next = root.selectedIndex + delta;
            if (event.key === Qt.Key_Up || event.key === Qt.Key_Down) {
                const column = root.selectedIndex % root.columns;
                if (next >= root.variants.length)
                    next = column;
                else if (next < 0)
                    next = column + Math.floor((root.variants.length - 1 - column) / root.columns) * root.columns;
            }
            root.selectedIndex = (next % root.variants.length + root.variants.length) % root.variants.length;
            event.accepted = true;
        }
        delegate: Item {
            id: cell
            required property var modelData
            required property int index
            width: 48
            height: 48
            Accessible.role: Accessible.ListItem
            Accessible.name: modelData.text
            Accessible.selectable: true
            Accessible.selected: index === root.selectedIndex
            Accessible.onPressAction: root.choose(index)
            Shared.PointerMotion {
                id: motion
                animationsEnabled: root.animationsEnabled
                visualFocus: root.keyboardSelection
                hovered: cell.index === root.selectedIndex
                pressed: mouse.pressed
            }
            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                radius: 4
                color: motion.mix("transparent", root.style.selection, root.style.pressedSelection)
            }
            Text {
                anchors.centerIn: parent
                text: cell.modelData.value
                font.family: root.style.emojiFontFamily
                font.pixelSize: root.style.emojiSize
                color: root.style.foreground
                Accessible.ignored: true
            }
            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                onPositionChanged: {
                    root.keyboardSelection = false;
                    root.selectedIndex = cell.index;
                }
                onClicked: root.choose(cell.index)
            }
        }
    }
}

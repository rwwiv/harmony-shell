pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic as Controls

AuthButton {
    id: root
    property real value: 54
    property real offsetValue: 0
    property bool returnKeyboardFocus: false
    readonly property bool opened: menu.visible
    property bool menuWasVisibleOnPress: false
    signal moved(real value)
    signal offsetMoved(real value)
    implicitWidth: style.px(56)
    text: Math.round(value) + "px"
    Accessible.name: "Icon and form gap " + Math.round(value) + " pixels, center offset " + Math.round(offsetValue) + " pixels"
    Controls.ToolTip.visible: hovered && visible
    Controls.ToolTip.text: "Adjust icon / form spacing and overall position"
    Controls.ToolTip.delay: root.style.tooltipDelay
    onPressed: menuWasVisibleOnPress = menu.visible
    onCanceled: menuWasVisibleOnPress = false
    onClicked: {
        returnKeyboardFocus = visualFocus;
        if (menuWasVisibleOnPress || menu.visible)
            closeMenu();
        else
            menu.open();
        menuWasVisibleOnPress = false;
    }
    function closeMenu() {
        menu.close();
    }
    Connections {
        target: root.Window.window
        function onWidthChanged() {
            root.closeMenu();
        }
        function onHeightChanged() {
            root.closeMenu();
        }
    }
    Controls.Popup {
        id: menu
        parent: root
        readonly property Item host: Controls.Overlay.overlay
        property point trigger: Qt.point(0, 0)
        x: Math.max(root.style.spaceRelated, Math.min(trigger.x + root.width - width, (host ? host.width : width) - width - root.style.spaceRelated)) - trigger.x
        y: trigger.y >= height + root.style.spaceRelated ? -height - root.style.spaceRelated : root.height + root.style.spaceRelated
        width: Math.min(root.style.px(280), host ? host.width - root.style.px(16) : root.style.px(280))
        padding: root.style.px(12)
        focus: true
        modal: false
        dim: false
        closePolicy: Controls.Popup.CloseOnEscape | Controls.Popup.CloseOnPressOutsideParent
        onAboutToShow: trigger = root.mapToItem(host, 0, 0)
        onOpened: slider.forceActiveFocus(root.returnKeyboardFocus ? Qt.TabFocusReason : Qt.OtherFocusReason)
        onClosed: root.forceActiveFocus(root.returnKeyboardFocus ? Qt.TabFocusReason : Qt.OtherFocusReason)
        background: Rectangle {
            color: root.style.surface
            radius: root.style.corner + root.style.spaceAttached
            border.width: root.style.px(1)
            border.color: root.style.edge
        }
        contentItem: ColumnLayout {
            spacing: root.style.spaceRelated
            Text {
                Layout.fillWidth: true
                text: "Icon / form gap · " + root.text
                textFormat: Text.PlainText
                font.pixelSize: root.style.contentSize
                color: root.style.foreground
            }
            PreviewSlider {
                id: slider
                style: root.style
                from: 16
                to: 160
                stepSize: 1
                value: root.value
                Accessible.name: "Icon to password and loading spacing"
                onMoved: root.moved(value)
                onDismissRequested: {
                    root.returnKeyboardFocus = true;
                    menu.close();
                }
            }
            Text {
                Layout.fillWidth: true
                text: "Center offset · " + Math.round(root.offsetValue) + "px"
                textFormat: Text.PlainText
                font.pixelSize: root.style.contentSize
                color: root.style.foreground
            }
            PreviewSlider {
                style: root.style
                from: -160
                to: 160
                stepSize: 1
                value: root.offsetValue
                Accessible.name: "Overall vertical center offset in pixels"
                onMoved: root.offsetMoved(value)
                onDismissRequested: {
                    root.returnKeyboardFocus = true;
                    menu.close();
                }
            }
            Text {
                Layout.fillWidth: true
                text: "The main block centers automatically. Gap sets component spacing; offset nudges the whole block in pixels. Footer and empty feedback space do not affect centering."
                textFormat: Text.PlainText
                font.pixelSize: root.style.quietSize
                color: root.style.secondary
                wrapMode: Text.Wrap
            }
        }
    }
}

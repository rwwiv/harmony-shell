pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic as Controls

AuthButton {
    id: root
    property var options: []
    property string selectedValue: ""
    property string accessibleLabel: "Choose an option"
    property string displayText: ""
    property bool alignMenuLeft: false
    property real maximumWidth: style.px(240)
    implicitWidth: Math.min(maximumWidth, Math.max(style.px(32), implicitContentWidth + leftPadding + rightPadding))
    Layout.minimumWidth: style.px(32)
    Layout.maximumWidth: maximumWidth
    readonly property bool opened: menu.visible
    property bool menuWasVisibleOnPress: false
    property bool returnKeyboardFocus: false
    property bool keyboardNavigationActive: false
    signal chosen(string value)
    function selectedIndex() {
        for (let i = 0; i < options.length; ++i) {
            if (options[i].value === selectedValue)
                return i;
        }
        return -1;
    }
    function openMenu() {
        if (enabled && options.length > 0)
            menu.open();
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
    readonly property var selectedOption: options[selectedIndex()]
    text: displayText || selectedOption?.selectedLabel || selectedOption?.label || accessibleLabel
    Accessible.name: accessibleLabel + ": " + text
    Accessible.expanded: opened
    rightPadding: style.px(24)
    onPressed: menuWasVisibleOnPress = menu.visible
    onCanceled: menuWasVisibleOnPress = false
    onClicked: {
        returnKeyboardFocus = visualFocus;
        // A release may dismiss the popup before clicked is delivered. Preserve
        // the press intent rather than interpreting that click as a new open.
        if (menuWasVisibleOnPress || menu.visible)
            menu.close();
        else
            openMenu();
        menuWasVisibleOnPress = false;
    }
    AuthIcon {
        style: root.style
        implicitWidth: root.style.px(12)
        anchors.right: parent.right
        anchors.rightMargin: root.style.spaceRelated
        // Mirror the optical correction with the chevron's visual weight.
        // Keep both the alignment and correction fractional at scale.
        y: root.labelCenterY - height / 2 + root.style.px(root.opened ? -1 : 1)
        kind: root.opened ? "up" : "down"
        color: root.enabled ? root.style.secondary : root.style.disabled
    }
    Controls.Popup {
        id: menu
        parent: root
        readonly property Item host: Controls.Overlay.overlay
        property point trigger: Qt.point(0, 0)
        x: Math.max(root.style.spaceRelated, Math.min(root.alignMenuLeft ? trigger.x : trigger.x + root.width - width, (host ? host.width : width) - width - root.style.spaceRelated)) - trigger.x
        y: trigger.y >= height + root.style.spaceRelated ? -height - root.style.spaceRelated : root.height + root.style.spaceRelated
        width: Math.min(root.style.px(280), host ? host.width - root.style.px(16) : root.style.px(280))
        padding: root.style.spaceAttached
        focus: true
        modal: false
        dim: false
        // Outside presses reach another selector; this trigger keeps its toggle.
        closePolicy: Controls.Popup.CloseOnEscape | Controls.Popup.CloseOnPressOutsideParent
        onAboutToShow: trigger = root.mapToItem(host, 0, 0)
        onOpened: {
            root.keyboardNavigationActive = false;
            list.currentIndex = Math.max(0, root.selectedIndex());
            list.forceActiveFocus(Qt.PopupFocusReason);
        }
        onClosed: root.forceActiveFocus(root.returnKeyboardFocus ? Qt.TabFocusReason : Qt.OtherFocusReason)
        background: Rectangle {
            color: root.style.surface
            radius: root.style.corner + root.style.spaceAttached
            border.width: root.style.px(1)
            border.color: root.style.edge
        }
        contentItem: ListView {
            id: list
            implicitHeight: Math.min(contentHeight, root.style.px(280))
            clip: true
            model: root.options
            keyNavigationEnabled: true
            keyNavigationWraps: true
            boundsBehavior: Flickable.StopAtBounds
            function navigate(direction) {
                if (count === 0)
                    return;
                root.keyboardNavigationActive = true;
                currentIndex = (currentIndex + direction + count) % count;
                positionViewAtIndex(currentIndex, ListView.Contain);
            }
            Keys.onUpPressed: event => {
                navigate(-1);
                event.accepted = true;
            }
            Keys.onDownPressed: event => {
                navigate(1);
                event.accepted = true;
            }
            Keys.onTabPressed: event => {
                navigate(1);
                event.accepted = true;
            }
            Keys.onBacktabPressed: event => {
                navigate(-1);
                event.accepted = true;
            }
            Keys.onEscapePressed: event => {
                root.returnKeyboardFocus = true;
                menu.close();
                event.accepted = true;
            }
            Keys.onReturnPressed: event => {
                if (!event.isAutoRepeat && currentIndex >= 0 && currentIndex < root.options.length) {
                    root.returnKeyboardFocus = true;
                    root.chosen(root.options[currentIndex].value);
                    menu.close();
                }
                event.accepted = true;
            }
            Keys.onEnterPressed: event => {
                if (!event.isAutoRepeat && currentIndex >= 0 && currentIndex < root.options.length) {
                    root.returnKeyboardFocus = true;
                    root.chosen(root.options[currentIndex].value);
                    menu.close();
                }
                event.accepted = true;
            }
            delegate: ChoiceRow {
                required property var modelData
                required property int index
                style: root.style
                width: ListView.view.width
                label: modelData.label
                detail: modelData.detail || ""
                selected: modelData.value === root.selectedValue
                keyboardCurrent: root.keyboardNavigationActive && ListView.isCurrentItem && list.activeFocus
                onClicked: {
                    root.returnKeyboardFocus = false;
                    root.chosen(modelData.value);
                    menu.close();
                }
            }
        }
    }
}

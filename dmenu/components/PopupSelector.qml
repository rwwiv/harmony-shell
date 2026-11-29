pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "AudioIcons.js" as AudioIcons
import "PanelStyle.js" as Style

Controls.Control {
    id: root

    property string label: ""
    property var model: []
    property string textRole: "label"
    // Empty roles preserve index-based highlighting and admit every option.
    property string identityRole: ""
    property string optionEnabledRole: ""
    property var highlightedIdentity: null
    property int currentIndex: 0
    property string displayText: optionText(currentIndex)
    property string commit: "draft"
    property bool pending: false
    property bool refusesWhilePending: true
    property bool blocked: false
    property bool blockedPaintDelayed: true
    property string blockedReason: ""
    property bool ready: true
    property bool reading: false
    readonly property bool refusing: (pending && refusesWhilePending) || blocked || !ready || reading
    property bool inFlight: pending
    property string pendingText: ""
    property string pendingDescription: pending ? (pendingText || "Pending") : ""
    property string accessibleName: label.length ? label + ": " + displayText : displayText
    property Item popupHost: Controls.Overlay.overlay
    property bool animationsEnabled: true
    property real cornerScale: PopupStyle.cornerScale
    property string iconProfile: "ripple"
    property string iconFontFamily: AudioIcons.fontFamily(iconProfile)
    readonly property alias field: selectorField
    readonly property alias labelItem: selectorLabel
    readonly property alias valueLabel: valueLabel
    readonly property alias caretSlot: caretSlot
    readonly property alias waitingMark: waitingMark
    readonly property alias dropdown: selectorDropdown
    readonly property alias choiceList: options
    readonly property Item dropdownSurface: selectorDropdown.surface
    property bool spacePressed: false
    property bool spaceRefused: false
    property int returnReason: Qt.OtherFocusReason
    signal chosen(int index)

    function optionText(index) {
        const row = model[index];
        return typeof row === "string" ? row : row ? String(row[textRole] ?? "") : "";
    }

    function optionIdentity(index) {
        const row = model[index];
        return index >= 0 && index < model.length ? (identityRole.length ? row[identityRole] : index) : null;
    }

    function optionEnabled(index) {
        return index >= 0 && index < model.length && (!optionEnabledRole.length || model[index][optionEnabledRole] === true);
    }

    function replaceModel() {
        // A ListView reset may change currentIndex; only explicit navigation
        // arms an identity again after it disappears from the current model.
        const retained = highlightedIdentity;
        options.model = model;
        if (identityRole.length) {
            options.currentIndex = retained === null ? -1 : model.findIndex(row => row[identityRole] === retained);
            if (options.currentIndex < 0)
                highlightedIdentity = null;
        }
        if (!model.length)
            selectorDropdown.close();
    }

    function chooseHighlighted(reason) {
        const index = identityRole.length ? (highlightedIdentity === null ? -1 : model.findIndex(row => row[identityRole] === highlightedIdentity)) : options.currentIndex;
        choose(index, reason);
    }
    onModelChanged: replaceModel()
    Component.onCompleted: replaceModel()

    function openList() {
        if (refusing || !enabled || !model.length)
            return;
        selectorDropdown.open();
    }

    function closeDropdown(reason) {
        spacePressed = false;
        returnReason = reason === undefined ? Qt.OtherFocusReason : reason;
        selectorDropdown.close();
        restoreFocus();
    }

    function restoreFocus() {
        if (selectorField.visible && selectorField.enabled)
            selectorField.forceActiveFocus(returnReason);
        // Qt restores popup focus after dispatching the closing event, as in
        // BatteryMenu's existing closeWithFocus helper. Correct its modality
        // before the next rendered frame, without delaying logical focus.
        Qt.callLater(() => {
            if (selectorField.activeFocus && !selectorDropdown.visible) {
                root.forceActiveFocus(root.returnReason);
                selectorField.forceActiveFocus(root.returnReason);
            }
        });
    }

    function choose(index, reason) {
        if (refusing || !enabled || !optionEnabled(index))
            return;
        if (commit === "draft")
            currentIndex = index;
        closeDropdown(reason);
        chosen(index);
    }

    function navigate(index) {
        if (!model.length)
            return;
        options.keyboardMode = true;
        options.currentIndex = Math.max(0, Math.min(model.length - 1, index));
        highlightedIdentity = optionIdentity(options.currentIndex);
        options.positionViewAtIndex(options.currentIndex, ListView.Contain);
    }

    // Both the field and the open list forward here. Space on the field retains
    // Button's release activation; the list must see its own fresh press.
    function handleKeyPress(event) {
        event.accepted = true;
        if (event.key === Qt.Key_Space && !event.isAutoRepeat)
            spaceRefused = refusing;
        if (!selectorDropdown.visible) {
            if (event.key === Qt.Key_Down || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                if (!event.isAutoRepeat)
                    openList();
            } else if (refusing && event.key === Qt.Key_Space) {
                return;
            } else {
                event.accepted = false;
            }
            return;
        }
        switch (event.key) {
        case Qt.Key_Up:
        case Qt.Key_Backtab:
            navigate(options.currentIndex - 1);
            break;
        case Qt.Key_Tab:
            navigate(options.currentIndex + (event.modifiers & Qt.ShiftModifier ? -1 : 1));
            break;
        case Qt.Key_Down:
            navigate(options.currentIndex + 1);
            break;
        case Qt.Key_Home:
            navigate(0);
            break;
        case Qt.Key_End:
            navigate(model.length - 1);
            break;
        case Qt.Key_Return:
        case Qt.Key_Enter:
            if (!event.isAutoRepeat)
                chooseHighlighted(Qt.TabFocusReason);
            break;
        case Qt.Key_Space:
            if (!event.isAutoRepeat)
                spacePressed = true;
            break;
        case Qt.Key_Escape:
            closeDropdown(Qt.TabFocusReason);
            break;
        default:
            event.accepted = false;
        }
    }
    function handleKeyRelease(event) {
        event.accepted = false;
        if (event.key === Qt.Key_Space && (selectorDropdown.visible || refusing || spaceRefused)) {
            event.accepted = true;
            const chooseOnRelease = selectorDropdown.visible && spacePressed && !event.isAutoRepeat;
            spacePressed = false;
            spaceRefused = false;
            selectorField.down = false;
            if (chooseOnRelease)
                chooseHighlighted(Qt.TabFocusReason);
        }
    }
    Keys.onPressed: event => handleKeyPress(event)
    Keys.onReleased: event => handleKeyRelease(event)
    onPendingChanged: if (pending && refusesWhilePending && selectorDropdown.visible)
        closeDropdown(Qt.OtherFocusReason)
    onRefusingChanged: if (refusing) {
        spaceRefused = true;
        spacePressed = false;
        selectorField.down = false;
        if (selectorDropdown.visible)
            closeDropdown(Qt.OtherFocusReason);
    }
    onEnabledChanged: if (!enabled)
        selectorDropdown.close()

    implicitWidth: Math.max(selectorLabel.implicitWidth, selectorField.implicitWidth)
    implicitHeight: contents.implicitHeight
    padding: 0
    focusPolicy: Qt.NoFocus
    font.pixelSize: Style.popupFieldTextSize
    Accessible.ignored: true
    contentItem: Column {
        id: contents

        spacing: selectorLabel.visible ? Style.popupFieldLabelGap : 0
        Text {
            id: selectorLabel

            x: Style.popupFieldLabelInset
            width: Math.max(0, parent.width - x)
            visible: root.label.length > 0
            text: root.label
            textFormat: Text.PlainText
            font.family: root.font.family
            font.pixelSize: Style.quietSize
            color: PopupStyle.secondary
            wrapMode: Text.NoWrap
            elide: Text.ElideNone
        }
        Controls.Button {
            id: selectorField

            width: parent.width
            implicitHeight: Math.max(Style.popupButtonHeight, contentItem.implicitHeight + topPadding + bottomPadding)
            topPadding: Style.popupButtonVerticalInset
            bottomPadding: topPadding
            implicitWidth: contentItem.implicitWidth + leftPadding + rightPadding
            leftPadding: Style.popupFieldInset
            rightPadding: Style.popupFieldInset
            hoverEnabled: true
            font: root.font
            Keys.forwardTo: [root]
            Accessible.role: root.reading ? Accessible.StaticText : Accessible.ComboBox
            Accessible.name: root.accessibleName
            Accessible.description: root.blocked ? root.blockedReason : root.pendingDescription
            onClicked: if (!root.refusing)
                selectorDropdown.visible ? root.closeDropdown(Qt.MouseFocusReason) : root.openList()
            TapHandler {
                onPressedChanged: if (pressed && selectorField.enabled)
                    selectorField.focusReason = Qt.MouseFocusReason
            }
            MouseArea {
                anchors.fill: parent
                enabled: root.refusing
                acceptedButtons: Qt.AllButtons
            }
            PointerMotion {
                id: pointerMotion

                animationsEnabled: root.animationsEnabled
                interactive: selectorField.enabled && !root.refusing
                visualFocus: selectorField.visualFocus
                hovered: selectorField.hovered
                pressed: selectorField.down
            }
            background: Rectangle {
                radius: Style.popupButtonRadius * root.cornerScale
                border.width: 1
                border.color: Qt.tint(color, PopupStyle.buttonEdge)
                color: !selectorField.enabled ? PopupStyle.buttonColor(false, false, false, false, PopupStyle.buttonFillOpacity) : root.pending ? PopupStyle.buttonFill : selectorField.visualFocus ? PopupStyle.buttonFocus : pointerMotion.mix(PopupStyle.buttonFill, PopupStyle.buttonHover, PopupStyle.buttonPressed)
            }
            contentItem: Item {
                implicitWidth: valueLabel.implicitWidth + Style.compactSpacing + caretSlot.width
                implicitHeight: Math.max(valueLabel.implicitHeight, caretSlot.height)
                Text {
                    id: valueLabel

                    width: Math.max(0, parent.width - Style.compactSpacing - caretSlot.width)
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.displayText
                    textFormat: Text.PlainText
                    font: selectorField.font
                    color: selectorField.enabled && !(root.blockedPaintDelayed ? blockedHelper.marked : root.blocked) ? PopupStyle.foreground : PopupStyle.disabledText
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                }
                Item {
                    id: caretSlot

                    width: Style.popupTrailingActionWidth / 2
                    height: width
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    UtilityIcon {
                        anchors.fill: parent
                        visible: !root.reading && !pendingHelper.marked
                        kind: selectorDropdown.visible ? "up" : "down"
                        profile: root.iconProfile
                        fontFamily: root.iconFontFamily
                        color: valueLabel.color
                    }
                    PopupWaitingMark {
                        id: waitingMark

                        anchors.fill: parent
                        visible: pendingHelper.marked
                        color: valueLabel.color
                    }
                }
            }
        }
    }
    PopupPending {
        id: pendingHelper

        animationsEnabled: root.animationsEnabled
        pending: root.pending
        inFlight: root.inFlight
    }
    PopupPending {
        id: blockedHelper
        animationsEnabled: root.animationsEnabled
        pending: root.blocked
    }
    Connections {
        target: selectorDropdown
        function onClosed() {
            root.restoreFocus();
        }
    }
    ChoiceDropdown {
        id: selectorDropdown

        trigger: selectorField
        host: root.popupHost
        animationsEnabled: root.animationsEnabled
        cornerScale: root.cornerScale
        onOpened: {
            root.spacePressed = false;
            root.returnReason = selectorField.visualFocus ? Qt.TabFocusReason : Qt.MouseFocusReason;
            options.keyboardMode = selectorField.visualFocus;
            options.currentIndex = Math.max(0, Math.min(root.model.length - 1, root.currentIndex));
            root.highlightedIdentity = root.optionIdentity(options.currentIndex);
            options.positionViewAtIndex(options.currentIndex, ListView.Contain);
            options.forceActiveFocus(Qt.PopupFocusReason);
        }
        onClosed: root.spacePressed = false
        list: PopupChoiceList {
            id: options

            choiceCount: root.model.length
            keyNavigationEnabled: false
            keyNavigationWraps: false
            Keys.forwardTo: [root]
            TapHandler {
                onPressedChanged: if (pressed)
                    options.keyboardMode = false
            }
            Controls.ScrollBar.vertical: PopupScrollIndicator {
                view: options
                TapHandler {
                    onPressedChanged: if (pressed)
                        options.keyboardMode = false
                }
            }
            delegate: PopupChoiceRow {
                required property int index

                Keys.forwardTo: [root]
                width: options.width
                text: root.optionText(index)
                font: root.font
                enabled: root.optionEnabled(index)
                selectionMarked: index === root.currentIndex
                keyboardHighlighted: options.keyboardMode && index === options.currentIndex
                cornerScale: root.cornerScale
                animationsEnabled: root.animationsEnabled
                onClicked: root.choose(index, Qt.MouseFocusReason)
            }
        }
    }
}

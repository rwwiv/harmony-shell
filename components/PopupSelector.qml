pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import QtQuick.Shapes
import "PanelStyle.js" as Style

Controls.Control {
    id: root

    property string label: ""
    property var adwaita: null
    property bool preferInlineLabel: !!adwaita
    property bool fullWidthRow: false
    property bool groupedRow: false
    readonly property bool rowLabel: !!adwaita && fullWidthRow && label.length > 0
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
    readonly property alias field: selectorField
    readonly property alias labelItem: selectorLabel
    readonly property alias valueLabel: valueLabel
    readonly property alias caretSlot: caretSlot
    readonly property alias waitingMark: waitingMark
    readonly property alias dropdown: selectorDropdown
    readonly property alias choiceList: options
    readonly property Item dropdownSurface: selectorDropdown.surface
    property bool spacePressed: false
    property int returnReason: Qt.OtherFocusReason
    signal chosen(int index)

    function optionText(index) {
        const row = model[index];
        return typeof row === "string" ? row : row ? String(row[textRole] ?? "") : "";
    }

    function optionIdentity(index) {
        const row = model[index];
        return index >= 0 && index < model.length ? (identityRole.length ? row?.[identityRole] ?? null : index) : null;
    }

    function optionEnabled(index) {
        return optionIdentity(index) !== null && (!optionEnabledRole.length || model[index]?.[optionEnabledRole] === true);
    }

    function indexFor(identity) {
        if (identity === null)
            return -1;
        return identityRole.length ? model.findIndex(row => row?.[identityRole] === identity) : identity;
    }

    function enabledFrom(index, step) {
        for (; index >= 0 && index < model.length; index += step) {
            if (optionEnabled(index))
                return index;
        }
        return -1;
    }

    function highlight(index) {
        scroll.stop();
        options.currentIndex = index;
        highlightedIdentity = optionIdentity(index);
        if (index >= 0)
            options.positionViewAtIndex(index, ListView.Contain);
        else
            spacePressed = false;
    }

    function replaceModel() {
        // A ListView reset may change currentIndex; only explicit navigation
        // arms an identity again after it disappears from the current model.
        const retained = highlightedIdentity;
        scroll.stop();
        options.model = model;
        if (selectorDropdown.visible) {
            const index = indexFor(retained);
            highlight(optionEnabled(index) ? index : -1);
        }
        if (!model.length)
            selectorDropdown.close();
    }

    function chooseHighlighted(reason) {
        choose(indexFor(highlightedIdentity), reason);
    }
    onModelChanged: replaceModel()
    Component.onCompleted: replaceModel()

    function openList(reason) {
        if (refusing || !enabled || !model.length)
            return;
        returnReason = reason ?? (selectorField.visualFocus ? Qt.TabFocusReason : Qt.MouseFocusReason);
        selectorDropdown.open();
    }

    function closeDropdown(reason) {
        // The frame requests dismissal on every scroll, even while editing another field.
        if (!selectorDropdown.visible)
            return;
        spacePressed = false;
        returnReason = reason === undefined ? Qt.OtherFocusReason : reason;
        selectorDropdown.close();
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
        const identity = optionIdentity(index);
        closeDropdown(reason);
        index = indexFor(identity);
        if (refusing || !enabled || !optionEnabled(index))
            return;
        if (commit === "draft")
            currentIndex = index;
        chosen(index);
    }

    function navigate(step, fromEdge = false) {
        const current = options.currentIndex;
        const start = fromEdge || current < 0 ? (step > 0 ? 0 : model.length - 1) : current + step;
        const index = enabledFrom(start, step);
        options.keyboardMode = true;
        if (index >= 0)
            highlight(index);
    }

    // Own both halves of Space so refusal can cancel a held key without
    // leaving Button pressed. Each surface needs a fresh press.
    function handleKeyPress(event) {
        event.accepted = true;
        if (!selectorDropdown.visible) {
            if (event.key === Qt.Key_Down || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                if (!event.isAutoRepeat)
                    openList(Qt.TabFocusReason);
            } else if (event.key === Qt.Key_Space) {
                if (!event.isAutoRepeat && !refusing) {
                    spacePressed = true;
                    selectorField.down = true;
                }
            } else {
                event.accepted = false;
            }
            return;
        }
        switch (event.key) {
        case Qt.Key_Up:
        case Qt.Key_Backtab:
            navigate(-1);
            break;
        case Qt.Key_Tab:
            navigate(event.modifiers & Qt.ShiftModifier ? -1 : 1);
            break;
        case Qt.Key_Down:
            navigate(1);
            break;
        case Qt.Key_Home:
            navigate(1, true);
            break;
        case Qt.Key_End:
            navigate(-1, true);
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
        event.accepted = event.key === Qt.Key_Space;
        if (!event.accepted || event.isAutoRepeat || !spacePressed)
            return;
        cancelSpace();
        if (selectorDropdown.visible)
            chooseHighlighted(Qt.TabFocusReason);
        else
            openList(Qt.TabFocusReason);
    }
    function cancelSpace() {
        spacePressed = false;
        selectorField.down = undefined;
    }
    Keys.onPressed: event => handleKeyPress(event)
    Keys.onReleased: event => handleKeyRelease(event)
    onRefusingChanged: if (refusing) {
        cancelSpace();
        if (selectorDropdown.visible)
            closeDropdown(Qt.OtherFocusReason);
    }
    onEnabledChanged: if (!enabled)
        selectorDropdown.close()

    implicitWidth: contents.inlineLabel ? selectorLabel.implicitWidth + selectorField.implicitWidth + contents.columnSpacing
        : Math.max(selectorLabel.implicitWidth - selectorLabel.leftPadding, selectorField.implicitWidth)
    implicitHeight: contents.implicitHeight
    padding: 0
    focusPolicy: Qt.NoFocus
    font.pixelSize: Style.popupFieldTextSize
    Accessible.ignored: true
    contentItem: Grid {
        id: contents
        readonly property bool inlineLabel: root.preferInlineLabel && selectorLabel.visible && width >= 200
        columns: inlineLabel ? 2 : 1
        rowSpacing: selectorLabel.visible ? Style.popupFieldLabelGap : 0
        columnSpacing: Style.spaceRelated
        verticalItemAlignment: Grid.AlignVCenter
        Text {
            id: selectorLabel

            leftPadding: contents.inlineLabel || root.adwaita ? 0 : Style.popupFieldLabelInset
            width: contents.inlineLabel ? Math.min(implicitWidth, parent.width * 0.45) : parent.width
            visible: root.label.length > 0 && !root.rowLabel
            text: root.label
            textFormat: Text.PlainText
            font.family: root.font.family
            font.pixelSize: Style.quietSize
            color: root.adwaita?.foreground ?? PopupStyle.secondary
            wrapMode: Text.NoWrap
            elide: contents.inlineLabel || root.adwaita ? Text.ElideRight : Text.ElideNone
        }
        Controls.Button {
            id: selectorField

            width: Math.max(0, parent.width - (contents.inlineLabel ? selectorLabel.width + contents.columnSpacing : 0))
            implicitHeight: Math.max(root.rowLabel ? 50 : Style.popupButtonHeight, contentItem.implicitHeight + topPadding + bottomPadding)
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
            onActiveFocusChanged: if (!activeFocus)
                root.cancelSpace()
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
                id: fieldPaint
                radius: root.adwaita?.controlRadius ?? (Style.popupButtonRadius * root.cornerScale)
                border.width: root.adwaita ? 0 : 1
                border.color: Qt.tint(color, PopupStyle.buttonEdge)
                color: root.adwaita ? (selectorDropdown.visible ? root.adwaita.buttonHover
                    : pointerMotion.mix(root.groupedRow ? "transparent" : root.adwaita.button, root.adwaita.buttonHover, root.adwaita.buttonPressed))
                    : !selectorField.enabled ? PopupStyle.buttonColor(false, false, false, false, PopupStyle.buttonFillOpacity) : root.pending ? PopupStyle.buttonFill : selectorField.visualFocus ? PopupStyle.buttonFocus : pointerMotion.mix(PopupStyle.buttonFill, PopupStyle.buttonHover, PopupStyle.buttonPressed)
                PopupFocusRing {
                    active: !!root.adwaita && selectorField.enabled && selectorField.visualFocus
                    inset: true
                    targetRadius: fieldPaint.radius
                    ringColor: root.adwaita?.focus ?? PopupStyle.focusRingColor
                }
            }
            contentItem: Item {
                implicitWidth: (root.rowLabel ? fieldLabel.implicitWidth + Style.spaceRelated : 0)
                    + valueLabel.implicitWidth + Style.compactSpacing + caretSlot.width
                implicitHeight: Math.max(valueLabel.implicitHeight, caretSlot.height)
                Text {
                    id: fieldLabel
                    visible: root.rowLabel
                    width: Math.min(implicitWidth, parent.width * 0.45)
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.label
                    textFormat: Text.PlainText
                    font: selectorField.font
                    color: selectorField.enabled && !root.refusing ? root.adwaita?.foreground ?? PopupStyle.foreground : valueLabel.color
                    elide: Text.ElideRight
                }
                Text {
                    id: valueLabel

                    x: root.rowLabel ? fieldLabel.width + Style.spaceRelated : 0
                    width: Math.max(0, parent.width - x - Style.compactSpacing - caretSlot.width)
                    anchors.verticalCenter: parent.verticalCenter
                    Binding on horizontalAlignment {
                        when: root.rowLabel
                        value: Text.AlignRight
                    }
                    text: root.displayText
                    textFormat: Text.PlainText
                    font: selectorField.font
                    color: selectorField.enabled && !(root.blockedPaintDelayed ? blockedHelper.marked : root.blocked) ? (root.rowLabel ? root.adwaita.secondary : root.adwaita?.foreground ?? PopupStyle.foreground) : root.adwaita?.disabled ?? PopupStyle.disabledText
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
                        visible: !root.adwaita && !root.reading && !pendingHelper.marked
                        kind: selectorDropdown.visible ? "up" : "down"
                        color: valueLabel.color
                    }
                    Shape {
                        visible: !!root.adwaita && !root.reading && !pendingHelper.marked
                        anchors.centerIn: parent
                        width: 10
                        height: 5
                        ShapePath {
                            strokeWidth: -1
                            fillColor: valueLabel.color
                            startX: 0; startY: 0
                            PathLine { x: 10; y: 0 }
                            PathLine { x: 5; y: 5 }
                            PathLine { x: 0; y: 0 }
                        }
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
        adwaita: root.adwaita

        trigger: selectorField
        host: root.popupHost
        animationsEnabled: root.animationsEnabled
        cornerScale: root.cornerScale
        onOpened: {
            root.spacePressed = false;
            options.keyboardMode = root.returnReason === Qt.TabFocusReason;
            root.highlight(root.optionEnabled(root.currentIndex) ? root.currentIndex : root.enabledFrom(0, 1));
            options.forceActiveFocus(Qt.PopupFocusReason);
        }
        onClosed: root.spacePressed = false
        list: PopupChoiceList {
            id: options

            choiceCount: root.model.length
            keyNavigationEnabled: false
            keyNavigationWraps: false
            Keys.forwardTo: [root]
            TouchpadScrollController {
                id: scroll
                flickable: options
                enabled: selectorDropdown.visible && options.contentHeight > options.height
                wheelStep: Style.popupChoiceRowHeight
                onScrollInput: options.keyboardMode = false
            }
            TapHandler {
                onPressedChanged: if (pressed)
                    options.keyboardMode = false
            }
            Controls.ScrollBar.vertical: PopupScrollIndicator {
                adwaita: root.adwaita
                view: options
                TapHandler {
                    onPressedChanged: if (pressed)
                        options.keyboardMode = false
                }
            }
            delegate: PopupChoiceRow {
                adwaita: root.adwaita
                required property int index
                required property var modelData

                Keys.forwardTo: [root]
                width: options.width
                text: root.optionText(index)
                font: root.font
                enabled: root.optionEnabled(index)
                selectionMarked: index === root.currentIndex
                keyboardHighlighted: options.keyboardMode && index === options.currentIndex
                cornerScale: root.cornerScale
                animationsEnabled: root.animationsEnabled
                onClicked: if (selectorDropdown.visible)
                    root.choose(root.identityRole.length ? root.indexFor(modelData[root.identityRole]) : index, Qt.MouseFocusReason)
            }
        }
    }
}

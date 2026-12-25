pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "PanelStyle.js" as Style

Controls.Control {
    id: root
    property var adwaita: null
    property bool wirelessSpacing: !!adwaita
    property bool boxed: false
    property string variant: "option"
    property string lane: "menu"
    property string text: ""
    property string statusText: ""
    property string statusSource: "initial"
    property string errorText: ""
    property string readingText: ""
    property Component readingComponent: null
    // Leading readings share the overview's glyph gutter; trailing remains the default.
    property bool readingLeading: false
    property Component nameTrailingComponent: null
    property var actions: []
    property bool current: false
    property bool inert: false
    property bool blocked: false
    property string blockedReason: ""
    property bool pending: false
    property bool inFlight: pending
    property string pendingText: ""
    property bool animationsEnabled: true
    property real cornerScale: PopupStyle.cornerScale
    property Item popupHost: Controls.Overlay.overlay
    property string commandText: ""
    property string commandPendingText: pendingText
    property real commandWidth: action.implicitWidth
    property alias command: action
    property alias menu: more
    property alias nameLabel: name
    property alias nameArea: nameRow
    property alias statusLabel: status
    property alias errorLabel: failure
    property alias tooltip: nameTooltip
    property alias readingItem: reading.item
    property alias readingSlot: reading
    readonly property alias pointerMotion: motion
    readonly property bool validVariant: variant === "option" || variant === "action"
    readonly property bool option: variant === "option"
    readonly property bool lone: !option && lane === "command"
    readonly property bool marked: waiting.marked
    readonly property bool hasMenuLane: option ? actions.length > 0 : !inert && lane === "menu"
    readonly property real laneWidth: hasMenuLane ? Style.popupTrailingActionWidth : 0
    readonly property real actionWidth: !inert && lane !== "none" && (!option || commandText.length > 0) ? commandWidth : 0
    readonly property real readingWidth: option || readingLeading && readingComponent !== null ? Style.popupListReadingSize : 0
    readonly property real leadingInset: wirelessSpacing ? Style.wirelessRowInset : 0
    readonly property real trailingInset: wirelessSpacing ? Style.wirelessActionInset : 0
    readonly property real endIconInset: wirelessSpacing ? Style.wirelessEndIconInset : trailingInset
    readonly property real feedbackInset: wirelessSpacing ? 0 : Style.popupQuietPaintInsetX
    readonly property real titleGap: wirelessSpacing ? Style.wirelessTitleGap : Style.spaceAttached
    readonly property real actionGap: wirelessSpacing ? Style.wirelessActionGap : Style.spaceRelated
    readonly property real readingGap: wirelessSpacing && readingLeading ? Style.wirelessIconGap : readingLeading ? Style.popupGlyphGutterGap : Style.spaceRelated
    readonly property real textX: leadingInset + (readingLeading && readingWidth ? readingWidth + readingGap : 0)
    readonly property real nameWidth: Math.max(0, width - leadingInset - trailingInset - laneWidth
        - (actionWidth ? actionWidth + actionGap : 0) - (readingWidth ? readingWidth + readingGap : 0) - (laneWidth ? actionGap : 0))
    readonly property real baseHeight: wirelessSpacing
        ? Math.max(boxed ? Style.wirelessBoxedRowHeight : Style.popupDeviceHeight, name.implicitHeight
            + (option || statusAtRest ? titleGap + status.implicitHeight : 0)
            + 2 * (boxed ? Style.wirelessHeadingGap : Style.wirelessRowPadding))
        : option ? Math.max(Style.popupDeviceHeight, name.implicitHeight + Style.spaceAttached + status.implicitHeight + 2 * Style.spaceRelated) : Style.popupDeviceHeight
    property bool statusAtRest: false
    onStatusTextChanged: if (statusSource === "observation")
        statusAtRest = statusText.length > 0
    onStatusSourceChanged: if (statusSource === "observation")
        statusAtRest = statusText.length > 0
    property int menuReturnReason: Qt.MouseFocusReason
    property bool menuWasOpen: false
    property bool complete: false
    signal activated

    function activate() {
        if (!visible || !enabled || inert || blocked || pending || !validVariant)
            return;
        if (option)
            activated();
        else if (lone)
            activateCommand();
    }
    function activateCommand() {
        if (action.visible && action.enabled && !inert && !blocked && !pending)
            activated();
    }
    function openMenu(reason) {
        if (!more.visible || !more.enabled)
            return;
        menuReturnReason = reason;
        if (!more.opened) {
            more.keyboardOpen = reason !== Qt.MouseFocusReason;
            more.clicked();
        }
    }
    function handleKey(event) {
        const activation = [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key);
        const context = event.key === Qt.Key_Menu || event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier);
        event.accepted = option && context || activation && (option || lone);
        if (event.isAutoRepeat)
            return;
        if (option && context)
            openMenu(Qt.TabFocusReason);
        else if (activation && (option || lone))
            activate();
    }
    Component.onCompleted: {
        complete = true;
        statusAtRest = statusText.length > 0;
        if (!validVariant)
            console.warn("PopupListRow: unknown variant", variant);
    }
    onVariantChanged: if (complete && !validVariant)
        console.warn("PopupListRow: unknown variant", variant)
    padding: 0
    implicitHeight: validVariant ? baseHeight + (!option && errorText ? failure.implicitHeight : 0) + (!option && !statusAtRest && statusText ? status.implicitHeight : 0) : 0
    visible: validVariant
    focusPolicy: option || lone ? Qt.StrongFocus : Qt.NoFocus
    Accessible.role: inert ? Accessible.StaticText : option ? Accessible.RadioButton : lone ? Accessible.Button : Accessible.StaticText
    Accessible.onPressAction: activate()
    Accessible.name: lone && commandText ? commandText + " " + text : text
    Accessible.checkable: option && !inert
    Accessible.checked: option && !inert && current
    Accessible.description: {
        const line = option ? status.text : [statusText, errorText].filter(Boolean).join(". ");
        return [line, readingText && !line.includes(readingText) ? readingText : "", blocked ? blockedReason : "", pending ? "Pending" : ""].filter(Boolean).join(" · ");
    }
    Keys.onPressed: event => handleKey(event)
    PopupPending {
        id: waiting
        pending: root.pending
        inFlight: root.inFlight
    }
    PointerMotion {
        id: motion
        animationsEnabled: root.animationsEnabled
        interactive: root.enabled && !root.pending && !root.blocked && !root.inert
        visualFocus: root.visualFocus
        hovered: optionPointer.containsMouse
        pressed: optionPointer.pressed
    }
    background: Rectangle {
        x: -root.feedbackInset
        width: root.width + 2 * root.feedbackInset
        height: root.height
        visible: root.option
        radius: root.adwaita?.controlRadius ?? (Style.popupInnerRadius * root.cornerScale)
        color: root.pending || root.blocked || root.inert ? "transparent"
            : motion.mix("transparent", root.adwaita?.hover ?? PopupStyle.hoverFill, root.adwaita?.pressed ?? PopupStyle.buttonPressed)
        PopupFocusRing {
            active: root.visualFocus
            inset: true
            targetRadius: parent.radius
            ringColor: root.adwaita?.focus ?? PopupStyle.focusRingColor
        }
    }
    contentItem: Item {
        Item {
            id: nameRow
            readonly property string text: root.text
            x: root.textX
            width: root.nameWidth
            height: name.implicitHeight
            y: root.option && !root.wirelessSpacing ? Style.spaceRelated
                : (root.baseHeight - height - (root.option || root.statusAtRest ? root.titleGap + status.implicitHeight : 0)) / 2
            TextMetrics {
                id: nameMetrics
                font: name.font
                text: root.text
            }
            Text {
                id: name
                font.family: root.font.family
                width: (nameTrailing.item as Item)?.visible ? Math.min(Math.ceil(Math.max(nameMetrics.width, nameMetrics.advanceWidth)), Math.max(0, parent.width - nameTrailing.width - Style.spaceAttached)) : parent.width
                height: implicitHeight
                text: root.text
                textFormat: Text.PlainText
                font.pixelSize: Style.contentSize
                color: root.blocked ? root.adwaita?.disabled ?? PopupStyle.disabledText : root.adwaita?.foreground ?? PopupStyle.foreground
                elide: Text.ElideRight
                wrapMode: Text.NoWrap
                Accessible.ignored: root.option || root.lone
            }
            Loader {
                id: nameTrailing
                x: name.width + Style.spaceAttached
                y: name.baselineOffset - ((item as Item)?.baselineOffset ?? 0)
                active: root.nameTrailingComponent !== null
                sourceComponent: root.nameTrailingComponent
            }
        }
        Text {
            id: status
            font.family: root.font.family
            x: root.textX
            width: root.nameWidth
            y: root.option || root.statusAtRest ? nameRow.y + nameRow.height + root.titleGap : root.baseHeight
            visible: root.option || text.length > 0
            text: root.option ? root.errorText || (waiting.marked && root.pendingText ? root.pendingText : root.statusText) : root.statusText
            textFormat: Text.PlainText
            font.pixelSize: Style.quietSize
            color: root.option && root.errorText ? root.adwaita?.error ?? PopupStyle.error
                : root.blocked ? root.adwaita?.disabled ?? PopupStyle.disabledText : root.adwaita?.secondary ?? PopupStyle.secondary
            elide: Text.ElideRight
            wrapMode: Text.NoWrap
            Accessible.ignored: root.option || root.lone
        }
        Text {
            id: failure
            font.family: root.font.family
            x: root.textX
            width: root.nameWidth
            y: root.baseHeight + (!root.statusAtRest && root.statusText ? status.implicitHeight : 0)
            visible: !root.option && root.errorText.length > 0
            text: root.errorText
            textFormat: Text.PlainText
            font.pixelSize: Style.quietSize
            color: root.adwaita?.error ?? PopupStyle.error
            elide: Text.ElideRight
            wrapMode: Text.NoWrap
        }
        Loader {
            id: reading
            x: root.readingLeading ? root.leadingInset : root.width - root.trailingInset - root.laneWidth - Style.spaceRelated - width
            y: (root.baseHeight - height) / 2
            width: root.readingWidth
            height: width
            active: (root.option || root.readingLeading) && root.readingComponent !== null
            sourceComponent: root.readingComponent
        }
        PopupDetailCommand {
            id: action
            adwaita: root.adwaita
            x: root.width - root.trailingInset - root.laneWidth - (root.laneWidth ? root.actionGap : 0) - width
            y: (root.baseHeight - height) / 2
            width: root.commandWidth
            visible: !root.inert && root.lane !== "none" && root.commandText.length > 0
            text: root.commandText
            pending: root.pending || root.blocked
            inFlight: root.inFlight
            pendingText: root.commandPendingText
            cornerScale: root.cornerScale
            animationsEnabled: root.animationsEnabled
            // On an option the pill names the row's action, not a second stop.
            focusPolicy: root.lone || root.option ? Qt.NoFocus : Qt.StrongFocus
            Accessible.ignored: root.lone || root.option
            Accessible.name: root.commandText + " " + root.text
            Accessible.description: root.blocked ? root.blockedReason : root.pending ? root.commandPendingText || "Pending" : ""
            PopupFocusRing {
                objectName: "loneCommandFocusRing"
                parent: action.background
                active: root.lone && root.visualFocus
                targetRadius: root.adwaita?.controlRadius ?? (action.paintRadius * root.cornerScale)
                ringColor: root.adwaita?.focus ?? PopupStyle.focusRingColor
            }
            onClicked: root.activateCommand()
        }
        PopupOverflow {
            id: more
            adwaita: root.adwaita
            x: root.width - root.endIconInset - width
            y: (root.baseHeight - height) / 2
            width: Style.popupTrailingActionWidth
            variant: "row"
            actions: root.actions
            visible: root.hasMenuLane && root.actions.length > 0
            popupHost: root.popupHost
            cornerScale: root.cornerScale
            animationsEnabled: root.animationsEnabled
            name: "More actions for " + root.text
            focusPolicy: root.option ? Qt.NoFocus : Qt.StrongFocus
            Accessible.ignored: root.option
            TapHandler {
                onPressedChanged: if (pressed)
                    root.menuReturnReason = Qt.MouseFocusReason
            }
            onOpenedChanged: {
                if (opened) {
                    root.menuWasOpen = true;
                } else if (root.menuWasOpen) {
                    root.menuWasOpen = false;
                    if (root.option)
                        Qt.callLater(() => {
                            if (more.activeFocus)
                                root.forceActiveFocus(root.menuReturnReason);
                        });
                }
            }
        }
        MouseArea {
            id: optionPointer
            x: -root.feedbackInset
            width: root.width + 2 * root.feedbackInset - (more.visible ? more.width + root.endIconInset + root.feedbackInset : 0)
            height: root.height
            visible: root.option
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: mouse => {
                root.forceActiveFocus(Qt.MouseFocusReason);
                if (mouse.button === Qt.RightButton)
                    root.openMenu(Qt.MouseFocusReason);
                else
                    root.activate();
            }
        }
    }
    PopupTooltip {
        id: nameTooltip
        adwaita: root.adwaita
        target: name
        anchorItem: name
        host: root.popupHost
        text: root.text
        textElided: name.truncated
        hovered: nameHover.hovered
        keyboardFocus: root.visualFocus
        pressed: optionPointer.pressed
        suppressed: more.opened || !name.truncated
        animationsEnabled: root.animationsEnabled
    }
    HoverHandler {
        id: nameHover
        parent: name
    }
}

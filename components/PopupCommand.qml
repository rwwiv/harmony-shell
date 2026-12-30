import QtQuick
import QtQuick.Controls.Basic as Controls
import "PanelStyle.js" as Style

Controls.Control {
    id: root
    font.family: PopupStyle.fontFamily
    property string text: ""
    property var adwaita: null
    property bool flat: false
    property bool checked: false
    readonly property bool down: pointer.down || spaceArmed
    readonly property bool refusing: pending && refusesWhilePending
    property bool spaceArmed: false
    signal pressed
    signal canceled
    signal clicked
    property real cornerScale: PopupStyle.cornerScale
    property real minimumTargetHeight: quiet ? Style.popupCommandHeight : Style.popupButtonHeight
    property real paintVerticalInset: -1
    property real paintRadius: quiet ? Style.popupInnerRadius : Style.popupButtonRadius
    property bool squarePaint: false
    property string secondaryText: ""
    property string tier: flat ? "quiet" : "direct"
    readonly property bool quiet: tier === "quiet"
    property bool pending: false
    property bool refusesWhilePending: true
    property bool inFlight: pending
    property string pendingText: ""
    readonly property real reservedLabelWidth: Math.max(restMetrics.advanceWidth, pendingMetrics.advanceWidth)
    property int horizontalAlignment: secondaryText.length ? Text.AlignLeft : Text.AlignHCenter
    property bool animationsEnabled: true
    property bool disclosure: false
    property bool expanded: false
    // Icon-only overflow commands opt in without changing flat mute controls.
    property bool circularHover: false
    property real circularPaintInset: 0
    property bool ringInset: false
    property Component trailingComponent: null
    property Component leadingComponent: null
    property real iconSpacing: Style.compactSpacing
    property alias label: label
    readonly property color textColor: adwaita ? (!enabled ? adwaita.disabled : tier === "priority" ? "#ffffff" : adwaita.foreground) : !enabled ? PopupStyle.disabledText : pending || !quiet || checked ? PopupStyle.foreground : visualFocus ? PopupStyle.quietHoverText : commandPointerMotion.mix(PopupStyle.foreground, PopupStyle.quietHoverText, PopupStyle.quietPressedText)
    readonly property alias pointerMotion: commandPointerMotion
    readonly property color adwaitaButtonFill: !adwaita ? "transparent" : quiet && (!enabled || pending) ? "transparent"
        : !enabled ? adwaita.button
        : tier === "priority" ? pending ? adwaita.accent
            : commandPointerMotion.mix(adwaita.accent, Qt.tint(adwaita.accent, "#1affffff"), Qt.tint(adwaita.accent, "#33000006"))
        : pending ? adwaita.button
        : commandPointerMotion.mix(quiet ? "transparent" : adwaita.button,
            quiet ? adwaita.hover : adwaita.buttonHover, quiet ? adwaita.pressed : adwaita.buttonPressed)
    // Navigation reserves divider space before the paint-only inset.
    property real backgroundTopInset: 0
    // Feedback owns breathing room; content padding must not move flat labels.
    property real paintInsetX: quiet && !adwaita ? Math.min(0, Math.min(leftPadding, rightPadding) - Style.popupQuietFeedbackOutset) : 0
    readonly property real paintInsetY: paintVerticalInset >= 0 ? paintVerticalInset : quiet ? Math.min(Style.popupQuietPaintInsetY, Math.max(0, Math.min(topPadding, bottomPadding) - 2)) : 0
    signal keyboardActivated
    leftPadding: quiet ? 0 : Style.popupCommandInset
    rightPadding: quiet ? 0 : Style.popupCommandInset
    topPadding: quiet ? Style.popupCommandVerticalInset : Style.popupButtonVerticalInset
    bottomPadding: topPadding
    implicitWidth: pendingText.length ? Math.max(100, reservedLabelWidth + contents.leadingSpace + contents.trailingSpace + leftPadding + rightPadding) : 100
    implicitHeight: Math.max(minimumTargetHeight, contentItem.implicitHeight + topPadding + bottomPadding)
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    font.pixelSize: Style.primarySize
    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.pressed: down
    Accessible.onPressAction: click()
    Accessible.description: [secondaryText, pending ? pendingText || "Pending" : ""].filter(part => part.length > 0).join(". ")
    Accessible.checkable: disclosure
    Accessible.checked: disclosure ? expanded : checked
    function activate() {
        if (enabled && visible && !refusing)
            clicked();
    }
    function click() {
        if (!enabled || !visible || refusing)
            return;
        pressed();
        activate();
    }
    function cancelSpace() {
        if (!spaceArmed)
            return;
        spaceArmed = false;
        canceled();
    }
    onActiveFocusChanged: if (!activeFocus)
        cancelSpace()
    onRefusingChanged: if (refusing)
        cancelSpace()
    Keys.priority: Keys.BeforeItem
    Keys.onPressed: event => {
        event.accepted = event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter;
        if (!event.accepted || event.isAutoRepeat || refusing || !enabled)
            return;
        keyboardActivated();
        if (event.key === Qt.Key_Space) {
            spaceArmed = true;
            pressed();
        } else {
            activate();
        }
    }
    Keys.onReleased: event => {
        event.accepted = event.key === Qt.Key_Space;
        if (event.accepted && !event.isAutoRepeat && spaceArmed) {
            spaceArmed = false;
            activate();
        }
    }
    // Keep native pointer grabs and cancellation, but don't let AbstractButton
    // dispatch a click directly to consumers while the command is pending.
    Controls.Button {
        id: pointer
        anchors.fill: parent
        focusPolicy: Qt.NoFocus
        Accessible.ignored: true
        enabled: !root.refusing
        background: null
        contentItem: Item {}
        onPressed: {
            if (root.focusPolicy & Qt.ClickFocus)
                root.forceActiveFocus(Qt.MouseFocusReason);
            root.focusReason = Qt.MouseFocusReason;
            root.pressed();
        }
        onCanceled: root.canceled()
        onClicked: root.activate()
    }
    MouseArea {
        anchors.fill: parent
        enabled: root.refusing
        acceptedButtons: Qt.AllButtons
    }
    PopupPending {
        id: pendingHelper
        animationsEnabled: root.animationsEnabled
        pending: root.pending
        inFlight: root.inFlight
    }
    TextMetrics {
        id: restMetrics
        font: root.font
        text: root.text
    }
    TextMetrics {
        id: pendingMetrics
        font: root.font
        text: root.pendingText
    }
    PointerMotion {
        id: commandPointerMotion
        animationsEnabled: root.animationsEnabled
        interactive: root.enabled && !(root.pending && root.refusesWhilePending)
        visualFocus: root.visualFocus || root.checked
        hovered: root.hovered
        pressed: root.down
    }
    background: Rectangle {
        id: commandPaint
        objectName: "actionBackground"
        x: root.circularHover ? (root.width - width) / 2 : root.paintInsetX
        y: root.circularHover ? (root.height - height) / 2 : root.backgroundTopInset + root.paintInsetY
        width: root.circularHover ? Math.max(0, Math.min(root.width, root.height) - 2 * root.circularPaintInset) : Math.max(0, root.width - 2 * root.paintInsetX)
        height: root.circularHover ? width : Math.max(0, root.height - root.backgroundTopInset - 2 * root.paintInsetY)
        border.width: root.quiet || root.adwaita ? 0 : 1
        border.color: Qt.tint(color, PopupStyle.buttonEdge)
        radius: root.circularHover ? width / 2 : root.squarePaint ? 0 : root.adwaita?.controlRadius ?? (root.paintRadius * root.cornerScale)
        PopupFocusRing {
            active: root.enabled && root.visualFocus
            inset: root.ringInset
            targetRadius: commandPaint.radius
            ringColor: root.adwaita?.focus ?? PopupStyle.focusRingColor
        }
        color: root.adwaita ? root.adwaitaButtonFill : root.pending ? (root.quiet && !root.checked ? "transparent" : root.tier === "priority" ? PopupStyle.translucent(PopupStyle.priorityFill, PopupStyle.buttonFillOpacity) : PopupStyle.buttonColor(root.enabled, false, root.checked, false, PopupStyle.buttonFillOpacity)) : root.tier === "priority" ? (root.enabled ? PopupStyle.translucent(commandPointerMotion.mix(PopupStyle.priorityFill, PopupStyle.priorityHover, PopupStyle.priorityPressed), PopupStyle.buttonFillOpacity) : PopupStyle.disabledFill) : root.quiet && !root.enabled ? "transparent" : root.quiet && !root.checked ? (root.visualFocus ? PopupStyle.quietFocus : commandPointerMotion.mix("transparent", PopupStyle.hoverFill, PopupStyle.buttonPressed)) : !root.enabled || root.visualFocus || root.checked ? PopupStyle.buttonColor(root.enabled, root.down, root.visualFocus || root.checked, root.hovered, root.visualFocus ? Math.max(0.8, PopupStyle.buttonFillOpacity) : PopupStyle.buttonFillOpacity) : commandPointerMotion.mix(PopupStyle.buttonFill, PopupStyle.buttonHover, PopupStyle.buttonPressed)
    }
    contentItem: Item {
        id: contents
        readonly property bool centeredGroup: (leading.active || trailing.active) && root.horizontalAlignment === Text.AlignHCenter
        readonly property real leadingSpace: leading.active ? leading.width + root.iconSpacing : 0
        readonly property real trailingSpace: trailing.active ? centeredGroup ? trailing.width + Style.compactSpacing : Math.max(Style.popupTrailingActionWidth, trailing.width + Style.compactSpacing) : 0
        readonly property real textWidth: Math.max(0, width - leadingSpace - trailingSpace)
        implicitWidth: textBlock.naturalWidth + leadingSpace + trailingSpace
        implicitHeight: Math.max(textBlock.implicitHeight, leading.height, trailing.height)
        Loader {
            id: leading
            objectName: "commandLeading"
            x: textBlock.x - contents.leadingSpace
            anchors.verticalCenter: parent.verticalCenter
            active: root.leadingComponent !== null
            sourceComponent: root.leadingComponent
        }
        Column {
            id: textBlock
            objectName: "actionTextBlock"
            anchors.verticalCenter: parent.verticalCenter
            readonly property real naturalWidth: Math.max(label.implicitWidth, root.pendingText.length ? root.reservedLabelWidth : 0, secondaryLabel.visible ? secondaryLabel.implicitWidth : 0)
            width: contents.centeredGroup ? Math.min(naturalWidth, contents.textWidth) : contents.textWidth
            x: contents.centeredGroup ? (parent.width - width - contents.leadingSpace - contents.trailingSpace) / 2 + contents.leadingSpace : contents.leadingSpace
            spacing: 3
            Text {
                id: label
                objectName: "actionLabel"
                width: parent.width
                text: pendingHelper.marked && root.pendingText.length ? root.pendingText : root.text
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                horizontalAlignment: root.horizontalAlignment
                font: root.font
                color: root.textColor
            }
            Text {
                id: secondaryLabel
                width: parent.width
                visible: text.length > 0
                text: root.secondaryText
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                horizontalAlignment: root.horizontalAlignment
                font.family: root.font.family
                font.pixelSize: Style.secondarySize
                color: PopupStyle.secondary
            }
        }
        Loader {
            id: trailing
            objectName: "commandTrailing"
            x: contents.centeredGroup ? textBlock.x + textBlock.width + Style.compactSpacing : root.width - root.leftPadding - Style.popupTrailingActionWidth / 2 - width / 2
            anchors.verticalCenter: parent.verticalCenter
            active: root.trailingComponent !== null
            sourceComponent: root.trailingComponent
        }
    }
}

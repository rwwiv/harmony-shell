pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import QtQuick.Layouts
import "components"
import "components/PanelStyle.js" as Style

Controls.Control {
    id: root
    font.family: PopupStyle.fontFamily
    property var adwaita: null
    property bool animationsEnabled: true
    property Item popupHost: null
    property var brightness: null
    property var stats: null
    property var sessionController: null
    property var sessionConfirmation: null
    property var sessionScreen: null
    readonly property bool confirmationOccluded: sessionConfirmation?.blocking === true && sessionConfirmation.origin === sessionMenu
    property bool sessionAvailable: true
    readonly property Item dropdownSurface: sessionDropdown.surface
    property bool popupOpen: true
    property bool systemExpanded: false
    readonly property real frameBottomPadding: adwaita ? Style.outerInset : Style.popupFooterInset
    property bool resetting: false
    property var weather: null
    property var notificationController: null
    property bool showNotifications: false
    property var dndEnabled: null
    property var inhibited: null
    property bool idleBusy: false
    property string idleError: ""
    property bool daemonStopped: false
    readonly property int missedNotifications: notificationController?.ready === true ? notificationController.unseen : 0
    property string userName: ""
    property string hostName: ""
    property var colorSchemeService: null
    readonly property string colorScheme: colorSchemeService ? colorSchemeService.shown ?? colorSchemeService.scheme : ""
    readonly property bool darkScheme: colorScheme === "prefer-dark"
    readonly property string identity: [userName, hostName].filter(Boolean).join(" · ")
    readonly property string statsSummary: stats
        ? qsTr("CPU %1 · Mem %2").arg(percent(stats.cpu)).arg(percent(stats.memory))
        : qsTr("System")
    signal notificationsRequested(bool keyboard)
    signal dndToggleRequested
    signal idleToggleRequested
    signal closePopupRequested

    implicitWidth: Style.contentWidth
    implicitHeight: contents.implicitHeight
    padding: 0

    function percent(value) {
        return Number.isFinite(value) && value >= 0 ? Math.round(value * 100) + "%" : "—";
    }

    function reset() {
        closeDropdown();
        resetting = true;
        systemExpanded = false;
        resetting = false;
        forceActiveFocus();
    }
    function closeDropdown() {
        sessionDropdown.close();
    }
    onPopupOpenChanged: if (!popupOpen) closeDropdown()

    function handleEscape() {
        if (sessionDropdown.visible) {
            if (sessionMenu.pendingId)
                sessionMenu.cancel(Qt.TabFocusReason);
            else
                closeDropdown();
            return true;
        }
        if (!systemExpanded)
            return false;
        systemExpanded = false;
        systemEntry.forceActiveFocus(Qt.TabFocusReason);
        return true;
    }

    Binding {
        target: root.sessionController
        property: "dropdownOpen"
        value: true
        when: root.sessionController !== null && sessionDropdown.visible
    }
    Connections {
        target: root.sessionController
        function onActionFinished(success) {
            if (success && sessionDropdown.visible)
                root.closeDropdown();
        }
    }

    FloatingDropdown {
        id: sessionDropdown
        adwaita: root.adwaita
        objectName: "sessionDropdown"
        property bool keyboardOpening: false
        trigger: session
        host: root.popupHost ?? session.Controls.Overlay.overlay
        animationsEnabled: root.animationsEnabled
        entranceFadeEnabled: !keyboardOpening
        readonly property real contentInset: root.adwaita ? Style.spaceRelated : Style.outerInset
        implicitWidth: root.adwaita ? 232 : 240
        verticalPadding: root.adwaita ? Style.spaceRelated : Style.compactSpacing
        width: Math.min(implicitWidth, host ? Math.max(0, host.width - 2 * Style.popupShadowPadding) : implicitWidth)
        alignEnd: true
        onOpened: {
            viewport.contentY = 0;
            sessionMenu.reset();
            sessionMenu.keyboardInput = keyboardOpening;
            sessionMenu.actionButtons().find(button => button.enabled)?.forceActiveFocus(keyboardOpening ? Qt.TabFocusReason : Qt.MouseFocusReason);
        }
        onClosed: {
            scroll.stop();
            if (session.visible && session.enabled && root.popupOpen)
                session.forceActiveFocus(keyboardOpening ? Qt.TabFocusReason : Qt.MouseFocusReason);
        }

        contentItem: Flickable {
            id: viewport
            implicitHeight: commands.implicitHeight
            contentHeight: commands.implicitHeight
            contentWidth: width
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick
            Controls.ScrollBar.vertical: PopupScrollIndicator {
                adwaita: root.adwaita
                view: viewport
            }
            TouchpadScrollController {
                id: scroll
                flickable: viewport
                enabled: sessionDropdown.visible && viewport.contentHeight > viewport.height
                wheelStep: Style.popupCommandHeight
            }
            PopupEdgeFade {
                id: fade
                view: viewport
                enabled: sessionDropdown.visible
            }
            Connections {
                target: viewport.Window.window
                enabled: sessionDropdown.visible
                function onActiveFocusItemChanged() { Qt.callLater(viewport.revealFocus); }
            }
            onHeightChanged: Qt.callLater(revealFocus)
            onContentHeightChanged: Qt.callLater(revealFocus)
            function revealFocus() {
                const item = viewport.Window.window?.activeFocusItem;
                if (!sessionDropdown.visible || height <= 0 || !item || item === sessionMenu)
                    return;
                let ancestor = item.parent;
                while (ancestor && ancestor !== sessionMenu)
                    ancestor = ancestor.parent;
                if (!ancestor)
                    return;
                scroll.stop();
                const inset = Math.min(fade.revealInset, Math.max(0, (height - item.height) / 2));
                const top = item.mapToItem(commands, 0, 0).y - inset;
                const bottom = top + item.height + 2 * inset;
                if (top < contentY || item.height > height)
                    contentY = Math.max(0, top);
                else if (bottom > contentY + height)
                    contentY = Math.min(contentHeight, bottom) - height;
            }
            Column {
                id: commands
                x: sessionDropdown.contentInset
                width: Math.max(0, viewport.width - 2 * x)
                spacing: Style.spaceRelated
                Text {
                    objectName: "sessionIdentity"
                    width: parent.width
                    visible: text.length > 0
                    text: root.identity
                    font.family: root.font.family
                    textFormat: Text.PlainText
                    color: root.adwaita?.secondary ?? PopupStyle.secondary
                    font.pixelSize: Style.secondarySize
                    elide: Text.ElideRight
                }
                SessionMenu {
                    id: sessionMenu
                    adwaita: root.adwaita
                    width: parent.width
                    visible: !!root.sessionController && sessionDropdown.visible
                    enabled: visible
                    actionsAvailable: root.sessionAvailable
                    confirmationHost: root.sessionConfirmation
                    confirmationScreen: root.sessionScreen
                    compact: true
                    controller: root.sessionController ?? ({ rows: [], busy: false, errorText: "" })
                    animationsEnabled: root.animationsEnabled
                    onConfirmationAccepted: root.closePopupRequested()
                }
            }
        }
    }

    TextMetrics {
        id: valueMetrics
        font.family: root.font.family
        font.pixelSize: Style.primarySize
        text: "100%"
    }
    Binding {
        target: root.stats
        property: "active"
        value: root.popupOpen && root.visible && root.systemExpanded
        when: root.stats !== null
    }
    component Divider: Rectangle {
        width: parent.width
        height: 1
        color: root.adwaita?.separator ?? PopupStyle.popupEdge
    }
    component Feedback: SelectableLabel {
        width: parent.width
        visible: text.length > 0
        textFormat: Text.PlainText
        font.pixelSize: Style.quietSize
        color: root.adwaita?.error ?? PopupStyle.error
        wrapMode: Text.Wrap
    }

    contentItem: Column {
        id: contents
        spacing: Style.spaceRelated
        Timer {
            // Backlight sysfs files don't reliably notify FileView of key changes.
            interval: 200
            repeat: true
            triggeredOnStart: true
            running: root.popupOpen && root.visible && !!root.brightness?.device && !brightnessSlider.pressed
            onTriggered: root.brightness?.refresh()
        }

        AdwaitaGroup {
            id: display
            adwaita: root.adwaita
            objectName: "controlsBrightness"
            visible: root.brightness?.available === true
            spacing: Style.spaceAttached
            RowLayout {
                objectName: "brightnessRow"
                width: parent.width
                height: Style.popupTrailingActionWidth
                spacing: Style.spaceAttached
                SchemeIcon {
                    objectName: "brightnessIcon"
                    dark: false
                    color: root.adwaita?.foreground ?? PopupStyle.foreground
                }
                VolumeSlider {
                    id: brightnessSlider
                    objectName: "brightnessSlider"
                    Layout.fillWidth: true
                    Layout.preferredHeight: Style.popupTrailingActionWidth
                    appearance: "rounded"
                    adwaita: root.adwaita
                    animationsEnabled: root.animationsEnabled
                    value: root.brightness?.fraction ?? 0
                    Accessible.name: "Display brightness"
                    onMoved: root.brightness.set(value)
                }
                Controls.Label {
                    objectName: "brightnessLabel"
                    Layout.preferredWidth: Math.ceil(valueMetrics.advanceWidth)
                    text: Math.round(brightnessSlider.value * 100) + "%"
                    font: valueMetrics.font
                    color: root.adwaita?.foreground ?? PopupStyle.foreground
                    horizontalAlignment: Text.AlignRight
                }
            }
            Feedback { text: root.brightness?.errorText ?? "" }
        }
        Divider { visible: !root.adwaita && display.visible }
        AdwaitaGroup {
            adwaita: root.adwaita
            topPadding: adwaita ? 4 : 0
            bottomPadding: topPadding
            ControlsToggle {
                id: idle
                adwaita: root.adwaita
                objectName: "idleToggle"
                text: qsTr("Keep awake")
                description: qsTr("Pauses automatic lock and sleep.")
                value: root.inhibited
                enabled: known && !root.idleBusy
                animationsEnabled: root.animationsEnabled
                iconComponent: IdleIcon {
                    inhibited: root.inhibited
                    color: idle.textColor
                }
                onClicked: root.idleToggleRequested()
            }
            Feedback {
                objectName: "idleFeedback"
                text: [root.idleError, root.daemonStopped ? qsTr("hypridle is stopped; lock and sleep won't run") : ""].filter(Boolean).join("\n")
            }
            Divider { visible: !!root.adwaita }
            ControlsToggle {
                id: scheme
                adwaita: root.adwaita
                objectName: "colorSchemeToggle"
                text: qsTr("Dark style")
                value: root.colorScheme ? root.darkScheme : null
                animationsEnabled: root.animationsEnabled
                iconComponent: SchemeIcon {
                    dark: true
                    color: scheme.textColor
                }
                // Some clients ignore "default" as it expresses no preference.
                onClicked: root.colorSchemeService.set(root.darkScheme ? "prefer-light" : "prefer-dark")
            }
            Feedback { text: root.colorSchemeService?.errorText ?? "" }
        }
        Divider { visible: !root.adwaita }
        Item {
            objectName: "controlsFooter"
            width: parent.width
            height: Math.max(systemEntry.implicitHeight, actions.height)

            PopupDetailCommand {
                id: systemEntry
                adwaita: root.adwaita
                objectName: "systemEntry"
                anchors.verticalCenter: parent.verticalCenter
                // Lower the text and chevron together toward the power glyph's lower ink edge.
                anchors.verticalCenterOffset: root.adwaita ? 2 : 0
                width: Math.min(implicitWidth, Math.max(0, actions.x - Style.innerInset))
                tier: "quiet"
                horizontalAlignment: Text.AlignLeft
                font.pixelSize: Style.secondarySize
                text: root.statsSummary
                label.wrapMode: Text.NoWrap
                label.elide: Text.ElideRight
                label.color: hovered || visualFocus ? textColor : root.adwaita?.secondary ?? PopupStyle.secondary
                enabled: !!root.stats || root.weather?.available === true
                disclosure: true
                expanded: root.systemExpanded
                trailingComponent: UtilityIcon {
                    kind: root.systemExpanded ? "up" : "down"
                    color: systemEntry.label.color
                }
                animationsEnabled: root.animationsEnabled
                Accessible.description: root.systemExpanded ? qsTr("Collapse system readings") : qsTr("Expand system readings")
                onClicked: root.systemExpanded = !root.systemExpanded
            }
            Row {
                id: actions
                anchors.right: parent.right
                anchors.rightMargin: -session.inkInsetEnd
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.spaceAttached
                PopupIconButton {
                    id: notifications
                    adwaita: root.adwaita
                    visible: root.showNotifications
                    objectName: "notificationsEntry"
                    name: "Notifications" + (root.missedNotifications > 0 ? ", " + root.missedNotifications + " missed" : "")
                    description: typeof root.dndEnabled === "boolean" ? "Right-click: Do not disturb " + (root.dndEnabled ? "on" : "off") : "Do not disturb status unknown"
                    animationsEnabled: root.animationsEnabled
                    tooltipHost: root.popupHost
                    iconComponent: BarAttentionDot {
                        implicitWidth: 16
                        implicitHeight: 16
                        inkBox: historyBell.bellInkBounds
                        active: root.missedNotifications > 0
                        CustomIcon {
                            id: historyBell
                            anchors.fill: parent
                            kind: root.dndEnabled === true ? "bell-off" : "bell"
                            color: notifications.textColor
                        }
                    }
                    onKeyboardActivated: focusReason = Qt.TabFocusReason
                    onClicked: root.notificationsRequested(visualFocus)
                    Keys.onMenuPressed: root.dndToggleRequested()
                    TapHandler {
                        acceptedButtons: Qt.RightButton
                        onTapped: root.dndToggleRequested()
                    }
                }
                PopupIconButton {
                    id: session
                    adwaita: root.adwaita
                    objectName: "sessionEntry"
                    name: qsTr("Session")
                    description: qsTr("Opens session actions")
                    enabled: root.sessionAvailable && !!root.sessionController
                    animationsEnabled: root.animationsEnabled
                    tooltipHost: root.popupHost
                    tooltipSuppressed: sessionDropdown.visible
                    iconInkInsetEnd: 1.25
                    iconComponent: CustomIcon {
                        objectName: "sessionEntryGlyph"
                        kind: "power"
                        color: session.textColor
                        transform: Translate { y: 0.75 }
                    }
                    onKeyboardActivated: focusReason = Qt.TabFocusReason
                    onClicked: {
                        sessionDropdown.keyboardOpening = visualFocus;
                        sessionDropdown.visible ? sessionDropdown.close() : sessionDropdown.open();
                    }
                }
            }
        }
        ExpandingSection {
            objectName: "systemSection"
            width: parent.width
            expanded: root.systemExpanded
            animationsEnabled: root.animationsEnabled && root.popupOpen && !root.resetting
            focusTarget: systemEntry
            spacing: Style.spaceRelated
            Text {
                objectName: "controlsWeather"
                width: parent.width
                visible: root.weather?.available === true
                text: visible ? Math.round(root.weather.temperature) + "° " + root.weather.condition : ""
                font.family: root.font.family
                textFormat: Text.PlainText
                font.pixelSize: Style.secondarySize
                color: root.adwaita?.secondary ?? PopupStyle.secondary
                wrapMode: Text.Wrap
            }
            SystemMenu {
                adwaita: root.adwaita
                objectName: "systemReadings"
                width: parent.width
                visible: !!root.stats
                stats: root.stats
                popupHost: root.popupHost
                animationsEnabled: root.animationsEnabled
                active: root.popupOpen && root.visible && root.systemExpanded && !!root.stats
            }
        }
    }
}

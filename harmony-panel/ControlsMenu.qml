pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import QtQuick.Layouts
import "components"
import "components/PanelStyle.js" as Style

Controls.Control {
    id: root
    property bool animationsEnabled: true
    property Item popupHost: null
    property var brightness: null
    property var stats: null
    property bool popupOpen: true
    property bool systemExpanded: false
    readonly property real frameBottomPadding: Style.popupFooterInset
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
    readonly property string identity: [userName, hostName].filter(Boolean).join(" · ") || qsTr("System")
    signal sessionRequested(bool keyboard)
    signal notificationsRequested(bool keyboard)
    signal dndToggleRequested
    signal idleToggleRequested

    implicitWidth: Style.contentWidth
    implicitHeight: contents.implicitHeight
    padding: 0

    function reset() {
        resetting = true;
        systemExpanded = false;
        resetting = false;
        forceActiveFocus();
        brightness?.refresh();
    }
    function handleEscape() {
        if (!systemExpanded)
            return false;
        systemExpanded = false;
        systemEntry.forceActiveFocus(Qt.TabFocusReason);
        return true;
    }

    TextMetrics {
        id: valueMetrics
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
        color: PopupStyle.popupEdge
    }
    component Feedback: SelectableLabel {
        width: parent.width
        visible: text.length > 0
        textFormat: Text.PlainText
        font.pixelSize: Style.quietSize
        color: PopupStyle.error
        wrapMode: Text.Wrap
    }

    contentItem: Column {
        id: contents
        spacing: Style.spaceRelated
        Column {
            id: display
            objectName: "controlsBrightness"
            width: parent.width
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
                    color: PopupStyle.foreground
                }
                VolumeSlider {
                    id: brightnessSlider
                    objectName: "brightnessSlider"
                    Layout.fillWidth: true
                    Layout.preferredHeight: Style.popupTrailingActionWidth
                    appearance: "rounded"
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
                    color: PopupStyle.foreground
                    horizontalAlignment: Text.AlignRight
                }
            }
            Feedback { text: root.brightness?.errorText ?? "" }
        }
        Divider { visible: display.visible }
        Column {
            width: parent.width
            ControlsToggle {
                id: idle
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
            ControlsToggle {
                id: scheme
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
        Divider {}
        Item {
            objectName: "controlsFooter"
            width: parent.width
            height: Math.max(systemEntry.implicitHeight, actions.height)

            PopupDetailCommand {
                id: systemEntry
                objectName: "systemEntry"
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, Math.max(0, actions.x - Style.innerInset))
                tier: "quiet"
                horizontalAlignment: Text.AlignLeft
                font.pixelSize: Style.secondarySize
                text: root.identity
                label.wrapMode: Text.NoWrap
                label.elide: Text.ElideRight
                label.color: hovered || visualFocus ? textColor : PopupStyle.secondary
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
            PopupTooltip {
                target: systemEntry
                host: root.popupHost ?? systemEntry.Controls.Overlay.overlay
                text: root.identity
                textElided: systemEntry.label.truncated
                animationsEnabled: root.animationsEnabled
            }
            Row {
                id: actions
                anchors.right: parent.right
                anchors.rightMargin: -session.inkInsetEnd
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.spaceAttached
                PopupIconButton {
                    id: notifications
                    visible: root.showNotifications
                    objectName: "notificationsEntry"
                    name: "Notifications" + (root.missedNotifications > 0 ? ", " + root.missedNotifications + " missed" : "")
                    description: "Right-click: Do not disturb " + (root.dndEnabled === true ? "on" : "off")
                    animationsEnabled: root.animationsEnabled
                    tooltipHost: root.popupHost
                    iconComponent: BarAttentionDot {
                        implicitWidth: 16
                        implicitHeight: 16
                        inkBox: Qt.rect(1.25, 2 * 16 / 24 - 0.75, 13.5, 20 * 16 / 24 + 1.5)
                        active: root.missedNotifications > 0
                        CustomIcon {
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
                    objectName: "sessionEntry"
                    name: qsTr("Session")
                    description: qsTr("Opens a dialog")
                    animationsEnabled: root.animationsEnabled
                    tooltipHost: root.popupHost
                    iconInkInsetEnd: 1.25
                    iconComponent: CustomIcon {
                        objectName: "sessionEntryGlyph"
                        kind: "power"
                        color: session.textColor
                        transform: Translate { y: 0.75 }
                    }
                    onKeyboardActivated: focusReason = Qt.TabFocusReason
                    onClicked: root.sessionRequested(visualFocus)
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
                textFormat: Text.PlainText
                font.pixelSize: Style.secondarySize
                color: PopupStyle.secondary
                wrapMode: Text.Wrap
            }
            SystemMenu {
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

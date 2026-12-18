pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import QtQuick.Layouts
import "components"
import "components/PanelStyle.js" as Style

// Controls: the machine, with notifications (right-click: Do not disturb)
// and power in the header; Keep awake, Do not disturb and Dark style toggles;
// display brightness; weather and an expandable system readout.
Controls.Control {
    id: root
    property bool animationsEnabled: true
    property real cornerScale: PopupStyle.cornerScale
    readonly property real popupRadius: Style.popupOuterRadius * cornerScale
    property Item popupHost: null
    property var brightness: null
    property var stats: null
    property bool popupOpen: true
    property bool systemExpanded: false
    property bool resetting: false
    property var weather: null
    property var notificationController: null
    property var dndEnabled: null
    property var inhibited: null
    property bool dndBusy: false
    property bool dndOwnChange: false
    property bool idleBusy: false
    property bool idleOwnChange: false
    property bool schemeOwnChange: false
    property string dndError: ""
    property string idleError: ""
    property bool daemonStopped: false
    property bool soundSyncFailed: false
    readonly property int missedNotifications: notificationController?.ready === true ? notificationController.unseen : 0
    property string userName: ""
    property string hostName: ""
    property var colorSchemeService: null
    readonly property string colorScheme: colorSchemeService ? colorSchemeService.shown ?? colorSchemeService.scheme : ""
    readonly property string schemeError: colorSchemeService?.errorText ?? ""
    readonly property bool darkScheme: colorScheme === "prefer-dark"
    signal sessionRequested(bool keyboard)
    signal notificationsRequested(bool keyboard)
    signal dndToggleRequested
    signal idleToggleRequested
    // Narrower than the shared 328px: three toggles and a slider need no more.
    implicitWidth: 248
    readonly property real popupWidth: implicitWidth + 2 * Style.outerInset
    implicitHeight: contents.implicitHeight
    padding: 0

    function reset() {
        resetting = true;
        systemExpanded = false;
        resetting = false;
        root.forceActiveFocus();
        if (brightness)
            brightness.refresh();
    }
    function handleEscape() {
        if (!systemExpanded)
            return false;
        systemExpanded = false;
        systemEntry.forceActiveFocus(Qt.TabFocusReason);
        return true;
    }
    function toggleScheme() {
        if (!colorScheme)
            return;
        schemeOwnChange = true;
        // Explicit prefer-light: some clients (Ghostty) ignore "default" (no preference).
        colorSchemeService.set(darkScheme ? "prefer-light" : "prefer-dark");
        schemeOwnChange = false;
    }
    TextMetrics {
        id: valueMetrics
        font.pixelSize: Style.primarySize
        // The widest value: the readout column keeps this width at every value.
        text: "100%"
    }
    TextMetrics {
        id: brightnessInk
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 18
        text: String.fromCodePoint(0xf00e0)
    }
    function percent(value) {
        return Number.isFinite(value) && value >= 0 ? Math.round(value * 100) + "%" : "—";
    }

    // Stats are sampled only while this menu is shown.
    Binding {
        target: root.stats
        property: "active"
        value: root.popupOpen && root.visible
        when: root.stats !== null
    }
    contentItem: Column {
        id: contents
        spacing: Style.popupGroupSpacing
        CompactPopupTitle {
            id: header
            objectName: "controlsHeader"
            nativeIcon: false
            width: parent.width
            title: root.hostName || root.userName
            status: root.hostName ? root.userName : ""
            iconComponent: Component {
                ControlsIcon {
                    objectName: "controlsMark"
                    color: PopupStyle.foreground
                }
            }
            trailingComponent: Component {
                Row {
                    readonly property real inkInsetEnd: session.inkInsetEnd
                    spacing: Style.spaceAttached
                    PopupIconButton {
                        id: notifications
                        objectName: "notificationsEntry"
                        name: "Notifications" + (root.missedNotifications > 0 ? ", " + root.missedNotifications + " missed" : "")
                        description: "Right-click: Do not disturb " + (root.dndEnabled === true ? "on" : "off")
                        activeFocusOnTab: true
                        animationsEnabled: root.animationsEnabled
                        tooltipHost: root.popupHost
                        // A slashed bell while Do not disturb is on.
                        iconComponent: BarAttentionDot {
                            objectName: "bellAttention"
                            implicitWidth: 16
                            implicitHeight: 16
                            inkBox: Qt.rect(1.25, 2 * 16 / 24 - 0.75, 13.5, 20 * 16 / 24 + 1.5)
                            active: root.missedNotifications > 0
                            CustomIcon {
                                objectName: "notificationsEntryGlyph"
                                anchors.fill: parent
                                kind: root.dndEnabled === true ? "bell-off" : "bell"
                                color: notifications.textColor
                            }
                        }
                        onKeyboardActivated: notifications.focusReason = Qt.TabFocusReason
                        onClicked: root.notificationsRequested(notifications.visualFocus)
                        Keys.onMenuPressed: root.dndToggleRequested()
                        TapHandler {
                            acceptedButtons: Qt.RightButton
                            onTapped: root.dndToggleRequested()
                        }
                    }
                    PopupIconButton {
                        id: session
                        objectName: "sessionEntry"
                        name: "Session"
                        description: "Opens a dialog"
                        activeFocusOnTab: true
                        animationsEnabled: root.animationsEnabled
                        tooltipHost: root.popupHost
                        iconInkInsetEnd: 1.25
                        iconComponent: CustomIcon {
                            objectName: "sessionEntryGlyph"
                            kind: "power"
                            color: session.textColor
                            // The glyph's ink sits 0.75px above its box center;
                            // center it on the bell beside it, here only.
                            transform: Translate {
                                y: 0.75
                            }
                        }
                        onKeyboardActivated: session.focusReason = Qt.TabFocusReason
                        onClicked: root.sessionRequested(session.visualFocus)
                    }
                }
            }
        }
        Row {
            objectName: "controlsToggles"
            anchors.horizontalCenter: parent.horizontalCenter
            // Centered with a modest inset: wider apart than a cluster, short of the edges.
            spacing: 40
            readonly property real cell: 48
            ControlsToggle {
                id: idle
                objectName: "idleToggle"
                width: parent.cell
                labelVisible: false
                text: "Keep awake"
                modeEnabled: root.inhibited
                busy: root.idleBusy
                ownChange: root.idleOwnChange
                animationsEnabled: root.animationsEnabled
                tile.Accessible.description: tile.statusText + ". Pauses automatic lock and sleep."
                iconComponent: IdleIcon {
                    inhibited: root.inhibited
                    animationsEnabled: root.animationsEnabled
                    color: idle.foregroundColor
                }
                onClicked: {
                    root.idleOwnChange = true;
                    root.idleToggleRequested();
                    root.idleOwnChange = false;
                }
            }
            ControlsToggle {
                id: dnd
                objectName: "dndToggle"
                width: parent.cell
                labelVisible: false
                text: "Do not disturb"
                modeEnabled: root.dndEnabled
                // DND accepts new intent while its previous write settles.
                ownChange: root.dndOwnChange
                animationsEnabled: root.animationsEnabled
                iconComponent: DndIcon {
                    dndEnabled: root.dndEnabled
                    animationsEnabled: root.animationsEnabled
                    color: dnd.foregroundColor
                }
                onClicked: root.dndToggleRequested()
            }
            ControlsToggle {
                id: scheme
                objectName: "colorSchemeToggle"
                width: parent.cell
                labelVisible: false
                text: "Dark style"
                modeEnabled: root.colorScheme.length > 0 ? root.darkScheme : null
                ownChange: root.schemeOwnChange
                animationsEnabled: root.animationsEnabled
                iconComponent: SchemeIcon {
                    dark: root.colorScheme.length > 0 ? root.darkScheme : null
                    color: scheme.foregroundColor
                }
                onClicked: root.toggleScheme()
            }
        }
        SelectableLabel {
            objectName: "controlsError"
            width: parent.width
            visible: text.length > 0
            text: [root.dndError ? "Do not disturb: " + root.dndError : "", root.idleError ? "Keep awake: " + root.idleError : "", root.daemonStopped ? "Keep awake: hypridle is stopped; lock and sleep won't run" : "", root.soundSyncFailed ? "Do not disturb: Notification sounds not muted" : "", root.schemeError ? "Dark style: " + root.schemeError : ""].filter(Boolean).join("\n")
            textFormat: Text.PlainText
            font.pixelSize: Style.secondarySize
            color: PopupStyle.error
            wrapMode: Text.Wrap
        }
        Column {
            objectName: "controlsBrightness"
            width: parent.width
            visible: !!root.brightness && root.brightness.available
            spacing: Style.spaceAttached
            RowLayout {
                objectName: "brightnessRow"
                width: parent.width
                height: Style.popupTrailingActionWidth
                // Track starts half a thumb inside the slider bounds.
                spacing: brightnessSlider.rounded ? 0 : brightnessSlider.filled ? Style.compactSpacing : Style.smallSpacing
                Text {
                    objectName: "brightnessIcon"
                    // Same 32px slot as the Audio mute target; ink starts at the edge.
                    Layout.preferredWidth: Style.popupTrailingActionWidth
                    Layout.preferredHeight: Style.popupTrailingActionWidth
                    Layout.leftMargin: -(Style.popupTrailingActionWidth - brightnessInk.tightBoundingRect.width) / 2
                    text: brightnessInk.text
                    font: brightnessInk.font
                    color: PopupStyle.foreground
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                VolumeSlider {
                    id: brightnessSlider
                    objectName: "brightnessSlider"
                    Layout.fillWidth: true
                    Layout.preferredHeight: Style.popupTrailingActionWidth
                    appearance: "rounded"
                    animationsEnabled: root.animationsEnabled
                    value: root.brightness ? root.brightness.fraction : 0
                    Accessible.name: "Display brightness"
                    onMoved: root.brightness.set(value)
                }
                Controls.Label {
                    objectName: "brightnessLabel"
                    Layout.preferredWidth: Math.ceil(valueMetrics.advanceWidth)
                    text: root.percent(brightnessSlider.value)
                    font: valueMetrics.font
                    color: PopupStyle.foreground
                    horizontalAlignment: Text.AlignLeft
                }
            }
            Text {
                visible: text.length > 0
                width: parent.width
                text: root.brightness ? root.brightness.errorText : ""
                font.pixelSize: Style.quietSize
                color: PopupStyle.error
            }
        }
        Column {
            width: parent.width
            spacing: Style.spacing
            Rectangle {
                objectName: "controlsEntrySeparator"
                width: parent.width
                height: 1
                color: PopupStyle.popupEdge
            }
            Item {
                objectName: "controlsFooter"
                width: parent.width
                height: footerHeader.height + systemSection.height
                Item {
                    id: footerHeader
                    width: parent.width
                    height: Math.max(weatherRow.implicitHeight, systemEntry.implicitHeight)
                    Row {
                        id: weatherRow
                        objectName: "controlsWeather"
                        visible: !!root.weather && root.weather.available
                        spacing: Style.spaceAttached + 2
                        anchors.verticalCenter: parent.verticalCenter
                        Text {
                            text: root.weather ? String.fromCodePoint(root.weather.glyph) : ""
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 16
                            color: PopupStyle.secondary
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: root.weather && root.weather.available ? Math.round(root.weather.temperature) + "° " + root.weather.condition : ""
                            font.pixelSize: Style.secondarySize
                            color: PopupStyle.secondary
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                    PopupDetailCommand {
                        id: systemEntry
                        objectName: "systemEntry"
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !!root.stats
                        tier: "quiet"
                        font.pixelSize: Style.secondarySize
                        text: "CPU " + root.percent(root.stats ? root.stats.cpu : NaN) + (root.stats && Number.isFinite(root.stats.temperature) ? " · " + Math.round(root.stats.temperature) + "°" : "")
                        disclosure: true
                        expanded: root.systemExpanded
                        trailingComponent: UtilityIcon {
                            kind: root.systemExpanded ? "up" : "down"
                            color: systemEntry.textColor
                        }
                        animationsEnabled: root.animationsEnabled
                        Accessible.name: "System"
                        Accessible.description: root.systemExpanded ? "Collapse system stats" : "Expand system stats"
                        onKeyboardActivated: focusReason = Qt.TabFocusReason
                        onClicked: root.systemExpanded = !root.systemExpanded
                    }
                }
                ExpandingSection {
                    id: systemSection
                    objectName: "systemSection"
                    y: footerHeader.height
                    width: parent.width
                    expanded: root.systemExpanded
                    animationsEnabled: root.animationsEnabled && root.popupOpen && !root.resetting
                    focusTarget: systemEntry
                    // Animate the section's own gap too; the footer never moves.
                    Item {
                        width: parent.width
                        height: Style.popupGroupSpacing
                    }
                    SystemMenu {
                        objectName: "systemReadings"
                        width: parent.width
                        stats: root.stats
                        popupHost: root.popupHost
                        animationsEnabled: root.animationsEnabled
                        active: root.popupOpen && root.visible && root.systemExpanded
                        onUptimeRequested: {
                            if (root.stats && typeof root.stats.refreshUptime === "function")
                                root.stats.refreshUptime();
                        }
                    }
                }
            }
        }
    }
}

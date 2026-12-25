pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "components"
import "components/PanelStyle.js" as Style
import "purePowerProfiles.js" as Profiles
import "BatteryPresentation.js" as Presentation

Controls.Control {
    id: root
    font.family: PopupStyle.fontFamily

    property var adwaita: null
    readonly property int frameContentPadding: adwaita ? 18 : Style.outerInset
    property var lines: []
    property var batteryState: null
    property bool firstRead: false
    PopupPending {
        id: observation
        pending: root.visible && root.firstRead
        delay.interval: 1000
    }
    property var profiles: []
    property string activeProfile: ""
    property bool animationsEnabled: true
    property real cornerScale: PopupStyle.cornerScale
    readonly property real popupRadius: Style.popupOuterRadius * cornerScale
    property alias profilesExpanded: profileSelector.dropdown.visible
    property Item popupHost: Controls.Overlay.overlay
    readonly property Item dropdownSurface: profileSelector.dropdownSurface
    readonly property alias profileDropdown: profileSelector.dropdown
    readonly property var presentation: Presentation.view(lines)
    readonly property bool known: presentation.title !== "Battery" && presentation.title !== "?" && (!batteryState || batteryState.available)
    readonly property var health: batteryState?.health
    readonly property string healthText: qsTr("Battery health %1%").arg(Math.round((health || 0) * 100))
    signal profileRequested(string profile)
    implicitWidth: Style.contentWidth
    implicitHeight: contents.implicitHeight
    padding: 0

    function reset() {
        closeDropdown();
        root.forceActiveFocus();
    }

    function closeDropdown() {
        profileSelector.closeDropdown();
    }

    function escapeText(text) {
        return text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    }

    component ChargeIcon: BatteryIcon {
        implicitWidth: 26
        implicitHeight: 18
        available: root.batteryState?.available ?? false
        percentage: root.batteryState?.percentage ?? 0
        charging: root.batteryState?.charging ?? false
        holding: root.batteryState?.holding === true
        color: root.adwaita?.foreground ?? PopupStyle.foreground
        // Semantic fills (charging, low) keep their color.
        fillColor: root.batteryState && (root.batteryState.charging || root.batteryState.warning) && root.batteryState.fillColor ? root.batteryState.fillColor : color
    }

    contentItem: Column {
        id: contents

        spacing: Style.spaceGroup
        CompactPopupTitle {
            objectName: "popupHeader"
            visible: !root.adwaita
            width: parent.width
            title: root.known ? root.presentation.title + (root.presentation.subtitle ? " · " + root.presentation.subtitle : "") : "Battery"
            status: root.firstRead ? "" : root.known ? root.presentation.estimate : "Unknown"
            trailingComponent: root.firstRead ? waiting : null
            Component {
                id: waiting
                PopupWaitingMark {
                    visible: observation.marked
                    color: PopupStyle.secondary
                }
            }
            iconComponent: Component { ChargeIcon {} }
        }
        Item {
            visible: !!root.adwaita
            width: parent.width
            height: Math.max(chargeIcon.height, reading.height)
            ChargeIcon {
                id: chargeIcon
                x: 6
                y: Math.round((chargeLine.font.pixelSize + 6 - height) / 2)
                width: implicitWidth
                height: implicitHeight
            }
            Column {
                id: reading
                x: chargeIcon.x + chargeIcon.width + 12
                width: Math.max(0, parent.width - x - (waitingMark.visible ? 26 : 6))
                spacing: 3
                Text {
                    id: chargeLine
                    objectName: "batteryReading"
                    width: parent.width
                    textFormat: Text.StyledText
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    font.family: root.font.family
                    font.pixelSize: Style.contentSize
                    color: root.adwaita?.foreground ?? PopupStyle.foreground
                    text: {
                        const title = root.known ? root.presentation.title : qsTr("Battery");
                        const state = root.firstRead ? "" : root.known ? root.presentation.subtitle : qsTr("Unknown");
                        const estimate = root.known && !root.firstRead ? root.presentation.estimate : "";
                        const muted = root.adwaita?.secondary ?? PopupStyle.secondary;
                        return `<b>${root.escapeText(title)}</b>`
                            + (state ? ` · ${root.escapeText(state)}` : "")
                            + (estimate ? ` <font color="${muted}">·&nbsp;${root.escapeText(estimate).replace(/ /g, "&nbsp;")}</font>` : "");
                    }
                }
                Text {
                    visible: root.health !== null && root.health !== undefined
                    text: root.healthText
                    color: root.adwaita?.secondary ?? PopupStyle.secondary
                    font.family: root.font.family
                    font.pixelSize: Style.secondarySize
                }
            }
            PopupWaitingMark {
                id: waitingMark
                visible: observation.marked
                anchors.right: parent.right
                width: implicitWidth
                height: implicitHeight
                y: Math.round((chargeLine.font.pixelSize + 6 - height) / 2)
                color: root.adwaita?.secondary ?? PopupStyle.secondary
            }
        }
        PopupSelector {
            id: profileSelector

            objectName: "powerModeSelector"
            adwaita: root.adwaita
            fullWidthRow: true
            width: parent.width
            visible: root.profiles.length > 0
            label: "Power mode"
            model: root.profiles.map(profile => ({
                        profile: profile,
                        label: Profiles.label(profile)
                    }))
            identityRole: "profile"
            currentIndex: root.profiles.indexOf(root.activeProfile)
            displayText: root.activeProfile ? Profiles.label(root.activeProfile) : "\u2014"
            commit: "request"
            popupHost: root.popupHost
            font.family: root.font.family
            cornerScale: root.cornerScale
            animationsEnabled: root.animationsEnabled
            onChosen: index => root.profileRequested(root.profiles[index])
        }
        Text {
            objectName: "batteryHealth"
            width: parent.width
            visible: !root.adwaita && root.health !== null && root.health !== undefined
            horizontalAlignment: Text.AlignRight
            // Optical inset: text against the select's hard edge reads as overhanging.
            rightPadding: Style.spaceAttached
            text: root.healthText
            color: PopupStyle.secondary
            font.family: root.font.family
            font.pixelSize: Style.secondarySize
        }
    }
}

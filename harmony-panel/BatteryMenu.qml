pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "components"
import "components/PanelStyle.js" as Style
import "purePowerProfiles.js" as Profiles
import "BatteryPresentation.js" as Presentation

Controls.Control {
    id: root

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

    contentItem: Column {
        id: contents

        spacing: Style.spaceGroup
        CompactPopupTitle {
            readonly property bool known: root.presentation.title !== "Battery" && root.presentation.title !== "?" && (!root.batteryState || root.batteryState.available)
            objectName: "popupHeader"
            width: parent.width
            title: known ? root.presentation.title + (root.presentation.subtitle ? " · " + root.presentation.subtitle : "") : "Battery"
            status: root.firstRead ? "" : known ? root.presentation.estimate : "Unknown"
            trailingComponent: root.firstRead ? waiting : null
            Component {
                id: waiting
                PopupWaitingMark {
                    visible: observation.marked
                    color: PopupStyle.secondary
                }
            }
            iconComponent: Component {
                BatteryIcon {
                    implicitWidth: 26
                    implicitHeight: 18
                    available: root.batteryState ? root.batteryState.available : false
                    percentage: root.batteryState && root.batteryState.percentage !== null ? root.batteryState.percentage : 0
                    charging: root.batteryState ? root.batteryState.charging : false
                    holding: root.batteryState ? root.batteryState.holding === true : false
                    color: PopupStyle.foreground
                    // Semantic fills (charging, low) keep their color; a plain charge follows the text.
                    fillColor: root.batteryState && (root.batteryState.charging || root.batteryState.warning) && root.batteryState.fillColor ? root.batteryState.fillColor : color
                }
            }
        }
        PopupSelector {
            id: profileSelector

            objectName: "powerModeSelector"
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
            readonly property var health: root.batteryState ? root.batteryState.health : null
            objectName: "batteryHealth"
            width: parent.width
            visible: health !== null && health !== undefined
            horizontalAlignment: Text.AlignRight
            // Optical inset: text against the select's hard edge reads as overhanging.
            rightPadding: Style.spaceAttached
            text: "Battery health " + Math.round((health || 0) * 100) + "%"
            color: PopupStyle.secondary
            font.family: root.font.family
            font.pixelSize: Style.secondarySize
        }
    }
}

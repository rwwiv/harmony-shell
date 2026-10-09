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
    property var profiles: []
    property string activeProfile: ""
    property string iconProfile: "ripple"
    property bool animationsEnabled: true
    property real cornerScale: PopupStyle.cornerScale
    readonly property real popupRadius: Style.popupOuterRadius * cornerScale
    property alias profilesExpanded: profilePopup.visible
    property Item popupHost: Controls.Overlay.overlay
    readonly property Item dropdownSurface: profilePopup.surface
    readonly property alias profileDropdown: profilePopup
    readonly property var presentation: Presentation.view(lines)
    signal profileRequested(string profile)
    implicitWidth: Style.contentWidth
    implicitHeight: contents.implicitHeight
    padding: 0

    function reset() {
        profilesExpanded = false;
        root.forceActiveFocus();
    }

    onProfilesChanged: {
        if (!profiles.length)
            closeDropdown();
    }
    function closeDropdown() {
        profilePopup.close();
    }

    ChoiceDropdown {
        id: profilePopup
        objectName: "profileDropdown"
        trigger: profileButton
        host: root.popupHost
        font: root.font
        animationsEnabled: root.animationsEnabled
        cornerScale: root.cornerScale
        onOpened: {
            profileList.keyboardMode = profileButton.visualFocus;
            profileList.currentIndex = Math.max(0, root.profiles.indexOf(root.activeProfile));
            profileList.positionViewAtIndex(profileList.currentIndex, ListView.Contain);
            profileList.forceActiveFocus(Qt.PopupFocusReason);
        }
        list: PopupChoiceList {
            id: profileList
            objectName: "profileList"
            choiceCount: root.profiles.length
            model: root.profiles
            keyNavigationEnabled: true
            keyNavigationWraps: true
            Keys.onPressed: event => {
                profileList.keyboardMode = true;
                event.accepted = false;
            }
            Keys.onReturnPressed: event => {
                if (!event.isAutoRepeat)
                    chooseCurrent();
            }
            Keys.onEnterPressed: event => {
                if (!event.isAutoRepeat)
                    chooseCurrent();
            }
            Keys.onSpacePressed: event => event.accepted = true
            Keys.onReleased: event => {
                if (event.key === Qt.Key_Space && !event.isAutoRepeat) {
                    chooseCurrent();
                    event.accepted = true;
                }
            }
            Keys.onTabPressed: {
                profileList.keyboardMode = true;
                incrementCurrentIndex();
            }
            Keys.onBacktabPressed: {
                profileList.keyboardMode = true;
                decrementCurrentIndex();
            }
            Keys.onDownPressed: {
                profileList.keyboardMode = true;
                incrementCurrentIndex();
            }
            Keys.onUpPressed: {
                profileList.keyboardMode = true;
                decrementCurrentIndex();
            }
            Keys.onEscapePressed: {
                closeWithFocus(Qt.TabFocusReason);
            }
            function closeWithFocus(reason) {
                profilePopup.close();
                // Qt restores popup focus after dispatching the closing event.
                Qt.callLater(() => {
                    if (profileButton.activeFocus && !profilePopup.visible) {
                        root.forceActiveFocus(reason);
                        profileButton.forceActiveFocus(reason);
                    }
                });
            }
            function chooseCurrent() {
                if (currentIndex >= 0 && currentIndex < root.profiles.length)
                    choose(root.profiles[currentIndex], Qt.TabFocusReason);
            }
            function choose(profile, reason) {
                root.profileRequested(profile);
                closeWithFocus(reason);
            }
            delegate: PopupChoiceRow {
                id: choice
                animationsEnabled: root.animationsEnabled
                required property int index
                required property string modelData
                objectName: "profile-" + modelData
                width: profileList.width
                cornerScale: root.cornerScale
                Keys.forwardTo: [profileList]
                text: Profiles.label(modelData)
                readonly property bool selected: root.activeProfile === modelData
                selectionMarked: selected
                keyboardHighlighted: profileList.keyboardMode && profileList.currentIndex === index
                Accessible.name: text + (selected ? ", active" : "")
                onClicked: profileList.choose(modelData, Qt.MouseFocusReason)
            }
        }
    }

    contentItem: Column {
        id: contents
        spacing: Style.popupActionSpacing
        CompactPopupTitle {
            objectName: "popupHeader"
            width: parent.width
            title: root.presentation.title === "Battery" ? root.presentation.subtitle : root.presentation.title + (root.presentation.subtitle ? " · " + root.presentation.subtitle : "")
            subtitle: root.presentation.estimate
            iconComponent: Component {
                BatteryIcon {
                    implicitWidth: root.iconProfile === "ripple" ? 26 : 16
                    implicitHeight: 18
                    available: root.batteryState ? root.batteryState.available : false
                    percentage: root.batteryState && root.batteryState.percentage !== null ? root.batteryState.percentage : 0
                    charging: root.batteryState ? root.batteryState.charging : false
                    holding: root.batteryState ? root.batteryState.holding === true : false
                    iconProfile: root.iconProfile
                    fillColor: root.batteryState && root.batteryState.fillColor ? root.batteryState.fillColor : color
                }
            }
        }
        Column {
            width: parent.width
            spacing: Style.compactSpacing
            visible: root.profiles.length > 0
            SelectableLabel {
                objectName: "powerModeLabel"
                width: parent.width
                text: "Power mode"
                font.pixelSize: Style.secondarySize
                color: PopupStyle.secondary
            }
            PopupCommand {
                id: profileButton
                cornerScale: root.cornerScale
                animationsEnabled: root.animationsEnabled
                objectName: "powerModeToggle"
                width: parent.width
                text: root.activeProfile ? Profiles.label(root.activeProfile) : "—"
                paintRadius: Style.popupPrimaryRadius
                horizontalAlignment: Text.AlignLeft
                visible: root.profiles.length > 0
                disclosure: true
                expanded: root.profilesExpanded
                Keys.onDownPressed: profilePopup.open()
                onClicked: root.profilesExpanded = !root.profilesExpanded
                trailingComponent: Component {
                    UtilityIcon {
                        profile: root.iconProfile
                        kind: root.profilesExpanded ? "up" : "down"
                    }
                }
            }
        }
    }
}

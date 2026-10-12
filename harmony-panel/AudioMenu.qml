pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic as Controls
import QtQuick.Layouts
import "components"
import "components/PanelStyle.js" as Style
import "AudioIcons.js" as AudioIcons

Controls.Control {
    id: root
    property bool animationsEnabled: true
    property real cornerScale: PopupStyle.cornerScale
    readonly property real popupRadius: Style.popupOuterRadius * cornerScale
    property string deviceName: "Audio unavailable"
    property string iconProfile: "ripple"
    property string iconFontFamily: AudioIcons.fontFamily(iconProfile)
    property bool microphone: false
    property var dictationController: null
    property bool available: false
    property bool muted: false
    property bool ownFlip: false
    property real volume: 0
    property var devices: []
    property var streamRows: []
    property string errorText: ""
    property alias devicesExpanded: devicePopup.visible
    property Item popupHost: Controls.Overlay.overlay
    readonly property var overflow: header.loadedTrailing
    readonly property Item dropdownSurface: (overflow ? overflow.dropdownSurface : null) || dictationSettings.dropdownSurface || devicePopup.surface
    readonly property alias deviceDropdown: devicePopup
    property bool advancedExpanded: false
    // "square" and "filled" retain the previous slider treatments.
    property string sliderStyle: "rounded"
    readonly property int contentInset: Style.innerInset
    readonly property color foreground: PopupStyle.foreground
    readonly property font labelFont: deviceButton.font
    signal muteRequested
    signal volumeRequested(real volume)
    signal deviceRequested(int deviceId)
    signal streamVolumeRequested(int streamId, real volume)
    signal mixerRequested

    implicitWidth: Style.contentWidth
    implicitHeight: contents.implicitHeight
    padding: 0
    onDevicesChanged: {
        if (!devices.length)
            devicePopup.close();
    }

    function closeDropdown() {
        if (overflow)
            overflow.closeDropdown();
        devicePopup.close();
        dictationSettings.closeDropdown();
    }
    function closed() {
        closeDropdown();
    }
    function handleEscape() {
        return overflow ? overflow.handleEscape() : false;
    }

    ChoiceDropdown {
        id: devicePopup
        animationsEnabled: root.animationsEnabled
        objectName: "deviceDropdown"
        trigger: deviceButton
        host: root.popupHost
        font: root.font
        cornerScale: root.cornerScale
        onOpened: {
            if (root.overflow)
                root.overflow.closeDropdown();
            dictationSettings.closeDropdown();
            deviceList.keyboardMode = deviceButton.visualFocus;
            deviceList.currentIndex = Math.max(0, root.devices.findIndex(device => device.selected));
            deviceList.positionViewAtIndex(deviceList.currentIndex, ListView.Contain);
            deviceList.forceActiveFocus(Qt.PopupFocusReason);
        }
        list: PopupChoiceList {
            id: deviceList
            objectName: "deviceList"
            choiceCount: root.devices.length
            model: root.devices
            keyNavigationEnabled: true
            keyNavigationWraps: true
            Keys.onPressed: event => {
                deviceList.keyboardMode = true;
                event.accepted = false;
            }
            Keys.onReturnPressed: chooseCurrent()
            Keys.onEnterPressed: chooseCurrent()
            Keys.onSpacePressed: chooseCurrent()
            Keys.onTabPressed: {
                keyboardMode = true;
                incrementCurrentIndex();
            }
            Keys.onBacktabPressed: {
                keyboardMode = true;
                decrementCurrentIndex();
            }
            Keys.onDownPressed: {
                keyboardMode = true;
                incrementCurrentIndex();
            }
            Keys.onUpPressed: {
                keyboardMode = true;
                decrementCurrentIndex();
            }
            function chooseCurrent() {
                if (currentIndex >= 0 && currentIndex < root.devices.length)
                    choose(root.devices[currentIndex].id);
            }
            function choose(deviceId) {
                root.deviceRequested(deviceId);
                devicePopup.close();
                volumeSlider.forceActiveFocus(Qt.PopupFocusReason);
            }
            delegate: PopupChoiceRow {
                id: deviceRow
                animationsEnabled: root.animationsEnabled
                cornerScale: root.cornerScale
                required property int index
                required property var modelData
                Keys.onTabPressed: {
                    deviceList.incrementCurrentIndex();
                    deviceList.forceActiveFocus(Qt.TabFocusReason);
                }
                Keys.onBacktabPressed: {
                    deviceList.decrementCurrentIndex();
                    deviceList.forceActiveFocus(Qt.BacktabFocusReason);
                }
                objectName: "device-" + modelData.id
                width: deviceList.width
                text: modelData.name
                selectionMarked: modelData.selected
                keyboardHighlighted: deviceList.keyboardMode && deviceList.currentIndex === index
                Accessible.name: modelData.name + (modelData.selected ? ", current device" : "")
                onClicked: deviceList.choose(modelData.id)
            }
        }
    }

    TextMetrics {
        id: valueMetrics
        font.family: root.font.family
        font.pixelSize: Style.primarySize
        // The widest value: the readout column keeps this width at every value.
        text: "100%"
    }

    function reset() {
        closeDropdown();
        devicesExpanded = false;
        advancedExpanded = false;
        dictationSettings.reset();
        root.forceActiveFocus();
    }

    contentItem: Column {
        id: contents
        spacing: Style.popupGroupSpacing

        CompactPopupTitle {
            id: header
            objectName: "popupHeader"
            width: parent.width
            title: root.microphone ? "Microphone" : "Volume"
            subtitle: !root.available ? "Audio unavailable" : ""
            trailingComponent: Component {
                PopupOverflow {
                    objectName: "audioOverflow"
                    popupHost: root.popupHost
                    animationsEnabled: root.animationsEnabled
                    cornerScale: root.cornerScale
                    actions: [
                        {
                            text: qsTr("Mixer"),
                            objectName: "mixerButton",
                            action: function () {
                                root.closeDropdown();
                                root.mixerRequested();
                            }
                        }
                    ]
                    onDropdownSurfaceChanged: if (dropdownSurface) {
                        devicePopup.close();
                        dictationSettings.closeDropdown();
                    }
                }
            }
            iconComponent: Component {
                AudioIcon {
                    id: audioArtwork
                    profile: root.iconProfile
                    microphone: root.microphone
                    muted: root.muted
                    volume: root.volume
                    fontFamily: root.iconFontFamily
                    color: root.available ? root.foreground : PopupStyle.disabledText
                    // Lift lightweight microphone paint in native artwork units.
                    transform: Translate {
                        y: root.microphone && audioArtwork.ripple && !audioArtwork.heavy ? -0.5 : 0
                    }
                }
            }
        }

        Controls.Control {
            objectName: "audioControls"
            width: parent.width
            padding: 0
            background: null
            implicitHeight: contentItem.implicitHeight
            contentItem: Column {
                spacing: Style.popupSectionSpacing
                PopupCommand {
                    id: deviceButton
                    cornerScale: root.cornerScale
                    animationsEnabled: root.animationsEnabled
                    objectName: "deviceButton"
                    width: parent.width
                    enabled: root.devices.length > 0
                    text: root.deviceName
                    paintRadius: Style.popupPrimaryRadius
                    horizontalAlignment: Text.AlignLeft
                    label.objectName: "deviceNameLabel"
                    Accessible.name: (root.microphone ? "Input device: " : "Output device: ") + root.deviceName
                    disclosure: true
                    expanded: root.devicesExpanded
                    onClicked: root.devicesExpanded = !root.devicesExpanded
                    trailingComponent: Component {
                        UtilityIcon {
                            objectName: "deviceChevron"
                            profile: root.iconProfile
                            kind: root.devicesExpanded ? "up" : "down"
                            fontFamily: root.iconFontFamily
                            color: deviceButton.textColor
                            visible: root.devices.length > 0
                        }
                    }
                }

                RowLayout {
                    width: parent.width
                    height: 32
                    // Track starts half a thumb inside the slider bounds.
                    spacing: volumeSlider.rounded ? 0 : volumeSlider.filled ? Style.compactSpacing : Style.smallSpacing

                    PopupActionRow {
                        id: muteButton
                        animationsEnabled: root.animationsEnabled
                        objectName: "muteButton"
                        grouped: true
                        cornerRadius: Style.popupInnerRadius * root.cornerScale
                        Layout.minimumWidth: 32
                        Layout.maximumWidth: 32
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        padding: 0
                        horizontalPadding: Style.smallSpacing
                        enabled: root.available
                        Accessible.name: root.muted ? "Unmute" : "Mute"
                        Accessible.checkable: true
                        Accessible.checked: root.muted
                        onClicked: root.muteRequested()
                        contentItem: Item {
                            objectName: "muteIconLabel"
                            AudioIcon {
                                id: muteIcon
                                anchors.centerIn: parent
                                profile: root.iconProfile
                                microphone: root.microphone
                                muted: root.muted
                                volume: root.volume
                                fontFamily: root.iconFontFamily
                                color: root.available ? root.foreground : PopupStyle.disabledText
                            }
                        }
                    }
                    VolumeSlider {
                        id: volumeSlider
                        animationsEnabled: root.animationsEnabled
                        objectName: "volumeSlider"
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        enabled: root.available
                        value: root.volume
                        appearance: root.sliderStyle
                        foreground: root.muted ? PopupStyle.disabledText : root.foreground
                        muted: root.muted
                        animateMuted: root.ownFlip
                        Accessible.name: root.microphone ? "Microphone volume" : "Output volume"
                        onMoved: root.volumeRequested(value)
                    }
                    Controls.Label {
                        objectName: "volumeLabel"
                        Layout.preferredWidth: Math.ceil(valueMetrics.advanceWidth)
                        text: root.available ? Math.round(root.volume * 100) + "%" : "—"
                        font: valueMetrics.font
                        color: root.foreground
                        horizontalAlignment: Text.AlignLeft
                    }
                }
            }
        }
        DictationSettings {
            id: dictationSettings
            objectName: "dictationSettings"
            width: parent.width
            iconProfile: root.iconProfile
            iconFontFamily: root.iconFontFamily
            controller: root.microphone ? root.dictationController : null
            popupHost: root.popupHost
            animationsEnabled: root.animationsEnabled
            cornerScale: root.cornerScale
            onDropdownSurfaceChanged: if (dropdownSurface) {
                devicePopup.close();
                if (root.overflow)
                    root.overflow.closeDropdown();
            }
        }
        Column {
            width: parent.width
            spacing: Style.popupFooterSpacing
            Column {
                objectName: "audioTasks"
                width: parent.width
                spacing: 0
                PopupDetailCommand {
                    id: advancedButton
                    animationsEnabled: root.animationsEnabled
                    cornerScale: root.cornerScale
                    objectName: "advancedButton"
                    width: Math.min(implicitWidth, parent.width)
                    text: qsTr("Applications")
                    disclosure: true
                    expanded: root.advancedExpanded
                    onClicked: root.advancedExpanded = !root.advancedExpanded
                    trailingComponent: Component {
                        UtilityIcon {
                            profile: root.iconProfile
                            kind: root.advancedExpanded ? "up" : "down"
                            fontFamily: root.iconFontFamily
                            color: advancedButton.textColor
                        }
                    }
                }
                ExpandingSection {
                    animationsEnabled: root.animationsEnabled
                    objectName: "advancedReveal"
                    width: parent.width
                    expanded: root.advancedExpanded
                    focusTarget: advancedButton
                    spacing: 0
                    Item {
                        width: parent.width
                        height: Style.popupDisclosureSpacing
                    }
                    ApplicationAudio {
                        objectName: "audioApplications"
                        animationsEnabled: root.animationsEnabled
                        width: parent.width
                        cornerScale: root.cornerScale
                        framed: false
                        rows: root.streamRows
                        sliderStyle: root.sliderStyle
                        labelFont: root.labelFont
                        foreground: root.foreground
                        contentInset: 0
                        onVolumeRequested: (streamId, volume) => root.streamVolumeRequested(streamId, volume)
                    }
                }
            }
            SelectableLabel {
                objectName: "errorMessage"
                width: parent.width
                visible: root.errorText.length > 0
                topPadding: Style.popupCommandVerticalInset
                bottomPadding: Style.popupCommandVerticalInset
                text: root.errorText
                textFormat: Text.PlainText
                font.pixelSize: Style.secondarySize
                color: PopupStyle.error
                wrapMode: Text.Wrap
            }
        }
    }
}

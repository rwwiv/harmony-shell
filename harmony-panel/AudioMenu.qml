pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic as Controls
import QtQuick.Layouts
import Quickshell.Services.Pipewire
import "components"
import "components/PanelStyle.js" as Style
import "AudioStreams.js" as AudioStreams

Controls.Control {
    id: root
    font.family: PopupStyle.fontFamily
    property var adwaita: null
    property real frameFeedbackGutter: 0
    readonly property real frameBottomPadding: (showApplications || dictationSettings.present) && !streamError
        ? Style.popupFooterInset : Style.outerInset
    property bool animationsEnabled: true
    property real cornerScale: PopupStyle.cornerScale
    readonly property real popupRadius: Style.popupOuterRadius * cornerScale
    property string deviceName: "Audio unavailable"
    property bool microphone: false
    property var dictationController: null
    property var effectsController: null
    readonly property string effectsKind: microphone ? "input" : "output"
    readonly property bool effectsRunning: effectsController?.running ?? false
    readonly property var effectsPresets: effectsRunning ? effectsController.presets[effectsKind] : []
    readonly property string effectsActive: effectsRunning ? effectsController.active[effectsKind] : ""
    readonly property bool showEffects: effectsRunning && (!microphone || effectsPresets.length > 0 || !!effectsActive)
    property bool available: false
    property bool hasDefaultDevice: available
    property bool muted: false
    property bool ownFlip: false
    property real volume: 0
    property real inputLevel: 0
    property bool inputLevelKnown: false
    property var devices: []
    property var streamRows: []
    // The row models collapse both an unobserved inventory and an empty one to [].
    required property bool inventoryReady
    required property bool discovering
    readonly property bool hasDevices: inventoryReady && devices.length > 0
    readonly property bool waitingForDefault: inventoryReady && hasDefaultDevice && !available && discovering
    readonly property bool waitingForDevices: discovering && !hasDevices
    readonly property bool showDeviceRegion: discovering || hasDevices
    readonly property bool showVolume: hasDevices && available
    readonly property bool showApplications: hasDevices || streamRows.length > 0
    readonly property bool streamsReady: inventoryReady && AudioStreams.streams(Pipewire.nodes.values,
        microphone ? PwNodeType.AudioInStream : PwNodeType.AudioOutStream).every(node => node.ready)
    property bool selectingDevice: false
    property string deviceError: ""
    property string muteError: ""
    property string streamError: ""
    property alias devicesExpanded: deviceVisibility.expanded
    property Item popupHost: Controls.Overlay.overlay
    readonly property Item dropdownSurface: dictationSettings.dropdownSurface || deviceSelector.dropdownSurface || effectsSelector.dropdownSurface
    readonly property alias deviceDropdown: deviceSelector.dropdown
    readonly property alias deviceButton: deviceSelector.field
    readonly property alias deviceList: deviceSelector.choiceList
    property bool advancedExpanded: false
    // "square" and "filled" retain the previous slider treatments.
    property string sliderStyle: "rounded"
    readonly property int contentInset: Style.innerInset
    readonly property color foreground: adwaita?.foreground ?? PopupStyle.foreground
    readonly property color secondary: adwaita?.secondary ?? PopupStyle.secondary
    readonly property color disabled: adwaita?.disabled ?? PopupStyle.disabledText
    readonly property color error: adwaita?.error ?? PopupStyle.error
    readonly property font labelFont: valueMetrics.font
    signal muteRequested
    signal volumeRequested(real volume)
    signal deviceRequested(var deviceId)
    signal streamVolumeRequested(int streamId, real volume)

    implicitWidth: Style.contentWidth
    implicitHeight: contents.implicitHeight
    padding: 0
    Timer {
        id: inventoryDelay
        interval: 1000
        running: root.visible && root.discovering
    }
    onDevicesChanged: {
        if (!devices.length)
            deviceSelector.dropdown.close();
    }

    function closeDropdown() {
        deviceSelector.dropdown.close();
        effectsSelector.closeDropdown();
        dictationSettings.closeDropdown();
    }
    function closed() {
        closeDropdown();
    }
    function handleEscape() {
        return dictationSettings.handleEscape();
    }

    QtObject {
        id: deviceVisibility
        // Keep the writable visibility alias for the selector-owned dropdown.
        property bool expanded: deviceSelector.dropdown.visible
        onExpandedChanged: if (deviceSelector.dropdown.visible !== expanded)
            deviceSelector.dropdown.visible = expanded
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
        spacing: Style.spaceRelated

        SelectableLabel {
            objectName: "audioUnavailable"
            x: root.frameFeedbackGutter
            width: parent.width - 2 * x
            visible: !root.showDeviceRegion
            text: !root.inventoryReady || root.hasDefaultDevice ? qsTr("Audio unavailable")
                : root.microphone ? qsTr("No input device") : qsTr("No output device")
            font.pixelSize: Style.primarySize
            color: root.secondary
            wrapMode: Text.Wrap
        }

        Column {
            objectName: "audioDeviceControls"
            x: root.frameFeedbackGutter
            width: parent.width - 2 * x
            visible: root.showDeviceRegion || root.deviceError.length > 0
            spacing: Style.spaceAttached
            PopupSelector {
                id: deviceSelector
                adwaita: root.adwaita
                preferInlineLabel: true
                objectName: "deviceSelector"
                visible: root.showDeviceRegion
                width: parent.width
                label: root.microphone ? "Input device" : "Output device"
                model: root.devices
                textRole: "name"
                identityRole: "id"
                currentIndex: root.available ? root.devices.findIndex(device => device.selected) : -1
                displayText: root.discovering ? "" : root.available ? root.deviceName : root.hasDefaultDevice ? "Unknown" : "None"
                accessibleName: root.discovering ? label : label + ": " + displayText
                reading: root.waitingForDevices
                commit: "request"
                pending: root.selectingDevice
                popupHost: root.popupHost
                font.family: root.font.family
                cornerScale: root.cornerScale
                animationsEnabled: root.animationsEnabled
                enabled: root.hasDevices
                field.objectName: "deviceButton"
                valueLabel.objectName: "deviceNameLabel"
                labelItem.objectName: "deviceLabel"
                dropdown.objectName: "deviceDropdown"
                choiceList.objectName: "deviceList"
                caretSlot.objectName: "deviceChevron"
                onChosen: index => root.deviceRequested(root.devices[index].id)
                PopupWaitingMark {
                    parent: deviceSelector.caretSlot
                    anchors.fill: parent
                    visible: root.waitingForDevices && !inventoryDelay.running
                    color: root.secondary
                }
            }
            Connections {
                target: deviceSelector.dropdown
                function onVisibleChanged() {
                    if (root.devicesExpanded !== deviceSelector.dropdown.visible)
                        root.devicesExpanded = deviceSelector.dropdown.visible;
                }
                function onOpened() { dictationSettings.closeDropdown(); }
            }
            SelectableLabel {
                objectName: "deviceErrorMessage"
                width: parent.width
                visible: text.length > 0
                text: root.deviceError
                textFormat: Text.PlainText
                font.pixelSize: Style.quietSize
                color: root.error
                wrapMode: Text.Wrap
            }
        }

        Column {
            objectName: "audioVolumeControls"
            x: root.frameFeedbackGutter
            width: parent.width - 2 * x
            visible: root.discovering || root.waitingForDefault || root.showVolume || root.muteError.length > 0
            spacing: Style.spaceAttached
            Item {
                width: parent.width
                height: volumeRow.height
                visible: root.discovering || root.waitingForDefault
                PopupWaitingMark {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.waitingForDefault && !root.waitingForDevices && !inventoryDelay.running
                    color: root.secondary
                }
            }
            RowLayout {
                id: volumeRow
                objectName: "volumeRow"
                visible: root.showVolume
                width: parent.width
                height: root.microphone && volumeSlider.rounded ? Math.max(Style.popupTrailingActionWidth, volumeSlider.handle.height + 8) : Style.popupTrailingActionWidth
                // Track starts half a thumb inside the slider bounds.
                spacing: volumeSlider.rounded ? 0 : volumeSlider.filled ? Style.compactSpacing : Style.smallSpacing

                PopupActionRow {
                    id: muteButton
                    adwaita: root.adwaita
                    animationsEnabled: root.animationsEnabled
                    objectName: "muteButton"
                    grouped: true
                    cornerRadius: root.adwaita?.controlRadius ?? (Style.popupInnerRadius * root.cornerScale)
                    Layout.minimumWidth: Style.popupTrailingActionWidth
                    Layout.maximumWidth: Style.popupTrailingActionWidth
                    Layout.preferredWidth: Style.popupTrailingActionWidth
                    Layout.preferredHeight: Style.popupTrailingActionWidth
                    // Centre the native canvas in its target, then move the
                    // target so the icon-owned fixed ink union starts at zero.
                    readonly property real inkInset: (Style.popupTrailingActionWidth - muteIcon.implicitWidth) / 2 + muteIcon.headerOpticalBounds.x
                    Layout.leftMargin: -inkInset
                    padding: 0
                    horizontalPadding: Style.smallSpacing
                    enabled: root.available
                    Accessible.name: "Mute"
                    Accessible.pressed: root.muted
                    Accessible.checkable: false
                    Accessible.checked: false
                    onClicked: root.muteRequested()
                    contentItem: Item {
                        objectName: "muteIconLabel"
                        AudioIcon {
                            id: muteIcon
                            anchors.centerIn: parent
                            microphone: root.microphone
                            muted: root.muted
                            volume: root.volume
                            color: root.available ? root.foreground : root.disabled
                        }
                    }
                }
                VolumeSlider {
                    id: volumeSlider
                    adwaita: root.adwaita
                    animationsEnabled: root.animationsEnabled
                    objectName: "volumeSlider"
                    Layout.fillWidth: true
                    Layout.preferredHeight: parent.height
                    enabled: root.available
                    value: root.volume
                    appearance: root.sliderStyle
                    foreground: root.muted ? root.disabled : root.foreground
                    muted: root.muted
                    animateMuted: root.ownFlip
                    Accessible.name: root.microphone ? "Microphone volume" : "Output volume"
                    onMoved: root.volumeRequested(value)
                    Rectangle {
                        objectName: "inputLevel"
                        x: volumeSlider.background.x
                        y: (volumeSlider.height + (volumeSlider.rounded ? volumeSlider.handle.height : Style.popupThumbHeight)) / 2 + 2
                        width: volumeSlider.background.width * Math.max(0, Math.min(1, root.inputLevel))
                        height: 2
                        radius: height / 2
                        color: root.secondary
                        visible: root.microphone && root.available && !root.muted && root.inputLevelKnown
                        Accessible.role: Accessible.Indicator
                        Accessible.name: "Input level"
                    }
                }
                Controls.Label {
                    objectName: "volumeLabel"
                    Layout.preferredWidth: Math.ceil(valueMetrics.advanceWidth)
                    text: root.available ? Math.round(root.volume * 100) + "%" : "\u2014"
                    font: valueMetrics.font
                    color: root.foreground
                    horizontalAlignment: Text.AlignLeft
                }
            }
            SelectableLabel {
                objectName: "muteErrorMessage"
                width: parent.width
                visible: text.length > 0
                text: root.muteError
                textFormat: Text.PlainText
                font.pixelSize: Style.quietSize
                color: root.error
                wrapMode: Text.Wrap
            }
        }

        Column {
            objectName: "audioEffectsControls"
            x: root.frameFeedbackGutter
            width: parent.width - 2 * x
            visible: root.showEffects || !!root.effectsController?.errorText
            spacing: Style.spaceAttached
            PopupSelector {
                id: effectsSelector
                adwaita: root.adwaita
                objectName: "effectsSelector"
                visible: root.showEffects
                width: parent.width
                label: "Effects"
                model: root.effectsPresets.map(preset => ({ label: preset }))
                identityRole: "label"
                currentIndex: root.effectsPresets.indexOf(root.effectsActive)
                displayText: root.effectsActive || (root.effectsPresets.length
                    ? qsTr("No preset loaded") : qsTr("No presets saved"))
                enabled: root.effectsPresets.length > 0
                commit: "request"
                pending: root.effectsController !== null && root.effectsController.pendingKind === root.effectsKind
                // A status refresh cannot accept a write, but isn't a competing command.
                ready: !root.effectsController?.busy || !!root.effectsController.pendingKind
                blocked: !!root.effectsController?.pendingKind && !pending
                blockedReason: qsTr("EasyEffects is busy.")
                popupHost: root.popupHost
                font.family: root.font.family
                cornerScale: root.cornerScale
                animationsEnabled: root.animationsEnabled
                onChosen: index => root.effectsController.load(root.effectsKind, root.effectsPresets[index])
            }
            SelectableLabel {
                objectName: "effectsErrorMessage"
                width: parent.width
                visible: text.length > 0
                text: root.effectsController?.errorText ?? ""
                textFormat: Text.PlainText
                font.pixelSize: Style.quietSize
                color: root.error
                wrapMode: Text.Wrap
            }
        }
        Column {
            objectName: "audioOptionsGroup"
            x: root.frameFeedbackGutter
            width: parent.width - 2 * x
            visible: root.showApplications || dictationSettings.present || !!root.streamError
            spacing: 0
            Rectangle {
                objectName: "audioOptionsDivider"
                width: parent.width
                height: 1
                color: root.adwaita?.separator ?? PopupStyle.popupEdge
                visible: root.showDeviceRegion || root.showApplications || dictationSettings.present
            }
            Item {
                width: parent.width
                height: advancedButton.implicitHeight
                visible: root.waitingForDevices && !root.showApplications
            }
            Column {
                objectName: "audioTasks"
                width: parent.width
                visible: root.showApplications
                spacing: 0
                PopupDisclosureRow {
                    id: advancedButton
                    adwaita: root.adwaita
                    animationsEnabled: root.animationsEnabled
                    objectName: "advancedButton"
                    width: parent.width
                    text: qsTr("Applications")
                    expanded: root.advancedExpanded
                    onClicked: root.advancedExpanded = !root.advancedExpanded
                }
                ExpandingSection {
                    animationsEnabled: root.animationsEnabled
                    objectName: "advancedReveal"
                    x: Style.spaceAttached
                    width: parent.width - x - Style.popupTrailingActionWidth / 2
                    expanded: root.advancedExpanded
                    focusTarget: advancedButton.focusControl
                    spacing: 0
                    Item {
                        width: parent.width
                        height: Style.spaceRelated
                    }
                    ApplicationAudio {
                        adwaita: root.adwaita
                        objectName: "audioApplications"
                        animationsEnabled: root.animationsEnabled
                        width: parent.width
                        cornerScale: root.cornerScale
                        framed: false
                        rows: root.streamRows
                        inventoryReady: root.streamsReady
                        popupHost: root.popupHost
                        focusFallback: advancedButton.focusControl
                        sliderStyle: root.sliderStyle
                        labelFont: root.labelFont
                        foreground: root.foreground
                        contentInset: 0
                        onVolumeRequested: (streamId, volume) => root.streamVolumeRequested(streamId, volume)
                    }
                    Item {
                        width: parent.width
                        height: Style.spaceRelated
                    }
                }
            }
            SelectableLabel {
                objectName: "streamErrorMessage"
                width: parent.width
                topPadding: Style.spaceAttached
                visible: root.streamError.length > 0
                text: root.streamError
                textFormat: Text.PlainText
                font.pixelSize: Style.secondarySize
                color: root.error
                wrapMode: Text.Wrap
            }
            DictationSettings {
                id: dictationSettings
                adwaita: root.adwaita
                objectName: "dictationSettings"
                width: parent.width
                controller: root.microphone ? root.dictationController : null
                popupHost: root.popupHost
                animationsEnabled: root.animationsEnabled
                cornerScale: root.cornerScale
                onDropdownSurfaceChanged: if (dropdownSurface)
                    deviceSelector.dropdown.close();
            }
        }
    }
}

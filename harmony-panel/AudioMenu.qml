pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic as Controls
import QtQuick.Layouts
import "components"
import "components/PanelStyle.js" as Style
import "AudioIcons.js" as AudioIcons

Controls.Control {
    id: root
    property real frameFeedbackGutter: 0
    property bool animationsEnabled: true
    property real cornerScale: PopupStyle.cornerScale
    readonly property real popupRadius: Style.popupOuterRadius * cornerScale
    property string deviceName: "Audio unavailable"
    property string iconProfile: "ripple"
    property string iconFontFamily: AudioIcons.fontFamily(iconProfile)
    property bool microphone: false
    property var dictationController: null
    property var effectsController: null
    readonly property string effectsKind: microphone ? "input" : "output"
    readonly property var effectsPresets: effectsController && effectsController.running ? effectsController.presets[effectsKind] : []
    readonly property string effectsActive: effectsController ? effectsController.active[effectsKind] : ""
    property bool available: false
    property bool hasDefaultDevice: available
    property bool muted: false
    property bool ownFlip: false
    property real volume: 0
    property real inputLevel: 0
    property bool inputLevelKnown: false
    property var devices: []
    property var streamRows: []
    property int pendingDevice: -1
    property string deviceError: ""
    property string muteError: ""
    property string mixerError: ""
    property string streamError: ""
    property alias devicesExpanded: deviceVisibility.expanded
    property Item popupHost: Controls.Overlay.overlay
    readonly property var overflow: header.loadedTrailing
    readonly property Item dropdownSurface: (overflow ? overflow.dropdownSurface : null) || dictationSettings.dropdownSurface || deviceSelector.dropdownSurface || effectsSelector.dropdownSurface
    readonly property alias deviceDropdown: deviceSelector.dropdown
    readonly property alias deviceButton: deviceSelector.field
    readonly property alias deviceList: deviceSelector.choiceList
    property bool advancedExpanded: false
    // "square" and "filled" retain the previous slider treatments.
    property string sliderStyle: "rounded"
    readonly property int contentInset: Style.innerInset
    readonly property color foreground: PopupStyle.foreground
    readonly property font labelFont: valueMetrics.font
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
            deviceSelector.dropdown.close();
    }

    function closeDropdown() {
        if (overflow)
            overflow.closeDropdown();
        deviceSelector.dropdown.close();
        effectsSelector.closeDropdown();
        dictationSettings.closeDropdown();
    }
    function closed() {
        closeDropdown();
    }
    function handleEscape() {
        return (overflow && overflow.handleEscape()) || dictationSettings.handleEscape();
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
        spacing: Style.popupGroupSpacing

        Column {
            x: root.frameFeedbackGutter
            width: parent.width - 2 * x
            spacing: Style.spaceAttached
            CompactPopupTitle {
                id: header
                objectName: "popupHeader"
                width: parent.width
                title: root.microphone ? "Microphone" : "Volume"
                subtitle: !root.devices.length ? "Unavailable" : ""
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
                            deviceSelector.dropdown.close();
                            dictationSettings.closeDropdown();
                        }
                    }
                }
                iconComponent: Component {
                    AudioIcon {
                        profile: root.iconProfile
                        microphone: root.microphone
                        muted: root.muted
                        volume: root.volume
                        fontFamily: root.iconFontFamily
                        color: root.available ? root.foreground : PopupStyle.disabledText
                    }
                }
            }
            SelectableLabel {
                objectName: "mixerErrorMessage"
                width: parent.width
                visible: text.length > 0
                text: root.mixerError
                textFormat: Text.PlainText
                font.pixelSize: Style.quietSize
                color: PopupStyle.error
                wrapMode: Text.Wrap
            }
        }

        Column {
            objectName: "audioDeviceControls"
            x: root.frameFeedbackGutter
            width: parent.width - 2 * x
            visible: root.devices.length > 0
            spacing: Style.spaceAttached
            PopupSelector {
                id: deviceSelector
                objectName: "deviceSelector"
                width: parent.width
                label: root.microphone ? "Input device" : "Output device"
                model: root.devices
                textRole: "name"
                currentIndex: root.available ? root.devices.findIndex(device => device.selected) : -1
                displayText: root.available ? root.deviceName : root.hasDefaultDevice ? "Unknown" : "None"
                commit: "request"
                pending: root.pendingDevice !== -1
                popupHost: root.popupHost
                font.family: root.font.family
                iconProfile: root.iconProfile
                iconFontFamily: root.iconFontFamily
                cornerScale: root.cornerScale
                animationsEnabled: root.animationsEnabled
                enabled: root.devices.length > 0
                field.objectName: "deviceButton"
                valueLabel.objectName: "deviceNameLabel"
                labelItem.objectName: "deviceLabel"
                dropdown.objectName: "deviceDropdown"
                choiceList.objectName: "deviceList"
                caretSlot.objectName: "deviceChevron"
                onChosen: index => root.deviceRequested(root.devices[index].id)
            }
            Connections {
                target: deviceSelector.dropdown
                function onVisibleChanged() {
                    if (root.devicesExpanded !== deviceSelector.dropdown.visible)
                        root.devicesExpanded = deviceSelector.dropdown.visible;
                }
                function onOpened() {
                    if (root.overflow)
                        root.overflow.closeDropdown();
                    dictationSettings.closeDropdown();
                }
            }
            SelectableLabel {
                objectName: "deviceErrorMessage"
                width: parent.width
                visible: text.length > 0
                text: root.deviceError
                textFormat: Text.PlainText
                font.pixelSize: Style.quietSize
                color: PopupStyle.error
                wrapMode: Text.Wrap
            }
        }

        Column {
            objectName: "audioVolumeControls"
            x: root.frameFeedbackGutter
            width: parent.width - 2 * x
            visible: root.devices.length > 0 && root.available
            spacing: Style.spaceAttached
            RowLayout {
                objectName: "volumeRow"
                width: parent.width
                height: root.microphone && volumeSlider.rounded ? Math.max(Style.popupTrailingActionWidth, volumeSlider.handle.height + 8) : Style.popupTrailingActionWidth
                // Track starts half a thumb inside the slider bounds.
                spacing: volumeSlider.rounded ? 0 : volumeSlider.filled ? Style.compactSpacing : Style.smallSpacing

                PopupActionRow {
                    id: muteButton
                    animationsEnabled: root.animationsEnabled
                    objectName: "muteButton"
                    grouped: true
                    cornerRadius: Style.popupInnerRadius * root.cornerScale
                    Layout.minimumWidth: Style.popupTrailingActionWidth
                    Layout.maximumWidth: Style.popupTrailingActionWidth
                    Layout.preferredWidth: Style.popupTrailingActionWidth
                    Layout.preferredHeight: Style.popupTrailingActionWidth
                    // Centre the native canvas in its target, then move the
                    // target so the icon-owned fixed ink union starts at zero.
                    readonly property var fontGlyph: muteIcon.children[0]
                    readonly property real fontInkInset: (muteIcon.implicitWidth - (root.microphone ? Math.max(liveInk.tightBoundingRect.width, mutedInk.tightBoundingRect.width) : liveInk.tightBoundingRect.width)) / 2 + (root.microphone || !fontGlyph.anchorToReferenceOrigin ? 0 : Math.min(0, mutedInk.tightBoundingRect.x - liveInk.tightBoundingRect.x))
                    readonly property real artworkInkInset: muteIcon.headerOpticalBounds.width > 0 ? muteIcon.headerOpticalBounds.x : fontInkInset
                    readonly property real inkInset: (Style.popupTrailingActionWidth - muteIcon.implicitWidth) / 2 + artworkInkInset
                    Layout.leftMargin: -inkInset
                    padding: 0
                    horizontalPadding: Style.smallSpacing
                    enabled: root.available
                    Accessible.name: "Mute"
                    Accessible.pressed: root.muted
                    Accessible.checkable: false
                    Accessible.checked: false
                    onClicked: root.muteRequested()
                    TextMetrics {
                        id: liveInk
                        renderType: muteButton.fontGlyph.renderType
                        font.family: muteButton.fontGlyph.fontFamily
                        font.pixelSize: muteButton.fontGlyph.renderedSize
                        font.hintingPreference: muteButton.fontGlyph.hintingPreference
                        font.variableAxes: muteButton.fontGlyph.fontAxes
                        text: AudioIcons.glyph(root.microphone, false, 1, root.iconProfile)
                    }
                    TextMetrics {
                        id: mutedInk
                        renderType: muteButton.fontGlyph.renderType
                        font: liveInk.font
                        text: AudioIcons.glyph(root.microphone, true, 1, root.iconProfile)
                    }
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
                    Layout.preferredHeight: parent.height
                    enabled: root.available
                    value: root.volume
                    appearance: root.sliderStyle
                    foreground: root.muted ? PopupStyle.disabledText : root.foreground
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
                        color: PopupStyle.secondary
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
                color: PopupStyle.error
                wrapMode: Text.Wrap
            }
        }

        Column {
            objectName: "audioEffectsControls"
            x: root.frameFeedbackGutter
            width: parent.width - 2 * x
            // Only while EasyEffects runs and has presets for this pipeline.
            visible: root.effectsPresets.length > 0
            spacing: Style.spaceAttached
            PopupSelector {
                id: effectsSelector
                objectName: "effectsSelector"
                width: parent.width
                label: "Effects"
                model: root.effectsPresets
                currentIndex: root.effectsPresets.indexOf(root.effectsActive)
                displayText: root.effectsActive || "\u2014"
                commit: "request"
                pending: root.effectsController !== null && root.effectsController.pendingKind === root.effectsKind
                popupHost: root.popupHost
                font.family: root.font.family
                iconProfile: root.iconProfile
                iconFontFamily: root.iconFontFamily
                cornerScale: root.cornerScale
                animationsEnabled: root.animationsEnabled
                onChosen: index => root.effectsController.load(root.effectsKind, root.effectsPresets[index])
            }
            SelectableLabel {
                objectName: "effectsErrorMessage"
                width: parent.width
                visible: text.length > 0
                text: root.effectsController ? root.effectsController.errorText : ""
                textFormat: Text.PlainText
                font.pixelSize: Style.quietSize
                color: PopupStyle.error
                wrapMode: Text.Wrap
            }
        }
        Column {
            objectName: "audioOptionsGroup"
            x: root.frameFeedbackGutter
            width: parent.width - 2 * x
            spacing: 0
            Rectangle {
                width: parent.width
                height: 1
                color: PopupStyle.popupEdge
                visible: root.devices.length > 0 || dictationSettings.present
            }
            Column {
                objectName: "audioTasks"
                width: parent.width
                visible: root.devices.length > 0
                spacing: 0
                PopupDisclosureRow {
                    id: advancedButton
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
                    Item {
                        width: parent.width
                        height: Style.spaceRelated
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
                    color: PopupStyle.error
                    wrapMode: Text.Wrap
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
                    deviceSelector.dropdown.close();
                    if (root.overflow)
                        root.overflow.closeDropdown();
                }
            }
        }
    }
}

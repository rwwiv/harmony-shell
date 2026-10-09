pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "components"
import "components/PanelStyle.js" as Style

Controls.Control {
    id: root
    property var dndEnabled: null
    property var inhibited: null
    property bool dndBusy: false
    property bool idleBusy: false
    property string dndError: ""
    property string idleError: ""
    property bool animationsEnabled: true
    property real cornerScale: PopupStyle.cornerScale
    readonly property real popupRadius: Style.popupOuterRadius * cornerScale
    property var trayItems: []
    property Component trayMenuSourceComponent
    property Item popupHost: null
    readonly property Item dropdownSurface: tray.dropdownSurface
    property var brightnessController: null
    property var recordingController: null
    property var captureController: null
    readonly property var recordingActive: recordingController ? recordingController.active : null
    readonly property bool recordingBusy: recordingController ? recordingController.stopBusy === true : false
    readonly property bool captureBusy: captureController ? captureController.busy === true : false
    readonly property var brightnessRows: brightnessController ? brightnessController.rows : []
    property string brightnessGestureId: ""
    ListModel {
        id: brightnessModel
        dynamicRoles: true
    }
    function syncBrightnessRows() {
        // Keep a delegate's input/focus lifetime tied to its connector, not to
        // the observer's replacement array. Hold only healthy value updates
        // during drag; failed observations invalidate the visible state at once.
        const activeRow = brightnessRows.find(row => row.id === brightnessGestureId);
        if (brightnessGestureId && (!activeRow || !activeRow.available || activeRow.supported !== true || activeRow.error))
            endBrightnessGesture();
        const ids = brightnessRows.map(row => row.id);
        for (let i = brightnessModel.count - 1; i >= 0; --i) {
            if (!ids.includes(brightnessModel.get(i).entry.id))
                brightnessModel.remove(i);
        }
        brightnessRows.forEach((row, index) => {
            let found = -1;
            for (let i = 0; i < brightnessModel.count; ++i) {
                if (brightnessModel.get(i).entry.id === row.id) {
                    found = i;
                    break;
                }
            }
            if (found < 0)
                brightnessModel.insert(index, {
                    entry: row
                });
            else {
                if (found !== index)
                    brightnessModel.move(found, index, 1);
                if (row.id !== brightnessGestureId)
                    brightnessModel.setProperty(index, "entry", row);
            }
        });
    }
    function endBrightnessGesture() {
        brightnessGestureId = "";
        if (brightnessController && typeof brightnessController.endInteraction === "function")
            brightnessController.endInteraction();
    }
    onBrightnessRowsChanged: syncBrightnessRows()
    Component.onCompleted: syncBrightnessRows()
    Component.onDestruction: endBrightnessGesture()
    signal dndToggleRequested
    signal idleToggleRequested
    signal captureRequested(string mode)
    signal trayMenuRequested
    implicitWidth: Style.contentWidth
    implicitHeight: contents.implicitHeight
    padding: 0
    function reset() {
        tray.reset();
        if (brightnessController)
            brightnessController.refresh();
        root.forceActiveFocus();
    }
    function closeDropdown() {
        tray.closeDropdown();
    }
    function handleEscape() {
        return tray.handleEscape();
    }
    function requestCapture(mode) {
        if (recordingActive !== false || recordingBusy || captureBusy || !captureController)
            return;
        closeDropdown();
        captureRequested(mode);
    }
    function stopRecording() {
        if (recordingActive === true && !recordingBusy && recordingController)
            recordingController.stop();
    }
    function elapsedText() {
        const seconds = recordingController ? recordingController.elapsedSeconds : null;
        if (typeof seconds !== "number" || !Number.isFinite(seconds) || seconds < 0)
            return "Recording";
        return "Recording · " + Math.floor(seconds / 60) + ":" + String(Math.floor(seconds % 60)).padStart(2, "0");
    }
    contentItem: Column {
        id: contents
        spacing: Style.spacing
        Row {
            width: parent.width
            spacing: Style.compactSpacing
            ControlsTile {
                id: dnd
                objectName: "dndToggle"
                width: (parent.width - parent.spacing) / 2
                implicitHeight: Style.popupModeHeight
                cornerRadius: Style.popupPrimaryRadius * root.cornerScale
                accentEnabled: true
                textSize: Style.primarySize
                iconSize: 20
                animationsEnabled: root.animationsEnabled
                text: "Do not disturb"
                modeEnabled: root.dndEnabled
                busy: root.dndBusy
                onClicked: root.dndToggleRequested()
                iconComponent: DndIcon {
                    dndEnabled: root.dndEnabled
                    animationsEnabled: root.animationsEnabled
                    color: dnd.foregroundColor
                }
            }
            ControlsTile {
                id: idle
                objectName: "idleToggle"
                width: (parent.width - parent.spacing) / 2
                implicitHeight: Style.popupModeHeight
                cornerRadius: Style.popupPrimaryRadius * root.cornerScale
                accentEnabled: true
                textSize: Style.primarySize
                iconSize: 20
                animationsEnabled: root.animationsEnabled
                text: "Keep awake"
                modeEnabled: root.inhibited
                busy: root.idleBusy
                Accessible.description: statusText + ". Inhibits idle actions that honor Wayland inhibitors; manual suspend remains available."
                onClicked: root.idleToggleRequested()
                iconComponent: IdleIcon {
                    inhibited: root.inhibited
                    animationsEnabled: root.animationsEnabled
                    color: idle.foregroundColor
                }
            }
        }
        Row {
            objectName: "captureCommands"
            width: parent.width
            height: 44
            spacing: Style.compactSpacing
            // Distinct objects prevent held start input from becoming Stop.
            PopupCommand {
                objectName: "captureCommand"
                width: (parent.width - parent.spacing) / 2
                height: 44
                visible: root.recordingActive !== true
                enabled: root.recordingActive === false && !!root.captureController && !root.captureBusy && !root.recordingBusy
                text: "Capture"
                paintRadius: Style.popupPrimaryRadius
                cornerScale: root.cornerScale
                animationsEnabled: root.animationsEnabled
                onClicked: root.requestCapture("screenshot")
            }
            PopupCommand {
                objectName: "recordCommand"
                width: (parent.width - parent.spacing) / 2
                height: 44
                visible: root.recordingActive !== true
                enabled: root.recordingActive === false && !!root.captureController && !root.captureBusy && !root.recordingBusy
                text: root.recordingActive === false ? "Record" : "Record unknown"
                paintRadius: Style.popupPrimaryRadius
                Accessible.description: root.recordingActive === false ? "Start recording selection" : "Recording status unknown"
                cornerScale: root.cornerScale
                animationsEnabled: root.animationsEnabled
                onClicked: root.requestCapture("record")
            }
            Controls.Label {
                objectName: "recordingStatus"
                width: (parent.width - parent.spacing) / 2
                height: 44
                verticalAlignment: Text.AlignVCenter
                visible: root.recordingActive === true
                text: root.elapsedText()
                font.pixelSize: Style.primarySize
                color: PopupStyle.foreground
            }
            PopupCommand {
                objectName: "stopRecordingCommand"
                width: (parent.width - parent.spacing) / 2
                height: 44
                visible: root.recordingActive === true
                enabled: visible && !root.recordingBusy
                text: "Stop"
                paintRadius: Style.popupPrimaryRadius
                Accessible.description: root.recordingController ? root.recordingController.errorText || "Stop screen recording" : ""
                cornerScale: root.cornerScale
                animationsEnabled: root.animationsEnabled
                onClicked: root.stopRecording()
            }
        }
        Column {
            width: parent.width
            visible: root.brightnessRows.length > 0
            spacing: Style.compactSpacing
            Repeater {
                model: brightnessModel
                Item {
                    id: brightnessRow
                    required property var entry
                    readonly property var modelData: entry
                    objectName: "brightnessRow_" + modelData.id
                    width: contents.width
                    height: Style.popupDetailTargetHeight
                    Row {
                        width: parent.width
                        height: Style.popupDetailTargetHeight
                        spacing: Style.compactSpacing
                        Controls.Label {
                            id: brightnessIdentity
                            objectName: "brightnessIdentity_" + brightnessRow.modelData.id
                            width: Math.ceil(implicitWidth)
                            anchors.verticalCenter: parent.verticalCenter
                            text: brightnessRow.modelData.id
                            textFormat: Text.PlainText
                            font.pixelSize: Style.primarySize
                            color: PopupStyle.foreground
                            Accessible.name: brightnessRow.modelData.name || text
                        }
                        VolumeSlider {
                            id: brightnessSlider
                            property var pendingValue: null
                            function commitLevel(requestedValue) {
                                if (enabled && root.brightnessController)
                                    root.brightnessController.setBrightness(brightnessRow.modelData.id, Math.round(requestedValue));
                                pendingValue = null;
                                value = Qt.binding(() => brightnessRow.modelData.available ? brightnessRow.modelData.value : 0);
                            }
                            objectName: "brightnessSlider_" + brightnessRow.modelData.id
                            width: Math.max(0, parent.width - brightnessIdentity.width - brightnessReading.width - 2 * parent.spacing)
                            height: 32
                            anchors.verticalCenter: parent.verticalCenter
                            appearance: "rounded"
                            opacity: brightnessRow.modelData.supported ? 1 : 0
                            foreground: PopupStyle.foreground
                            animationsEnabled: root.animationsEnabled
                            from: 0
                            to: 100
                            stepSize: 1
                            value: brightnessRow.modelData.available ? brightnessRow.modelData.value : 0
                            enabled: brightnessRow.modelData.supported === true && brightnessRow.modelData.available && !brightnessRow.modelData.busy && !!root.brightnessController && !root.brightnessController.mutationBusy
                            handle.visible: brightnessRow.modelData.supported && brightnessRow.modelData.available
                            Accessible.name: "Brightness · " + (brightnessRow.modelData.name || brightnessRow.modelData.id)
                            onMoved: {
                                // Commit pointer gestures on release, not their first
                                // movement: a slow DDC write must not cut a drag short.
                                if (pressed)
                                    pendingValue = value;
                                else
                                    commitLevel(value);
                            }
                            onPressedChanged: {
                                if (pressed) {
                                    pendingValue = null;
                                    root.brightnessGestureId = brightnessRow.modelData.id;
                                    if (root.brightnessController && typeof root.brightnessController.beginInteraction === "function")
                                        root.brightnessController.beginInteraction();
                                } else if (root.brightnessGestureId === brightnessRow.modelData.id) {
                                    if (pendingValue !== null)
                                        commitLevel(pendingValue);
                                    root.endBrightnessGesture();
                                    root.syncBrightnessRows();
                                }
                            }
                            onEnabledChanged: if (!enabled) {
                                pendingValue = null;
                                value = Qt.binding(() => brightnessRow.modelData.available ? brightnessRow.modelData.value : 0);
                            }
                        }
                        Controls.Label {
                            id: brightnessReading
                            objectName: "brightnessReading_" + brightnessRow.modelData.id
                            width: Math.ceil(implicitWidth)
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignRight
                            text: brightnessRow.modelData.supported === false ? "Unsupported" : !brightnessRow.modelData.available ? "Unknown" : Math.round(brightnessRow.modelData.value) + "%"
                            font.pixelSize: Style.secondarySize
                            color: PopupStyle.secondary
                        }
                    }
                }
            }
        }
        SelectableLabel {
            visible: !!root.dndError || !!root.idleError
            objectName: "controlsError"
            width: parent.width
            text: [root.dndError ? "Do not disturb: " + root.dndError : "", root.idleError ? "Keep awake: " + root.idleError : ""].filter(Boolean).join("\n")
            textFormat: Text.PlainText
            font.pixelSize: Style.secondarySize
            color: PopupStyle.foreground
            wrapMode: Text.Wrap
        }
        Rectangle {
            objectName: "controlsTraySeparator"
            visible: tray.visibleItems.length > 0
            width: parent.width
            height: 1
            color: PopupStyle.popupEdge
        }
        TrayGrid {
            id: tray
            objectName: "controlsTrayGrid"
            width: parent.width
            items: root.trayItems
            menuSourceComponent: root.trayMenuSourceComponent
            popupHost: root.popupHost
            focusFallback: root
            cornerScale: root.cornerScale
            animationsEnabled: root.animationsEnabled
            onMenuRequested: root.trayMenuRequested()
        }
    }
}

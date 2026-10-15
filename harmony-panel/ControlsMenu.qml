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
    property var recordingController: null
    property var captureController: null
    readonly property var recordingActive: recordingController ? recordingController.active : null
    readonly property bool recordingBusy: recordingController ? recordingController.stopBusy === true : false
    readonly property bool captureBusy: captureController ? captureController.busy === true : false
    signal dndToggleRequested
    signal idleToggleRequested
    signal captureRequested(string mode)
    signal trayMenuRequested
    implicitWidth: Style.contentWidth
    implicitHeight: contents.implicitHeight
    padding: 0
    function reset() {
        tray.reset();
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
                Accessible.description: statusText + ". Inhibits idle actions that honor logind idle inhibitors; manual suspend remains available."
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

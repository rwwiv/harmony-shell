pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "components"
import "components/PanelStyle.js" as Style
import "CaptureRules.js" as CaptureRules
import "components/ActionCatalogue.js" as Actions

Controls.Control {
    id: root
    property var dndEnabled: null
    property var inhibited: null
    property bool dndBusy: false
    property bool dndOwnChange: false
    property bool soundSyncFailed: false
    property bool daemonStopped: false
    property bool idleOwnChange: false
    property bool idleBusy: false
    property string dndError: ""
    property string idleError: ""
    property bool animationsEnabled: true
    property real cornerScale: PopupStyle.cornerScale
    readonly property real popupRadius: Style.popupOuterRadius * cornerScale
    property Item popupHost: null
    property var recordingController: null
    property var captureController: null
    property var notificationController: null
    readonly property bool notificationsReady: notificationController?.ready === true
    readonly property int missedNotifications: notificationsReady ? notificationController.unseen : 0
    readonly property var recordingActive: recordingController && typeof recordingController.active === "boolean" ? recordingController.active : null
    readonly property bool recordingBusy: recordingController ? recordingController.stopBusy === true : false
    readonly property bool captureBusy: captureController ? captureController.busy === true : false
    readonly property bool launchPending: captureController ? captureController.launchPending === true : false
    signal dndToggleRequested
    signal idleToggleRequested
    signal captureRequested(string mode)
    signal sessionRequested(bool keyboard)
    signal reminderRequested
    signal notificationsRequested(bool keyboard)
    implicitWidth: Style.contentWidth
    implicitHeight: contents.implicitHeight
    padding: 0
    function reset() {
        root.forceActiveFocus();
    }
    function requestCapture(mode) {
        if (!captureController || !CaptureRules.allowed(mode, recordingActive, recordingBusy, captureBusy, launchPending))
            return false;
        captureRequested(mode);
        return true;
    }
    function stopRecording() {
        if (recordingActive === true && !recordingBusy && recordingController)
            recordingController.stop();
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
                cornerRadius: Style.popupPrimaryRadius * root.cornerScale
                accentEnabled: true
                textSize: Style.primarySize
                iconSize: 20
                animationsEnabled: root.animationsEnabled
                text: "Do not disturb"
                modeEnabled: root.dndEnabled
                busy: root.dndBusy
                ownChange: root.dndOwnChange
                Accessible.description: "Hides notifications except notify-send's, and mutes notification sounds."
                PopupTooltip {
                    objectName: "dndModeTooltip"
                    target: dnd.contentItem
                    anchorItem: dnd
                    host: root.popupHost
                    hovered: dnd.hovered
                    pressed: dnd.down
                    keyboardFocus: dnd.visualFocus
                    text: dnd.Accessible.description
                    animationsEnabled: root.animationsEnabled
                }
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
                cornerRadius: Style.popupPrimaryRadius * root.cornerScale
                accentEnabled: true
                textSize: Style.primarySize
                iconSize: 20
                animationsEnabled: root.animationsEnabled
                text: "Keep awake"
                modeEnabled: root.inhibited
                busy: root.idleBusy
                ownChange: root.idleOwnChange
                Accessible.description: "Pauses automatic lock and sleep for apps that honor idle inhibitors. Manual sleep still works."
                PopupTooltip {
                    objectName: "idleModeTooltip"
                    target: idle.contentItem
                    anchorItem: idle
                    host: root.popupHost
                    hovered: idle.hovered
                    pressed: idle.down
                    keyboardFocus: idle.visualFocus
                    text: idle.Accessible.description
                    animationsEnabled: root.animationsEnabled
                }
                onClicked: {
                    root.idleOwnChange = true;
                    root.idleToggleRequested();
                    root.idleOwnChange = false;
                }
                iconComponent: IdleIcon {
                    inhibited: root.inhibited
                    animationsEnabled: root.animationsEnabled
                    color: idle.foregroundColor
                }
            }
        }
        SelectableLabel {
            objectName: "modeDegraded"
            width: parent.width
            visible: text.length > 0
            text: [root.daemonStopped ? "Keep awake: hypridle is stopped; lock and sleep won't run" : "", root.soundSyncFailed ? "Do not disturb: Notification sounds not muted" : ""].filter(Boolean).join("\n")
            textFormat: Text.PlainText
            font.pixelSize: Style.secondarySize
            color: PopupStyle.error
            wrapMode: Text.Wrap
        }
        Row {
            objectName: "captureCommands"
            width: parent.width
            height: 44
            spacing: Style.compactSpacing
            // Distinct objects prevent held start input from becoming Stop.
            PopupCommand {
                id: captureCommand
                objectName: "captureCommand"
                width: (parent.width - parent.spacing) / 2
                height: 44
                visible: root.recordingActive !== true
                enabled: !!root.captureController && CaptureRules.allowed("screenshot", root.recordingActive, root.recordingBusy, root.captureBusy, root.launchPending)
                text: "Capture"
                trailingComponent: Item {
                    implicitWidth: 16
                    implicitHeight: 16
                    CaptureGlyph {
                        objectName: "captureCommandGlyph"
                        kind: "corners"
                        color: captureCommand.textColor
                    }
                }
                paintRadius: Style.popupPrimaryRadius
                cornerScale: root.cornerScale
                animationsEnabled: root.animationsEnabled
                onClicked: root.requestCapture("screenshot")
            }
            PopupCommand {
                id: recordCommand
                objectName: "recordCommand"
                width: (parent.width - parent.spacing) / 2
                height: 44
                visible: root.recordingActive !== true
                enabled: !!root.captureController && CaptureRules.allowed("record", root.recordingActive, root.recordingBusy, root.captureBusy, root.launchPending)
                text: "Record"
                Accessible.name: root.recordingActive === null ? "Record, Recording status unknown" : "Record"
                trailingComponent: Item {
                    implicitWidth: 16
                    implicitHeight: 16
                    CaptureGlyph {
                        objectName: "recordCommandGlyph"
                        kind: "ring"
                        color: recordCommand.textColor
                    }
                }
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
                text: "Recording"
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
            objectName: "recordingUnknown"
            visible: root.recordingActive === null
            width: parent.width
            text: "Recording status unknown"
            font.pixelSize: Style.secondarySize
            color: PopupStyle.secondary
            wrapMode: Text.Wrap
        }
        SelectableLabel {
            objectName: "captureError"
            width: parent.width
            readonly property string captureError: root.captureController ? root.captureController.errorText || "" : ""
            readonly property string recordingError: root.recordingActive !== null && root.recordingController ? root.recordingController.errorText || "" : ""
            visible: text.length > 0
            text: [captureError ? "Capture: " + captureError : "", recordingError ? "Record: " + recordingError : ""].filter(Boolean).join("\n")
            textFormat: Text.PlainText
            font.pixelSize: Style.secondarySize
            color: PopupStyle.error
            wrapMode: Text.Wrap
        }
        SelectableLabel {
            visible: !!root.dndError || !!root.idleError
            objectName: "controlsError"
            width: parent.width
            text: [root.dndError ? "Do not disturb: " + root.dndError : "", root.idleError ? "Keep awake: " + root.idleError : ""].filter(Boolean).join("\n")
            textFormat: Text.PlainText
            font.pixelSize: Style.secondarySize
            color: PopupStyle.error
            wrapMode: Text.Wrap
        }
        Rectangle {
            objectName: "controlsEntrySeparator"
            width: parent.width
            height: 1
            color: PopupStyle.popupEdge
        }
        Item {
            objectName: "controlsEntryRow"
            width: parent.width
            height: session.implicitHeight
            PopupCommand {
                objectName: "reminderEntry"
                text: Actions.get("reminder.create").label
                tier: "quiet"
                width: contentItem.implicitWidth
                height: parent.height
                minimumTargetHeight: parent.height
                horizontalAlignment: Text.AlignLeft
                Accessible.role: Accessible.Button
                Accessible.name: text
                Accessible.description: "Opens a dialog"
                activeFocusOnTab: true
                cornerScale: root.cornerScale
                animationsEnabled: root.animationsEnabled
                onClicked: root.reminderRequested()
            }
            PopupIconButton {
                id: notifications
                objectName: "notificationsEntry"
                x: session.x - width - Style.spaceRelated
                visible: root.notificationsReady
                name: "Notifications"
                description: root.missedNotifications + " missed"
                activeFocusOnTab: true
                animationsEnabled: root.animationsEnabled
                tooltipHost: root.popupHost
                iconComponent: BarAttentionDot {
                    objectName: "bellAttention"
                    implicitWidth: 16
                    implicitHeight: 16
                    inkBox: Qt.rect(1.25, 2 * 16 / 24 - 0.75, 13.5, 20 * 16 / 24 + 1.5)
                    active: root.missedNotifications > 0
                    CustomIcon {
                        objectName: "notificationsEntryGlyph"
                        kind: "bell"
                        color: notifications.textColor
                    }
                }
                onKeyboardActivated: notifications.focusReason = Qt.TabFocusReason
                onClicked: root.notificationsRequested(notifications.visualFocus)
            }
            PopupIconButton {
                id: session
                objectName: "sessionEntry"
                x: parent.width - width + inkInsetEnd
                name: "Session"
                description: "Opens a dialog"
                activeFocusOnTab: true
                KeyNavigation.tab: dnd
                animationsEnabled: root.animationsEnabled
                tooltipHost: root.popupHost
                iconInkInsetEnd: 1.25
                iconComponent: CustomIcon {
                    objectName: "sessionEntryGlyph"
                    kind: "power"
                    color: session.textColor
                }
                onKeyboardActivated: session.focusReason = Qt.TabFocusReason
                onClicked: root.sessionRequested(session.visualFocus)
            }
        }
    }
}

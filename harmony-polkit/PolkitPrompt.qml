pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic as Controls
import "../harmony-panel/components"
import "../harmony-panel/components/PanelStyle.js" as Style
import "Presentation.js" as Presentation

Controls.Control {
    id: root
    required property var flow
    property bool animationsEnabled: true
    property bool cancelled: false
    property bool submitted: false
    // Initial presentation, not a claim that PAM has started a scan.
    property bool fingerprintIcon: true
    property int revision: 0
    property bool detailsExpanded: false
    property string retainedFingerprintError: ""
    readonly property bool active: !!flow && !flow.isCompleted && !flow.isCancelled && !cancelled
    readonly property bool needsResponse: active && flow.isResponseRequired && !submitted
    readonly property string identityName: flow?.selectedIdentity?.displayName || flow?.selectedIdentity?.string || "Administrator"
    readonly property var commandRequest: Presentation.request(flow?.actionId, flow?.message)
    readonly property bool fingerprintCue: Presentation.isFingerprintInstruction(flow?.supplementaryMessage)
    readonly property bool fingerprintMode: active && fingerprintIcon && !flow.isResponseRequired && !submitted
    readonly property string statusText: submitted ? "Verifying…" : retainedFingerprintError || (fingerprintCue && !statusError ? "" : flow?.supplementaryMessage || (flow?.failed ? "Authentication failed. Try again." : ""))
    readonly property bool statusError: retainedFingerprintError.length > 0 || (!!flow && (flow.supplementaryIsError || (!flow.supplementaryMessage && flow.failed)))
    readonly property alias field: response
    implicitHeight: body.implicitHeight
    implicitWidth: 228

    function clearDraft() {
        // TextInput.clear() is undoable. Assigning text also resets undo history.
        response.text = "";
        revision++;
    }
    function focusInput() {
        if (!active)
            return;
        if (needsResponse)
            response.forceActiveFocus(Qt.OtherFocusReason);
        else
            cancelButton.forceActiveFocus(Qt.OtherFocusReason);
    }
    function reset() {
        clearDraft();
        clearFingerprintError();
        cancelled = false;
        submitted = false;
        fingerprintIcon = true;
        syncIcon();
        retainFingerprintError();
        detailsExpanded = false;
        Qt.callLater(focusInput);
    }
    function clearFingerprintError() {
        fingerprintErrorHold.stop();
        retainedFingerprintError = "";
    }
    function retainFingerprintError() {
        // Read the native snapshot: grouped Qt updates can notify before QML's
        // derived bindings settle. A retry cue is never an error to retain.
        if (!flow || flow.isCompleted || flow.isCancelled || cancelled || submitted || flow.isResponseRequired || !fingerprintIcon || !flow.supplementaryIsError || !flow.supplementaryMessage || Presentation.isFingerprintInstruction(flow.supplementaryMessage))
            return;
        retainedFingerprintError = flow.supplementaryMessage;
        fingerprintErrorHold.restart();
    }
    Timer {
        id: fingerprintErrorHold
        interval: 1500
        onTriggered: root.retainedFingerprintError = ""
    }
    function syncIcon() {
        // Native bindable properties can notify before dependent QML bindings
        // update. Read the source snapshot, never cache fingerprintCue here.
        if (!flow || flow.isCompleted || flow.isCancelled || cancelled || flow.isResponseRequired || submitted) {
            fingerprintIcon = false;
            return;
        }
        // Keep the default until typed input is requested. A fresh scan cue can
        // restore it after a password attempt; stale cues cannot do so on submit.
        if (!flow.supplementaryIsError && Presentation.isFingerprintInstruction(flow.supplementaryMessage))
            fingerprintIcon = true;
    }
    function submit(expectedRevision) {
        if (!needsResponse || expectedRevision !== revision)
            return false;
        // No password-length policy here: PAM owns validation, including empty
        // responses, PINs, and visible challenges. Never persist or log the value.
        const target = flow;
        let value = response.text;
        submitted = true;
        clearDraft();
        try {
            target.submit(value);
        } finally {
            value = "";
        }
        return true;
    }
    function cancel(source = "user") {
        if (!active)
            return;
        const target = flow;
        console.info("harmony-polkit result=cancelled source=" + source);
        cancelled = true;
        clearFingerprintError();
        clearDraft();
        target.cancelAuthenticationRequest();
    }
    onFlowChanged: reset()
    onActiveChanged: if (!active)
        clearDraft()
    onFingerprintModeChanged: if (!fingerprintMode)
        clearFingerprintError()
    Component.onCompleted: reset()
    Component.onDestruction: response.text = ""
    Keys.onEscapePressed: cancel("escape")

    Connections {
        target: root.flow
        function onIsResponseRequiredChanged() {
            root.clearDraft();
            if (root.flow.isResponseRequired) {
                root.submitted = false;
                root.fingerprintIcon = false;
            }
            Qt.callLater(root.focusInput);
        }
        function onSupplementaryMessageChanged() {
            root.retainFingerprintError();
            Qt.callLater(root.syncIcon);
        }
        function onSupplementaryIsErrorChanged() {
            root.retainFingerprintError();
            Qt.callLater(root.syncIcon);
        }
        function onInputPromptChanged() {
            root.clearDraft();
        }
        function onResponseVisibleChanged() {
            root.clearDraft();
        }
        function onSelectedIdentityChanged() {
            root.reset();
            root.clearFingerprintError();
        }
        function onAuthenticationFailed() {
            root.clearDraft();
            root.submitted = false;
        }
        function onAuthenticationSucceeded() {
            root.clearFingerprintError();
            root.clearDraft();
        }
        function onAuthenticationRequestCancelled() {
            root.clearFingerprintError();
            root.clearDraft();
        }
    }

    contentItem: ColumnLayout {
        id: body
        spacing: Style.spaceGroup

        ColumnLayout {
            objectName: "authMethod"
            Layout.fillWidth: true
            spacing: Style.spaceAttached
            Item {
                objectName: "authIcon"
                Layout.fillWidth: true
                implicitHeight: fingerprintGlyph.height + Style.spaceRelated + (authStatus.visible && root.fingerprintMode ? 0 : Style.spaceRelated)
                Accessible.role: Accessible.StaticText
                Accessible.name: root.fingerprintMode ? root.flow.supplementaryMessage || "Authentication" : "Authentication"
                FingerprintIcon {
                    id: fingerprintGlyph
                    objectName: "fingerprintGlyph"
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Style.spaceRelated
                    width: 112
                    height: 112
                    visible: root.fingerprintMode
                    color: root.statusError ? PopupStyle.error : PopupStyle.activeBackground
                    Behavior on color {
                        enabled: root.animationsEnabled
                        ColorAnimation {
                            duration: Style.stateMotionDuration
                            easing.type: Easing.OutCubic
                        }
                    }
                }
                CustomIcon {
                    objectName: "lockGlyph"
                    anchors.centerIn: parent
                    kind: "lock"
                    width: 54
                    height: 54
                    visible: !root.fingerprintMode
                    color: PopupStyle.foreground
                }
                PopupIconButton {
                    id: detailsButton
                    anchors.top: parent.top
                    anchors.right: parent.right
                    objectName: "authDetailsToggle"
                    name: root.detailsExpanded ? "Hide authorization details" : "Show authorization details"
                    Accessible.checkable: true
                    Accessible.checked: root.detailsExpanded
                    animationsEnabled: root.animationsEnabled
                    onClicked: root.detailsExpanded = !root.detailsExpanded
                    iconComponent: Component {
                        UtilityIcon {
                            kind: root.detailsExpanded ? "up" : "down"
                            color: detailsButton.textColor
                        }
                    }
                }
            }
            Controls.Label {
                id: authStatus
                objectName: "authStatus"
                Layout.fillWidth: true
                visible: root.statusText.length > 0
                text: root.statusText
                textFormat: Text.PlainText
                font.pixelSize: Style.contentSize
                color: root.statusError ? PopupStyle.error : PopupStyle.secondary
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
                Accessible.role: Accessible.StaticText
            }
        }
        Controls.Label {
            objectName: "actionMessage"
            Layout.fillWidth: true
            Layout.leftMargin: Style.spaceRelated
            Layout.rightMargin: Style.spaceRelated
            Layout.topMargin: root.commandRequest ? 0 : Style.spaceRelated
            Layout.bottomMargin: root.commandRequest ? 0 : Style.spaceRelated
            text: root.commandRequest ? "Run as " + root.commandRequest.target : root.flow?.message || "Authorization requested"
            textFormat: Text.PlainText
            font.pixelSize: Style.contentSize
            color: PopupStyle.foreground
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
        }
        Controls.Control {
            objectName: "commandBlock"
            Layout.fillWidth: true
            Layout.leftMargin: Style.innerInset
            Layout.rightMargin: Style.innerInset
            Layout.topMargin: -Style.spaceAttached
            Layout.bottomMargin: Style.spaceGroup
            visible: root.commandRequest !== null
            padding: Style.spaceRelated
            implicitHeight: contentItem.implicitHeight + topPadding + bottomPadding
            background: Rectangle {
                color: PopupStyle.buttonFill
                radius: Style.popupPrimaryRadius * PopupStyle.cornerScale
            }
            contentItem: Controls.Label {
                objectName: "commandText"
                text: root.commandRequest ? "$ " + root.commandRequest.command : ""
                textFormat: Text.PlainText
                font.family: "monospace"
                font.pixelSize: Style.quietSize
                color: PopupStyle.foreground
                wrapMode: Text.Wrap
            }
        }
        ColumnLayout {
            objectName: "authDetails"
            Layout.fillWidth: true
            Layout.leftMargin: Style.spaceRelated
            Layout.rightMargin: Style.spaceRelated
            visible: root.detailsExpanded
            spacing: Style.spaceRelated
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: PopupStyle.osdEdge
            }
            PropertyRow {
                objectName: "authAccountDetail"
                Layout.fillWidth: true
                label: "Account"
                value: root.identityName
                stacked: false
                horizontalPadding: 0
                valueItem.font.pixelSize: Style.quietSize
            }
            PropertyRow {
                objectName: "authActionDetail"
                Layout.fillWidth: true
                label: "Action"
                value: root.flow?.actionId || "Unknown"
                stacked: true
                monospace: true
                horizontalPadding: 0
                valueItem.font.pixelSize: Style.quietSize - 1
                valueItem.horizontalAlignment: Text.AlignLeft
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            visible: root.needsResponse
            spacing: Style.popupFieldLabelGap
            Controls.Label {
                Layout.fillWidth: true
                text: root.flow?.inputPrompt || "Response"
                textFormat: Text.PlainText
                font.pixelSize: Style.quietSize
                color: PopupStyle.secondary
                wrapMode: Text.Wrap
            }
            Controls.TextField {
                id: response
                objectName: "authResponse"
                Layout.fillWidth: true
                Layout.preferredHeight: Style.controlHeight
                enabled: root.needsResponse
                echoMode: root.flow?.responseVisible ? TextInput.Normal : TextInput.Password
                passwordMaskDelay: 0
                inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                selectByMouse: true
                font.pixelSize: Style.popupFieldTextSize
                color: PopupStyle.foreground
                selectionColor: PopupStyle.buttonFocus
                selectedTextColor: PopupStyle.foreground
                leftPadding: Style.popupFieldInset
                rightPadding: leftPadding
                Accessible.name: root.flow?.inputPrompt || "Authentication response"
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        event.accepted = true;
                        if (!event.isAutoRepeat)
                            root.submit(root.revision);
                    }
                }
                background: Rectangle {
                    color: PopupStyle.buttonFill
                    radius: Style.popupButtonRadius * PopupStyle.cornerScale
                    border.width: 1
                    border.color: Qt.tint(color, PopupStyle.buttonEdge)
                    PopupFocusRing {
                        active: response.activeFocus
                        targetRadius: parent.radius
                    }
                }
            }
        }
        ColumnLayout {
            objectName: "authActions"
            Layout.fillWidth: root.needsResponse
            Layout.preferredWidth: root.needsResponse ? root.availableWidth : Math.round(root.availableWidth * 0.6)
            Layout.alignment: Qt.AlignHCenter
            spacing: Style.spaceRelated
            uniformCellSizes: true
            PopupCommand {
                id: authenticateButton
                objectName: "authCommit"
                property int pressRevision: -1
                text: "Authenticate"
                tier: "priority"
                Layout.fillWidth: true
                minimumTargetHeight: Style.controlHeight
                visible: root.needsResponse
                enabled: root.needsResponse
                animationsEnabled: root.animationsEnabled
                onPressed: pressRevision = root.revision
                onKeyboardActivated: pressRevision = root.revision
                onClicked: root.submit(pressRevision)
            }
            PopupCommand {
                id: cancelButton
                objectName: "authCancel"
                text: "Cancel"
                tier: "direct"
                Layout.fillWidth: true
                leftPadding: Style.popupCommandInset
                rightPadding: leftPadding
                minimumTargetHeight: Style.controlHeight
                enabled: root.active
                animationsEnabled: root.animationsEnabled
                onClicked: root.cancel("button")
            }
        }
    }
}

pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "PanelStyle.js" as Style

Controls.Control {
    id: root
    property string variant: "passphrase"
    property string lease: ""
    property int requestId: 0
    property string target: ""
    property string promptId: ""
    property bool contextCurrent: true
    property bool controllerReady: true
    property bool active: true
    property bool pointerInFreezeZone: false
    property bool responseWithdrawable: variant !== "passphrase"
    property string code: ""
    property string displayText: "Enter this code on the device."
    property bool animationsEnabled: true
    property Item returnFocus: null
    property alias field: inputField
    property alias cancelCommand: cancelButton
    property alias commitCommand: commit
    property alias focusGroup: pairFocus
    property alias entrance: contentEntrance
    readonly property bool validVariant: ["passphrase", "pin", "passkey", "confirm-code", "display"].includes(variant)
    readonly property bool hasField: ["passphrase", "pin", "passkey"].includes(variant)
    readonly property bool keepsDraft: variant === "passphrase" || variant === "pin"
    readonly property string verb: variant === "passphrase" ? "Join" : "Pair"
    readonly property string progressiveVerb: variant === "passphrase" ? "Joining…" : "Pairing…"
    readonly property string fieldLabel: variant === "passphrase" ? "Password" : variant === "pin" ? "PIN" : "Code shown on the device"
    readonly property string shownCode: variant === "confirm-code" ? code.padStart(6, "0") : code
    readonly property bool showing: active && contextCurrent && controllerReady && validVariant
    readonly property string errorText: validationText || failureText
    readonly property real validationRoom: showing && hasField && reserveValidation ? validationMeasure.implicitHeight + validationGap : 0
    property bool reserveValidation: true
    onErrorTextChanged: Qt.callLater(() => reserveValidation = !errorText)
    readonly property real validationGap: 2
    readonly property real labelGap: 6
    readonly property real fieldHeight: 44
    property bool submitted: false
    property bool retry: false
    property string validationText: ""
    property string failureText: ""
    property real departureHeight: 0
    property real lastDrawnHeight: 0
    property bool departing: false
    property bool complete: false
    signal responseRequested(var value, bool retry)
    signal cancelled
    signal dismissed(string reason)
    signal revealRequested(real bottom)
    signal cleared

    function clearDraft() {
        if (inputField)
            inputField.clear();
        cleared();
    }
    function present() {
        if (!showing)
            return;
        contents.visible = true;
        contents.enabled = true;
        departureHeight = 0;
        contentEntrance.restart();
        if (hasField)
            inputField.forceActiveFocus(Qt.PopupFocusReason);
        else
            cancelButton.forceActiveFocus(Qt.PopupFocusReason);
        pairFocus.currentIndex = hasField ? 1 : 0;
        Qt.callLater(() => {
            if (showing)
                revealRequested(implicitHeight + validationRoom);
        });
    }
    function open() {
        if (!validVariant || !contextCurrent || !controllerReady)
            return false;
        clearDraft();
        validationText = "";
        failureText = "";
        submitted = false;
        retry = false;
        active = true;
        present();
        return true;
    }
    function depart(restoreFocus, reason) {
        if (departing)
            return;
        departing = true;
        const height = lastDrawnHeight;
        inputField.focus = false;
        cancelButton.focus = false;
        commit.focus = false;
        active = false;
        contents.visible = false;
        contents.enabled = false;
        clearDraft();
        validationText = "";
        failureText = "";
        submitted = false;
        retry = false;
        departureHeight = pointerInFreezeZone ? height : 0;
        contentEntrance.settle();
        if (restoreFocus && returnFocus && returnFocus.visible && returnFocus.enabled)
            returnFocus.forceActiveFocus(Qt.OtherFocusReason);
        departing = false;
        dismissed(reason);
    }
    function cancel() {
        if (!showing || submitted && !responseWithdrawable)
            return false;
        depart(true, "cancel");
        cancelled();
        return true;
    }
    function withdraw() {
        depart(true, "withdraw");
    }
    function success() {
        depart(false, "success");
    }
    function closed() {
        depart(false, "close");
    }
    function back() {
        depart(false, "back");
    }
    function failed(message) {
        if (!showing)
            return;
        const ownedFocus = inputField.activeFocus || cancelButton.activeFocus || commit.activeFocus;
        submitted = false;
        retry = true;
        validationText = "";
        failureText = message || "";
        if (hasField) {
            if (ownedFocus)
                inputField.forceActiveFocus(Qt.OtherFocusReason);
            inputField.selectAll();
        }
    }
    function validation() {
        if (!hasField)
            return "";
        if (!inputField.text.length)
            return variant === "passphrase" ? "Enter the password." : variant === "pin" ? "Enter the PIN." : "Enter the code.";
        if (inputField.text.includes("\u0000"))
            return variant === "passphrase" ? "Use 8 to 63 characters." : "Enter the PIN.";
        if (variant === "passphrase") {
            let bytes = -1;
            try {
                bytes = encodeURIComponent(inputField.text).replace(/%[0-9A-F]{2}|./g, "x").length;
            } catch (error) {
                // Invalid Unicode is ordinary invalid input, never a log payload.
            }
            if (bytes < 8 || bytes > 63)
                return "Use 8 to 63 characters.";
        } else if (variant === "pin" && pinCharacters(inputField.text).length > 16) {
            return "Enter the PIN.";
        } else if (variant === "passkey" && !/^\d{1,6}$/.test(inputField.text)) {
            return "Enter the code.";
        }
        return "";
    }
    function pinCharacters(text) {
        return text.match(/[\uD800-\uDBFF][\uDC00-\uDFFF]|[\s\S]/g) || [];
    }
    function submit() {
        if (!showing || submitted || variant === "display")
            return false;
        validationText = validation();
        failureText = "";
        if (validationText) {
            inputField.forceActiveFocus(Qt.OtherFocusReason);
            return false;
        }
        const value = variant === "confirm-code" ? true : variant === "passkey" ? Number(inputField.text) : inputField.text;
        const retrying = retry;
        submitted = true;
        inputField.deselect();
        if (variant === "passkey")
            depart(true, "commit");
        responseRequested(value, retrying);
        return true;
    }
    function handleFieldKey(event) {
        if (![Qt.Key_Return, Qt.Key_Enter].includes(event.key)) {
            event.accepted = false;
            return;
        }
        event.accepted = true;
        if (!event.isAutoRepeat)
            submit();
    }
    onLeaseChanged: if (complete && active)
        withdraw()
    onRequestIdChanged: if (complete && active)
        withdraw()
    onTargetChanged: if (complete && active)
        withdraw()
    onPromptIdChanged: if (complete && active)
        withdraw()
    onContextCurrentChanged: if (complete && !contextCurrent)
        withdraw()
    onControllerReadyChanged: if (complete && !controllerReady)
        withdraw()
    onVariantChanged: if (complete) {
        if (!validVariant)
            console.warn("PopupCredentialPrompt: unknown variant");
        withdraw();
    }
    onActiveChanged: if (complete && !departing) {
        if (!active)
            depart(false, "close");
    }
    onShowingChanged: if (complete && showing)
        present()
    onPointerInFreezeZoneChanged: if (!pointerInFreezeZone && !showing)
        departureHeight = 0
    onHeightChanged: if (showing)
        lastDrawnHeight = height
    Component.onCompleted: {
        complete = true;
        if (!validVariant)
            console.warn("PopupCredentialPrompt: unknown variant");
        lastDrawnHeight = implicitHeight;
        present();
    }
    Component.onDestruction: clearDraft()

    padding: 0
    topPadding: Style.spaceRelated
    implicitWidth: Style.contentWidth
    implicitHeight: showing ? contents.implicitHeight + topPadding : departureHeight
    focusPolicy: Qt.NoFocus
    Keys.onEscapePressed: event => event.accepted = root.cancel()
    ContentEntrance {
        id: contentEntrance
        animationsEnabled: root.animationsEnabled
        active: root.showing
    }
    Text {
        id: validationMeasure
        width: root.availableWidth
        text: "Use 8 to 63 characters."
        font.pixelSize: Style.quietSize
        wrapMode: Text.Wrap
        visible: false
    }
    RegularExpressionValidator {
        id: passkeyValidator
        regularExpression: /[0-9]{0,6}/
    }
    RegularExpressionValidator {
        id: pinValidator
        regularExpression: /[\s\S]{0,16}/
    }
    contentItem: Column {
        id: contents
        visible: false
        enabled: false
        opacity: contentEntrance.amount
        spacing: Style.spaceRelated
        Column {
            width: parent.width
            spacing: root.labelGap
            Text {
                width: parent.width
                text: root.hasField ? root.fieldLabel : root.variant === "confirm-code" ? "Pair if the device shows this code." : root.displayText
                textFormat: Text.PlainText
                font.pixelSize: root.hasField ? Style.quietSize : Style.contentSize
                color: root.hasField ? PopupStyle.secondary : PopupStyle.foreground
                wrapMode: Text.Wrap
            }
            Column {
                width: parent.width
                spacing: root.validationGap
                Controls.TextField {
                    id: inputField
                    width: parent.width
                    height: root.fieldHeight
                    visible: root.hasField
                    readOnly: root.submitted
                    font.pixelSize: Style.contentSize
                    color: PopupStyle.foreground
                    placeholderText: ""
                    echoMode: TextInput.Password
                    inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | (root.variant === "passkey" ? Qt.ImhDigitsOnly : Qt.ImhNone)
                    maximumLength: root.variant === "passkey" ? 6 : 32767
                    validator: root.variant === "passkey" ? passkeyValidator : root.variant === "pin" ? pinValidator : null
                    leftPadding: Style.innerInset
                    rightPadding: Style.innerInset
                    selectByMouse: true
                    selectionColor: PopupStyle.buttonFocus
                    selectedTextColor: PopupStyle.foreground
                    Accessible.name: root.fieldLabel
                    Keys.onPressed: event => root.handleFieldKey(event)
                    background: Rectangle {
                        color: PopupStyle.buttonFill
                        radius: Style.popupInnerRadius * PopupStyle.cornerScale
                        PopupFocusRing {
                            active: inputField.activeFocus && inputField.focusReason !== Qt.MouseFocusReason
                            targetRadius: parent.radius
                        }
                    }
                }
                Text {
                    objectName: "credentialError"
                    width: parent.width
                    visible: root.errorText.length > 0
                    text: root.errorText
                    textFormat: Text.PlainText
                    font.pixelSize: Style.quietSize
                    color: PopupStyle.error
                    wrapMode: Text.Wrap
                }
                Text {
                    objectName: "credentialCode"
                    width: parent.width
                    visible: !root.hasField
                    text: root.shownCode
                    textFormat: Text.PlainText
                    font.pixelSize: Style.identitySize
                    font.features: ({
                            tnum: 1
                        })
                    color: PopupStyle.foreground
                    Accessible.name: "Code: " + root.shownCode.split("").join(" ")
                }
            }
        }
        Row {
            id: pair
            width: parent.width
            spacing: Style.spaceGroup
            PopupDetailCommand {
                id: cancelButton
                text: "Cancel"
                tier: "quiet"
                animationsEnabled: root.animationsEnabled
                pending: root.submitted && !root.responseWithdrawable
                label.color: waiting.marked && pending ? PopupStyle.disabledText : textColor
                Accessible.description: pending ? root.progressiveVerb : ""
                onClicked: root.cancel()
            }
            PopupDetailCommand {
                id: commit
                text: root.verb
                tier: "priority"
                visible: root.variant !== "display"
                pending: root.submitted
                pendingText: root.progressiveVerb
                animationsEnabled: root.animationsEnabled
                onClicked: root.submit()
            }
        }
    }
    PopupPending {
        id: waiting
        animationsEnabled: root.animationsEnabled
        pending: root.submitted
    }
    PopupFocusGroup {
        id: pairFocus
        members: root.variant === "display" ? [cancelButton] : [cancelButton, commit]
        axis: "horizontal"
        currentIndex: root.hasField ? 1 : 0
    }
}

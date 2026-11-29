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
    readonly property real labelGap: Style.popupFieldLabelGap
    // Matches filled controls rather than the 44px switch target.
    readonly property real fieldHeight: Style.popupButtonHeight
    property bool submitted: false
    property bool retry: false
    property string validationText: ""
    property string failureText: ""
    property real departureHeight: 0
    property real lastDrawnHeight: 0
    property bool departing: false
    // Why the prompt last left: hosts must not hold room after the user's own Cancel.
    property string departureReason: ""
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
        departureReason = "";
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
        if (reason !== "close" || departureReason !== "cancel")
            departureReason = reason;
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
        // Your own Cancel collapses the space; other departures hold it under the pointer.
        departureHeight = pointerInFreezeZone && reason !== "cancel" ? height : 0;
        // Cleanup that follows a Cancel (clearSecret → closed) must not re-hold the released room.
        if (reason === "cancel")
            lastDrawnHeight = 0;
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
    // Ring room: the clip below must never cut the field's focus ring.
    leftPadding: Style.focusRingWidth + Style.focusRingOffset
    rightPadding: Style.focusRingWidth + Style.focusRingOffset
    topPadding: Style.spaceRelated
    // Grows on arrival and collapses on departure instead of jumping. A host that
    // reparents the prompt (Network) animates its own slot and turns this off.
    property bool animatesHeight: true
    clip: true
    Behavior on implicitHeight {
        enabled: root.complete && root.animationsEnabled && root.animatesHeight
        NumberAnimation {
            duration: Style.disclosureMotionDuration
            easing.type: Easing.InOutCubic
        }
    }
    implicitWidth: Style.contentWidth
    // A group's gap separates the finished prompt from the next row.
    bottomPadding: Style.spaceGroup
    implicitHeight: showing ? contents.implicitHeight + topPadding + bottomPadding : departureHeight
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
        spacing: Style.innerInset
        Column {
            width: parent.width
            spacing: root.labelGap
            Text {
                x: root.hasField ? Style.popupFieldLabelInset : 0
                width: Math.max(0, parent.width - x)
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
                    font.pixelSize: Style.popupFieldTextSize
                    color: PopupStyle.foreground
                    placeholderText: ""
                    echoMode: TextInput.Password
                    inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | (root.variant === "passkey" ? Qt.ImhDigitsOnly : Qt.ImhNone)
                    maximumLength: root.variant === "passkey" ? 6 : 32767
                    validator: root.variant === "passkey" ? passkeyValidator : root.variant === "pin" ? pinValidator : null
                    topPadding: Style.popupButtonVerticalInset
                    bottomPadding: topPadding
                    leftPadding: Style.popupFieldInset
                    rightPadding: Style.popupFieldInset
                    selectByMouse: true
                    selectionColor: PopupStyle.buttonFocus
                    selectedTextColor: PopupStyle.foreground
                    Accessible.name: root.fieldLabel
                    Keys.onPressed: event => root.handleFieldKey(event)
                    background: Rectangle {
                        color: PopupStyle.buttonFill
                        radius: Style.popupButtonRadius * PopupStyle.cornerScale
                        border.width: 1
                        border.color: Qt.tint(color, PopupStyle.buttonEdge)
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
            // Right-aligned pair: the verb ends on the field's right edge, quiet Cancel before it.
            layoutDirection: Qt.RightToLeft
            PopupDetailCommand {
                id: commit
                text: root.verb
                tier: "priority"
                // Fully round compact pill, like row commands, not a filled form button.
                minimumTargetHeight: Style.popupDetailTargetHeight
                paintVerticalInset: (Style.popupDetailTargetHeight - Style.popupDetailPaintHeight) / 2
                paintRadius: Style.popupDetailRadius
                leftPadding: Style.popupDetailInset
                rightPadding: Style.popupDetailInset
                visible: root.variant !== "display"
                pending: root.submitted
                pendingText: root.progressiveVerb
                animationsEnabled: root.animationsEnabled
                onClicked: root.submit()
            }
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

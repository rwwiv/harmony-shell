pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import QtQuick.Controls.Basic as Controls
import "PanelStyle.js" as Style

Controls.Control {
    id: root
    font.family: PopupStyle.fontFamily
    property var adwaita: null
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
    property int openingReason: Qt.OtherFocusReason
    property alias field: inputField
    property alias visibilityCommand: visibilityButton
    property bool passwordVisible: false
    property real visibilityAmount: passwordVisible ? 1 : 0
    property bool animateVisibility: false
    property int visibilityRevision: 0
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

    function maskPassword() {
        animateVisibility = false;
        passwordVisible = false;
        visibilityRevision++;
    }
    function clearDraft() {
        maskPassword();
        if (inputField)
            inputField.discardDraft();
        cleared();
    }
    function present() {
        maskPassword();
        if (!showing)
            return;
        contents.visible = true;
        contents.enabled = true;
        departureReason = "";
        departureHeight = 0;
        contentEntrance.restart();
        if (hasField)
            inputField.forceActiveFocus(openingReason);
        else
            cancelButton.forceActiveFocus(openingReason);
        pairFocus.currentIndex = hasField ? 1 : 0;
        Qt.callLater(() => {
            if (showing)
                revealRequested(implicitHeight + validationRoom);
        });
    }
    function open(reason = Qt.OtherFocusReason) {
        if (!validVariant || !contextCurrent || !controllerReady)
            return false;
        openingReason = reason;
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
            returnFocus.forceActiveFocus(openingReason);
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
        maskPassword();
        const ownedFocus = inputField.activeFocus || visibilityButton.activeFocus || cancelButton.activeFocus || commit.activeFocus;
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
        maskPassword();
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
    function togglePasswordVisibility() {
        if (!showing || variant !== "passphrase")
            return;
        // Echo changes must not disturb the draft's caret or selection direction.
        const cursor = inputField.cursorPosition;
        const start = inputField.selectionStart;
        const end = inputField.selectionEnd;
        animateVisibility = true;
        passwordVisible = !passwordVisible;
        if (start !== end)
            inputField.select(cursor === start ? end : start, cursor === start ? start : end);
        else
            inputField.cursorPosition = cursor;
    }
    onVisibleChanged: if (!visible)
        maskPassword()
    onEnabledChanged: if (!enabled)
        maskPassword()
    onSubmittedChanged: if (submitted)
        maskPassword()
    Connections {
        target: root.Window.window
        function onActiveChanged() {
            if (!root.Window.window.active)
                root.maskPassword();
        }
        function onVisibleChanged() {
            if (!root.Window.window.visible)
                root.maskPassword();
        }
        function onActiveFocusItemChanged() {
            // The eye and field are one editing context. A pointer toggle keeps
            // field focus; keyboard focus on the eye must not immediately hide it.
            const focused = root.Window.window.activeFocusItem;
            if (focused !== inputField && focused !== visibilityButton)
                root.maskPassword();
        }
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

    Behavior on visibilityAmount {
        enabled: root.complete && root.animationsEnabled && root.animateVisibility
        onEnabledChanged: if (!enabled) {
            visibilityBlend.complete();
            root.visibilityAmount = Qt.binding(() => root.passwordVisible ? 1 : 0);
        }
        NumberAnimation {
            id: visibilityBlend
            duration: Style.stateMotionDuration
            easing.type: Easing.OutCubic
        }
    }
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
        font.family: root.font.family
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
                font.family: root.font.family
                textFormat: Text.PlainText
                font.pixelSize: root.hasField ? Style.quietSize : Style.contentSize
                color: root.hasField ? root.adwaita?.secondary ?? PopupStyle.secondary : root.adwaita?.foreground ?? PopupStyle.foreground
                wrapMode: Text.Wrap
            }
            Column {
                width: parent.width
                spacing: root.validationGap
                PopupCredentialInput {
                    id: inputField
                    width: parent.width
                    height: root.fieldHeight
                    visible: root.hasField
                    readOnly: root.submitted
                    font.pixelSize: Style.popupFieldTextSize
                    color: root.adwaita?.foreground ?? PopupStyle.foreground
                    placeholderText: ""
                    echoMode: root.variant === "passphrase" && root.passwordVisible ? TextInput.Normal : TextInput.Password
                    inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase | (root.variant === "passkey" ? Qt.ImhDigitsOnly : Qt.ImhNone)
                    characterLimit: root.variant === "passkey" ? 6 : 32767
                    validator: root.variant === "passkey" ? passkeyValidator : root.variant === "pin" ? pinValidator : null
                    topPadding: Style.popupButtonVerticalInset
                    bottomPadding: topPadding
                    leftPadding: Style.popupFieldInset
                    rightPadding: root.variant === "passphrase" ? visibilityButton.width + Style.spaceAttached * 2 : Style.popupFieldInset
                    selectionColor: root.adwaita?.accent ?? PopupStyle.buttonFocus
                    selectedTextColor: root.adwaita ? "#ffffff" : PopupStyle.foreground
                    Accessible.name: root.fieldLabel
                    onCommitRequested: root.submit()
                    KeyNavigation.priority: KeyNavigation.BeforeItem
                    KeyNavigation.tab: root.variant === "passphrase" ? visibilityButton : commit
                    PopupIconButton {
                        adwaita: root.adwaita
                        id: visibilityButton
                        property int pressRevision: -1
                        anchors.right: parent.right
                        anchors.rightMargin: Style.spaceAttached
                        anchors.verticalCenter: parent.verticalCenter
                        visible: root.variant === "passphrase"
                        name: root.passwordVisible ? "Hide password" : "Show password"
                        focusPolicy: Qt.TabFocus
                        ringInset: true
                        animationsEnabled: root.animationsEnabled
                        KeyNavigation.priority: KeyNavigation.BeforeItem
                        KeyNavigation.tab: commit
                        KeyNavigation.backtab: inputField
                        // A held Space or pointer press cannot reveal a draft
                        // replaced or remasked before its release.
                        onPressed: pressRevision = root.visibilityRevision
                        onKeyboardActivated: pressRevision = root.visibilityRevision
                        onClicked: if (pressRevision === root.visibilityRevision)
                            root.togglePasswordVisibility()
                        iconComponent: Component {
                            Item {
                                width: Style.popupDetailTargetHeight / 2
                                height: width
                                Accessible.ignored: true
                                Shape {
                                    anchors.fill: parent
                                    preferredRendererType: Shape.CurveRenderer
                                    Accessible.ignored: true
                                    opacity: 1 - root.visibilityAmount
                                    ShapePath {
                                        strokeColor: visibilityButton.textColor
                                        strokeWidth: 1.5
                                        capStyle: ShapePath.RoundCap
                                        joinStyle: ShapePath.RoundJoin
                                        fillColor: "transparent"
                                        PathSvg {
                                            path: "M 1,8 Q 3,5 5,4.5 M 8,3.5 Q 12,3.5 15,8 Q 13,11 11,11.5 M 8,12.5 Q 4,12.5 1,8 M 2,2 L 14,14"
                                        }
                                    }
                                }
                                Shape {
                                    anchors.fill: parent
                                    preferredRendererType: Shape.CurveRenderer
                                    Accessible.ignored: true
                                    opacity: root.visibilityAmount
                                    ShapePath {
                                        strokeColor: visibilityButton.textColor
                                        strokeWidth: 1.5
                                        capStyle: ShapePath.RoundCap
                                        joinStyle: ShapePath.RoundJoin
                                        fillColor: "transparent"
                                        PathSvg {
                                            path: "M 1,8 Q 8,-1 15,8 Q 8,17 1,8 Z M 10.5,8 A 2.5,2.5 0 1,1 5.5,8 A 2.5,2.5 0 1,1 10.5,8"
                                        }
                                    }
                                }
                            }
                        }
                    }
                    background: Rectangle {
                        color: root.adwaita?.button ?? PopupStyle.buttonFill
                        radius: root.adwaita?.controlRadius ?? (Style.popupButtonRadius * PopupStyle.cornerScale)
                        border.width: 1
                        border.color: root.adwaita?.outline ?? Qt.tint(color, PopupStyle.buttonEdge)
                        PopupFocusRing {
                            active: inputField.activeFocus && [Qt.TabFocusReason, Qt.BacktabFocusReason, Qt.ShortcutFocusReason].includes(inputField.focusReason)
                            targetRadius: parent.radius
                            ringColor: root.adwaita?.focus ?? PopupStyle.focusRingColor
                        }
                    }
                }
                Text {
                    objectName: "credentialError"
                    width: parent.width
                    visible: root.errorText.length > 0
                    text: root.errorText
                    font.family: root.font.family
                    textFormat: Text.PlainText
                    font.pixelSize: Style.quietSize
                    color: root.adwaita?.error ?? PopupStyle.error
                    wrapMode: Text.Wrap
                }
                Text {
                    objectName: "credentialCode"
                    width: parent.width
                    visible: !root.hasField
                    text: root.shownCode
                    font.family: PopupStyle.monospaceFontFamily
                    textFormat: Text.PlainText
                    font.pixelSize: Style.identitySize
                    font.features: ({
                            tnum: 1
                        })
                    color: root.adwaita?.foreground ?? PopupStyle.foreground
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
                adwaita: root.adwaita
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
                adwaita: root.adwaita
                text: "Cancel"
                tier: "quiet"
                animationsEnabled: root.animationsEnabled
                pending: root.submitted && !root.responseWithdrawable
                label.color: waiting.marked && pending ? root.adwaita?.disabled ?? PopupStyle.disabledText : textColor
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

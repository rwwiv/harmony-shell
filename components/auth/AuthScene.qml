pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import ".." as Shared

FocusScope {
    id: root
    required property var style
    required property var controller
    // Session lockers supply their own opaque wallpaper backing. Greeters use
    // the neutral canvas without depending on user-home state.
    property bool backgroundVisible: true
    // Method switching belongs with the challenge, not in the screen footer.
    property string secondaryActionText: ""
    property Component fingerprintIndicator
    signal secondaryActionRequested
    property bool unifiedPrompt: false
    property bool usernameEntry: false
    property bool otherAccountAvailable: false
    property bool accountPickerVisible: true
    property bool accountChoiceEnabled: true
    readonly property bool keepCredentialWhilePending: controller.showCredential && !passiveStartup
    property bool credentialSubmitReady: true
    property bool credentialDisplayOnly: false
    property bool motionReady: false
    property bool phaseMotionArmed: false
    readonly property bool animatePositions: motionReady && phaseMotionArmed && visible && style.motionEnabled
    readonly property bool passiveStartup: controller.startup
    readonly property bool showPromptProgress: unifiedPrompt && (passiveStartup || (controller.pending && !keepCredentialWhilePending))
    readonly property bool showCredentialField: controller.showCredential && !showPromptProgress
    readonly property bool showMethodInstruction: controller.methodInstructionWaiting
    readonly property bool showPromptInstruction: unifiedPrompt && !showPromptProgress && showMethodInstruction
    readonly property string statusText: passiveStartup ? "Starting session…" : controller.pending ? "Verifying…" : ""
    readonly property bool powerHold: controller.isGreeter && controller.available && controller.powerPending && !controller.showCredential && !passiveStartup
    readonly property bool showRecovery: powerHold || (!controller.available && !controller.showCredential && controller.message.length > 0)
    // A denial can release the hold and bring back the prompt immediately.
    // Keep permission probes in the menu and give authentication errors priority.
    readonly property string powerFeedback: controller.isGreeter && !showRecovery && !passiveStartup && !controller.pending && !controller.error ? controller.powerActionFailure : ""
    function prepareStateMotion() {
        if (!motionReady || !visible || !style.motionEnabled)
            return;
        phaseMotionArmed = true;
        motionGate.restart();
    }
    function settlePositionMotion() {
        phaseMotionArmed = false;
        if (!motionReady)
            return;
        motionGate.stop();
        compositionShift.settle();
        groupShift.settle();
        contentEntrance.settle();
    }
    onWidthChanged: settlePositionMotion()
    onHeightChanged: settlePositionMotion()
    function clearDraft() {
        credential.clearDraft();
    }
    function focusInput() {
        if (!visible || !enabled)
            return;
        if (controller.showCredential && !controller.pending)
            credential.focusInput();
        else
            root.forceActiveFocus(Qt.OtherFocusReason);
    }
    function closeMenus() {
        layouts.closeMenu();
        accounts.closeMenu();
        sessions.closeMenu();
        power.closeMenu();
    }
    onVisibleChanged: {
        if (!visible) {
            settlePositionMotion();
            clearDraft();
            closeMenus();
        }
    }
    Component.onCompleted: {
        motionReady = true;
        Qt.callLater(focusInput);
    }
    Timer {
        id: motionGate
        interval: root.style.positionMotionWindow
        onTriggered: root.phaseMotionArmed = false
    }
    Connections {
        target: root.style
        function onMotionEnabledChanged() {
            if (!root.style.motionEnabled)
                root.settlePositionMotion();
        }
        function onMarkSizeChanged() {
            root.settlePositionMotion();
        }
        function onFieldWidthChanged() {
            root.settlePositionMotion();
        }
        function onSizeScaleChanged() {
            root.settlePositionMotion();
            root.closeMenus();
        }
    }
    Connections {
        target: root.controller
        function onStateWillChange(animated) {
            if (animated)
                root.prepareStateMotion();
            else
                root.settlePositionMotion();
            if (animated)
                contentEntrance.restart();
        }
        function onRequestKeyChanged() {
            // CredentialField owns request changes; migration clears independently.
            root.closeMenus();
            Qt.callLater(root.focusInput);
        }
    }
    Shared.ContentEntrance {
        id: contentEntrance
        active: root.visible
        animationsEnabled: root.animatePositions
    }
    Keys.onEscapePressed: event => {
        if (layouts.opened || accounts.opened || sessions.opened || power.opened)
            closeMenus();
        event.accepted = true;
    }
    Rectangle {
        anchors.fill: parent
        color: root.style.background
        visible: root.backgroundVisible
    }
    Item {
        id: viewport
        anchors.fill: parent
        anchors.bottomMargin: root.style.px(64)
        clip: true
        Item {
            id: composition
            width: Math.min(root.style.scaledFieldWidth, Math.max(root.style.px(120), viewport.width - root.style.px(40)))
            height: visualBottom
            x: Math.round((viewport.width - width) / 2)
            // Center on the canvas, reserving feedback space at large scales
            // without moving the field when a message appears.
            // Leave room for the lock's fingerprint hint and one retry line
            // even before either appears on a short output.
            readonly property real feedbackReserve: root.showCredentialField && !root.controller.isGreeter
                ? root.style.fingerprintGap + root.style.px(48) : root.style.px(32)
            y: Math.max(root.style.px(24), Math.min(
                Math.round((root.height - height) / 2),
                viewport.height - height - feedbackReserve))
            transform: PositionShift {
                id: compositionShift
                style: root.style
                targetY: composition.y
                animate: root.animatePositions
            }
            // Center the same painted bounds that set the gap below the mark.
            readonly property real slotVisualTop: root.showCredentialField ? 0
                : root.showPromptProgress || root.showPromptInstruction ? inlineStatus.y + inlineStatus.inkTop
                : root.passiveStartup ? activityIndicator.y
                : root.showRecovery || root.showMethodInstruction ? challengeInkTop : 0
            readonly property real slotVisualBottom: root.showCredentialField ? credentialSlot.height
                : root.showPromptProgress || root.showPromptInstruction ? inlineStatus.y + inlineStatus.inkBottom
                : root.passiveStartup ? activityIndicator.y + activityIndicator.height
                : root.showRecovery || root.showMethodInstruction ? challengeInkBottom : 0
            // Measure challenge ink, not the label's line box.
            readonly property var challengeText: root.showRecovery ? recovery : methodInstruction
            readonly property real challengeInkTop: challengeText.y + challengeText.baselineOffset + challengeInkMetrics.tightBoundingRect.y
            readonly property real challengeInkBottom: root.showRecovery || root.showMethodInstruction
                ? challengeInkTop + challengeInkMetrics.tightBoundingRect.height
                    + (challengeText.lineCount > 1 ? Math.max(0, challengeText.contentHeight - challengeFontMetrics.height) : 0)
                : credentialSlot.height
            // Feedback and fingerprint availability must not move the password field.
            readonly property real visualBottom: Math.max(harmonyMark.y + harmonyMark.height, slotVisualBottom > 0 ? group.y + credentialSlot.y + slotVisualBottom : 0, secondaryAction.visible ? group.y + secondaryAction.y + secondaryAction.labelInkBottom : 0)
            TextMetrics {
                id: challengeInkMetrics
                font: composition.challengeText.font
                text: composition.challengeText.text
            }
            FontMetrics {
                id: challengeFontMetrics
                font: composition.challengeText.font
            }
            Column {
                id: identityGroup
                width: parent.width
                spacing: 0
                HarmonyMark {
                    id: harmonyMark
                    style: root.style
                    missing: root.controller.missingArt
                    anchors.horizontalCenter: parent.horizontalCenter
                }
            }
            Column {
                id: group
                width: identityGroup.width
                x: identityGroup.x
                y: identityGroup.height + root.style.markContentGap - composition.slotVisualTop
                transform: PositionShift {
                    id: groupShift
                    style: root.style
                    targetY: group.y + credentialSlot.y
                    animate: root.animatePositions
                }
                spacing: 0
                Item {
                    id: credentialSlot
                    width: parent.width
                    height: root.showPromptProgress || root.showPromptInstruction ? Math.max(root.style.fieldHeight, inlineStatus.implicitHeight) : root.showRecovery ? recovery.implicitHeight : root.showMethodInstruction ? methodInstruction.implicitHeight : root.style.fieldHeight
                    CredentialField {
                        id: credential
                        anchors.fill: parent
                        style: root.style
                        requestKey: root.controller.requestKey
                        prompt: root.controller.prompt
                        visible: root.showCredentialField
                        available: root.controller.showCredential
                        canSubmit: root.credentialSubmitReady
                        displayOnly: root.credentialDisplayOnly
                        pending: root.controller.pending
                        capsLock: root.controller.capsLock
                        echoResponse: root.controller.echoResponse
                        usernameEntry: root.usernameEntry
                        onSubmitted: response => {
                            // Forward only to the active adapter, never state/history.
                            root.controller.submit(response);
                        }
                    }
                    Text {
                        id: methodInstruction
                        opacity: contentEntrance.amount
                        width: parent.width
                        text: root.showMethodInstruction ? root.controller.message : ""
                        font.family: root.style.fontFamily
                        textFormat: Text.PlainText
                        font.pixelSize: root.style.quietSize
                        color: root.controller.error ? root.style.error : root.style.secondary
                        wrapMode: Text.Wrap
                        horizontalAlignment: Text.AlignHCenter
                        visible: root.showMethodInstruction && !root.showPromptInstruction && !root.showPromptProgress
                        Accessible.role: Accessible.StaticText
                        Accessible.name: text
                    }
                    Text {
                        id: recovery
                        opacity: contentEntrance.amount
                        width: parent.width
                        visible: root.showRecovery
                        text: root.powerHold ? root.controller.powerFailure || root.controller.powerStatus : root.showRecovery ? root.controller.message : ""
                        font.family: root.style.fontFamily
                        textFormat: Text.PlainText
                        font.pixelSize: root.style.quietSize
                        color: (root.powerHold ? root.controller.powerFailure.length > 0 : root.controller.error) ? root.style.error : root.style.secondary
                        wrapMode: Text.Wrap
                        horizontalAlignment: Text.AlignHCenter
                        Accessible.role: Accessible.StaticText
                        Accessible.name: text
                    }
                    StartupIndicator {
                        id: activityIndicator
                        opacity: contentEntrance.amount
                        style: root.style
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: parent.top
                        anchors.topMargin: root.style.activityTopInset
                        visible: root.passiveStartup && !root.showPromptProgress
                    }
                    StatusLabel {
                        id: inlineStatus
                        opacity: contentEntrance.amount
                        width: parent.width
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.verticalCenter: parent.verticalCenter
                        style: root.style
                        text: root.showPromptInstruction ? root.controller.message : root.statusText
                        error: root.showPromptInstruction && root.controller.error
                        inlineActivity: root.showPromptProgress
                        singleLine: root.showPromptProgress || (root.showPromptInstruction && root.controller.compactMethodInstruction)
                        visible: root.showPromptProgress || root.showPromptInstruction
                    }
                }
                Item {
                    width: root.style.px(1)
                    height: secondaryAction.visible
                        ? Math.max(0, root.style.spaceRelated - (credentialSlot.height - composition.challengeInkBottom) - secondaryAction.labelInkTop)
                        : 0
                }
                AuthButton {
                    id: secondaryAction
                    contentColor: root.style.secondary
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(implicitWidth, parent.width)
                    implicitHeight: root.style.px(26)
                    style: root.style
                    text: root.secondaryActionText
                    visible: text.length > 0
                    onClicked: root.secondaryActionRequested()
                }
                Item {
                    width: root.style.px(1)
                    height: fingerprint.visible ? root.style.fingerprintGap : 0
                }
                Loader {
                    id: fingerprint
                    anchors.horizontalCenter: parent.horizontalCenter
                    sourceComponent: root.fingerprintIndicator
                    visible: item !== null
                }
                Item {
                    width: root.style.px(1)
                    height: feedback.visible ? root.style.spaceRelated : 0
                }
                Text {
                    id: feedback
                    opacity: contentEntrance.amount
                    width: parent.width
                    height: Math.max(root.style.px(80), implicitHeight)
                    text: root.powerFeedback || (root.showMethodInstruction || root.showRecovery ? "" : root.controller.message)
                    font.family: root.style.fontFamily
                    visible: text.length > 0
                    textFormat: Text.PlainText
                    font.pixelSize: root.style.quietSize
                    color: root.powerFeedback || root.controller.error ? root.style.error : root.style.secondary
                    wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignHCenter
                    Accessible.role: Accessible.StaticText
                    Accessible.name: text
                }
            }
        }
    }
    AuthStyle {
        id: footerStyle
        sizeScale: root.style.sizeScale * root.style.footerSizeBoost
        light: root.style.light
        motionEnabled: root.style.motionEnabled
    }
    RowLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: root.style.px(16)
        spacing: footerStyle.spaceRelated
        AuthChoice {
            id: sessions
            style: footerStyle
            alignMenuLeft: true
            visible: root.controller.isGreeter && root.controller.sessions.length > 1
            options: root.controller.sessions
            selectedValue: root.controller.session
            accessibleLabel: "Session"
            enabled: !root.controller.pending && !root.controller.startup && !root.controller.powerPending
            onChosen: value => root.controller.chooseSession(value)
        }
        AuthChoice {
            id: accounts
            style: footerStyle
            alignMenuLeft: true
            visible: root.controller.isGreeter && root.accountPickerVisible && options.length > 0
            options: root.controller.accounts
            selectedValue: root.controller.account
            accessibleLabel: "Account"
            enabled: root.accountChoiceEnabled && !root.controller.startup && !root.controller.powerPending
            onChosen: value => root.controller.chooseAccount(value)
        }
        AuthButton {
            style: footerStyle
            text: "Other..."
            visible: root.otherAccountAvailable
            onClicked: root.controller.chooseOtherAccount()
        }
        Item {
            Layout.fillWidth: true
        }
        AuthChoice {
            id: layouts
            style: footerStyle
            options: root.controller.layouts
            selectedValue: root.controller.layout
            displayText: root.controller.layoutLabel
            accessibleLabel: "Keyboard layout (simulated)"
            visible: root.controller.layoutAvailable && root.controller.layouts.length > 0
            onChosen: value => root.controller.chooseLayout(value)
        }
        PowerMenu {
            id: power
            style: footerStyle
            failure: root.controller.powerFailure
            status: root.controller.powerStatus
            pending: root.controller.powerPending
            restartAvailable: root.controller.restartAvailable
            shutdownAvailable: root.controller.shutdownAvailable
            suspendAvailable: root.controller.suspendAvailable
            visible: root.controller.powerAvailable
            onRequested: action => {
                root.clearDraft();
                if (root.controller.requestPower(action) === false)
                    power.rejectRequest();
            }
        }
    }
}

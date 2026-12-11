pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic as Controls
import "../components" as Shared

FocusScope {
    id: root
    required property var style
    required property var controller
    property bool showBounds: false
    property bool previewToolsEnabled: false
    property bool cleanPreview: false
    // Session lockers supply their own opaque wallpaper backing. Greeters use
    // the neutral canvas without depending on user-home state.
    property bool backgroundVisible: true
    // Method switching belongs with the challenge, not in the screen footer.
    property string secondaryActionText: ""
    signal secondaryActionRequested
    signal cleanPreviewRequested
    signal previewPositionRequested(real pixels)
    signal previewSpacingRequested(real pixels)
    property string startupVariant: "pulse"
    property string statusPlacement: "lower"
    property bool unifiedPrompt: false
    property bool keepCredentialWhilePending: false
    property bool motionReady: false
    property bool phaseMotionArmed: false
    readonly property bool animatePositions: motionReady && phaseMotionArmed && visible && style.motionEnabled
    readonly property bool passiveStartup: controller.startup
    readonly property bool inlineStartup: passiveStartup && startupVariant === "inline"
    readonly property bool showPromptProgress: unifiedPrompt && (passiveStartup || (controller.pending && !keepCredentialWhilePending))
    readonly property bool showPromptInstruction: unifiedPrompt && !showPromptProgress && controller.methodInstructionWaiting
    readonly property string statusText: passiveStartup ? "Starting session…" : controller.pending ? "Verifying…" : ""
    readonly property bool showSeparateStatus: statusText.length > 0 && !showPromptProgress
    readonly property bool statusAtIdentity: statusPlacement === "identity" && !inlineStartup && showSeparateStatus
    readonly property bool showRecovery: !controller.available && !controller.showCredential && controller.message.length > 0
    readonly property rect blockBounds: Qt.rect(composition.x, viewport.y + compositionShift.shownY - viewport.contentY, composition.width, composition.height)
    readonly property rect fieldBounds: Qt.rect(composition.x + group.x, viewport.y + compositionShift.shownY + groupShift.shownY - viewport.contentY, credentialSlot.width, credentialSlot.height)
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
    onStartupVariantChanged: settlePositionMotion()
    onStatusPlacementChanged: settlePositionMotion()
    function clearDraft() {
        credential.clearDraft();
    }
    function focusInput() {
        if (!visible)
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
        positionControl.closeMenu();
    }
    function resetView() {
        clearDraft();
        closeMenus();
        viewport.contentY = 0;
        Qt.callLater(focusInput);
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
        function onCredentialGapChanged() {
            root.settlePositionMotion();
        }
        function onCompositionOffsetChanged() {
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
            root.resetView();
        }
    }
    Shared.ContentEntrance {
        id: contentEntrance
        active: root.visible
        animationsEnabled: root.animatePositions
    }
    Keys.onEscapePressed: event => {
        if (layouts.opened || accounts.opened || sessions.opened || power.opened || positionControl.opened)
            closeMenus();
        else if (cleanPreview)
            cleanPreviewRequested();
        event.accepted = true;
    }
    Rectangle {
        anchors.fill: parent
        color: root.style.background
        visible: root.backgroundVisible
    }
    Flickable {
        id: viewport
        anchors.fill: parent
        anchors.bottomMargin: root.style.px(64)
        contentWidth: width
        contentHeight: Math.max(height, composition.y + composition.height + root.style.px(24), feedback.visible ? composition.y + group.y + feedback.y + feedback.implicitHeight + root.style.px(24) : 0)
        boundsBehavior: Flickable.StopAtBounds
        onMovementStarted: root.closeMenus()
        clip: true
        Item {
            id: composition
            width: Math.min(root.style.scaledFieldWidth, Math.max(root.style.px(120), viewport.width - root.style.px(40)))
            height: visualBottom
            x: Math.round((viewport.width - width) / 2)
            // Center on the whole canvas, not the footer-reduced scroll viewport.
            y: Math.max(root.style.px(24), Math.round((root.height - height) / 2 + root.style.scaledCompositionOffset))
            transform: PositionShift {
                id: compositionShift
                style: root.style
                targetY: composition.y
                animate: root.animatePositions
            }
            readonly property real slotVisualBottom: root.showPromptProgress || root.showPromptInstruction ? credentialSlot.height : root.showRecovery ? recovery.height : root.controller.showCredential ? credentialSlot.height : root.inlineStartup ? inlineStatus.y + inlineStatus.height : root.passiveStartup ? activityIndicator.y + activityIndicator.height : root.controller.methodInstructionWaiting ? methodInstruction.y + methodInstruction.height : 0
            // Measure visible ink, not a label's line box or a button's hit target.
            readonly property real iconPromptGap: Math.max(0, (root.statusAtIdentity ? identityGroup.y + identityStatus.y + identityStatus.inkTop : group.y + lowerStatus.y + lowerStatus.inkTop) - (identityGroup.y + harmonyMark.y + harmonyMark.height))
            readonly property var challengeText: root.showRecovery ? recovery : methodInstruction
            readonly property real challengeInkBottom: root.showRecovery || root.controller.methodInstructionWaiting
                ? challengeText.y + challengeText.baselineOffset + challengeInkMetrics.tightBoundingRect.y + challengeInkMetrics.tightBoundingRect.height
                    + (challengeText.lineCount > 1 ? Math.max(0, challengeText.contentHeight - challengeFontMetrics.height) : 0)
                : credentialSlot.height
            // Empty field/feedback reservations must not bias the visual center.
            readonly property real visualBottom: Math.max(harmonyMark.y + harmonyMark.height, identityStatus.visible ? identityStatus.y + identityStatus.height : 0, lowerStatus.visible ? group.y + lowerStatus.y + lowerStatus.height : 0, slotVisualBottom > 0 ? group.y + credentialSlot.y + slotVisualBottom : 0, secondaryAction.visible ? group.y + secondaryAction.y + secondaryAction.labelInkBottom : 0)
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
                Item {
                    width: root.style.px(1)
                    height: identityStatus.visible ? root.style.spaceRelated : 0
                }
                StatusLabel {
                    id: identityStatus
                    width: parent.width
                    style: root.style
                    text: root.statusText
                    visible: root.statusAtIdentity
                }
            }
            Column {
                id: group
                opacity: contentEntrance.amount
                width: identityGroup.width
                x: identityGroup.x
                // Pixel gap is independent of canvas size and the overall center.
                y: Math.max(identityGroup.height + root.style.spaceGroup, harmonyMark.height + root.style.scaledCredentialGap - credentialSlot.y)
                transform: PositionShift {
                    id: groupShift
                    style: root.style
                    targetY: group.y + credentialSlot.y
                    animate: root.animatePositions
                }
                spacing: 0
                StatusLabel {
                    id: lowerStatus
                    width: parent.width
                    style: root.style
                    text: root.statusText
                    visible: root.showSeparateStatus && !root.statusAtIdentity && !root.inlineStartup
                }
                Item {
                    width: root.style.px(1)
                    height: lowerStatus.visible ? root.style.spaceRelated : 0
                }
                Item {
                    id: credentialSlot
                    width: parent.width
                    height: root.showPromptProgress || root.showPromptInstruction ? Math.max(root.style.fieldHeight, inlineStatus.implicitHeight) : root.showRecovery ? recovery.implicitHeight : root.controller.methodInstructionWaiting ? methodInstruction.implicitHeight : root.style.fieldHeight
                    CredentialField {
                        id: credential
                        anchors.fill: parent
                        style: root.style
                        requestKey: root.controller.requestKey
                        prompt: root.controller.prompt
                        visible: root.controller.showCredential && !root.showPromptProgress
                        available: root.controller.showCredential
                        pending: root.controller.pending
                        opacity: root.keepCredentialWhilePending && pending ? 0.65 : 1
                        Behavior on opacity {
                            enabled: root.keepCredentialWhilePending && root.style.motionEnabled
                            NumberAnimation {
                                duration: 80
                                easing.type: Easing.OutQuad
                            }
                        }
                        capsLock: root.controller.capsLock
                        echoResponse: root.controller.echoResponse
                        onSubmitted: response => {
                            // Forward only to the active adapter, never state/history.
                            root.controller.submit(response);
                        }
                    }
                    Text {
                        id: methodInstruction
                        width: parent.width
                        text: root.controller.methodInstructionWaiting ? root.controller.message : ""
                        textFormat: Text.PlainText
                        font.pixelSize: root.style.quietSize
                        color: root.style.secondary
                        wrapMode: Text.Wrap
                        horizontalAlignment: Text.AlignHCenter
                        visible: root.controller.methodInstructionWaiting && !root.showPromptInstruction && !root.showPromptProgress
                        Accessible.role: Accessible.StaticText
                        Accessible.name: text
                    }
                    Text {
                        id: recovery
                        width: parent.width
                        visible: root.showRecovery
                        text: root.showRecovery ? root.controller.message : ""
                        textFormat: Text.PlainText
                        font.pixelSize: root.style.quietSize
                        color: root.controller.error ? root.style.error : root.style.secondary
                        wrapMode: Text.Wrap
                        horizontalAlignment: Text.AlignHCenter
                        Accessible.role: Accessible.StaticText
                        Accessible.name: text
                    }
                    StartupIndicator {
                        id: activityIndicator
                        style: root.style
                        variant: root.startupVariant
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: parent.top
                        anchors.topMargin: root.style.activityTopInset
                        visible: root.passiveStartup && !root.inlineStartup && !root.showPromptProgress
                    }
                    StatusLabel {
                        id: inlineStatus
                        width: parent.width
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: root.unifiedPrompt ? parent.top : undefined
                        anchors.verticalCenter: root.unifiedPrompt ? undefined : parent.verticalCenter
                        style: root.style
                        text: root.showPromptInstruction ? root.controller.message : root.statusText
                        inlineActivity: root.passiveStartup
                        singleLine: root.showPromptProgress || (root.showPromptInstruction && root.controller.compactMethodInstruction)
                        visible: root.inlineStartup || root.showPromptProgress || root.showPromptInstruction
                    }
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: -root.style.px(4)
                        color: "transparent"
                        border.width: root.style.px(1)
                        border.color: root.style.secondary
                        visible: root.showBounds
                    }
                }
                Item {
                    width: root.style.px(1)
                    height: secondaryAction.visible
                        ? Math.max(0, composition.iconPromptGap - (credentialSlot.height - composition.challengeInkBottom) - secondaryAction.labelInkTop)
                        : root.style.spaceRelated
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
                    height: feedback.visible ? root.style.spaceAttached : 0
                }
                Text {
                    id: feedback
                    width: parent.width
                    height: Math.max(root.style.px(80), implicitHeight)
                    text: root.controller.message
                    visible: text.length > 0 && !root.controller.methodInstructionWaiting && !root.showRecovery
                    textFormat: Text.PlainText
                    font.pixelSize: root.style.quietSize
                    color: root.controller.error ? root.style.error : root.style.secondary
                    wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignHCenter
                    Accessible.role: Accessible.StaticText
                    Accessible.name: text
                }
            }
            Rectangle {
                anchors.fill: parent
                color: "transparent"
                border.width: root.style.px(1)
                border.color: root.style.secondary
                visible: root.showBounds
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
            visible: root.controller.isGreeter
            options: root.controller.accounts
            selectedValue: root.controller.account
            accessibleLabel: "Account"
            enabled: !root.controller.startup && !root.controller.powerPending
            onChosen: value => root.controller.chooseAccount(value)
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
        PreviewPosition {
            id: positionControl
            style: footerStyle
            value: root.style.credentialGap
            offsetValue: root.style.compositionOffset
            visible: root.previewToolsEnabled
            onMoved: value => root.previewSpacingRequested(value)
            onOffsetMoved: value => root.previewPositionRequested(value)
        }
        AuthButton {
            style: footerStyle
            iconName: "expand"
            visible: root.previewToolsEnabled && !root.cleanPreview
            Accessible.name: "Clean fullscreen preview"
            Controls.ToolTip.visible: hovered && visible
            Controls.ToolTip.text: "Clean fullscreen preview · Esc restores controls"
            Controls.ToolTip.delay: root.style.tooltipDelay
            onClicked: root.cleanPreviewRequested()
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

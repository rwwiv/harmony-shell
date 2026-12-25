pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls

FocusScope {
    id: root

    required property var style
    property bool pending: false
    property bool available: true
    property bool canSubmit: true
    property bool displayOnly: false
    // The preview supplies this state; this is not a native Caps Lock observer.
    property bool capsLock: false
    property bool echoResponse: false
    property bool usernameEntry: false
    readonly property string maskGlyph: "●"
    readonly property real promptInset: 4
    property string prompt: "Password"
    property string requestKey: ""
    readonly property bool revealed: echoResponse || draftState.revealRequested
    // A clear replaces the editor, so callers must not retain this object.
    readonly property Controls.TextField input: editor.item as Controls.TextField
    readonly property bool accepting: !displayOnly && available && !pending && !draftState.submittedOnce
    readonly property bool awaitingSubmit: !canSubmit && !pending
    readonly property bool keyboardFocus: input !== null && input.activeFocus && (input.focusReason === Qt.TabFocusReason || input.focusReason === Qt.BacktabFocusReason || input.focusReason === Qt.ShortcutFocusReason)
    property bool waitingVisible: false

    signal submitted(string response)

    implicitWidth: style.scaledFieldWidth
    implicitHeight: style.fieldHeight

    function clearDraft(preserveMask = false) {
        if (displayOnly)
            return;
        const restoreFocus = input !== null && input.activeFocus;
        draftState.revealRequested = false;
        if (!preserveMask) {
            draftState.submittedLength = 0;
            draftState.submittedMaskX = 0;
        }
        // Withdrawal and request replacement can arrive in either order.
        // A fresh editor has no history to discard a second time.
        if (!input || (!draftState.edited && !input.inputMethodComposing && !input.preeditText))
            return;
        // Reset history immediately, before Loader schedules destruction.
        input.maximumLength = 0;
        input.clear();
        // Replacing the native editor discards both undo and redo, including
        // history left after the user has already deleted every character.
        editor.active = false;
        draftState.edited = false;
        editor.active = true;
        if (restoreFocus)
            focusInput();
    }

    function focusInput() {
        if (visible && accepting && input !== null)
            input.forceActiveFocus(Qt.OtherFocusReason);
    }

    function toggleReveal() {
        if (!accepting || !canSubmit || echoResponse)
            return;
        focusInput();
        draftState.revealRequested = !draftState.revealRequested;
    }

    function submit() {
        if (!accepting || input === null)
            return;
        if (!canSubmit) {
            notReadyFlash.restart();
            focusInput();
            return;
        }
        let response = input.text;
        draftState.submittedLength = input.length;
        // Capture the rendered origin before clearing the editor or moving
        // focus. TextInput may have scrolled horizontally.
        draftState.submittedMaskX = root.revealed ? 0 : input.positionToRectangle(0).x;
        draftState.submittedOnce = true;
        draftState.revealRequested = false;
        if (visible)
            forceActiveFocus(Qt.OtherFocusReason);
        clearDraft(true);
        try {
            submitted(response);
        } finally {
            response = "";
        }
    }

    function blocksExport(event) {
        return event.matches(StandardKey.Copy) || event.matches(StandardKey.Cut) || event.key === Qt.Key_Menu || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier));
    }

    onRequestKeyChanged: {
        notReadyFlash.stop();
        draftState.submittedOnce = false;
        clearDraft();
    }
    onAvailableChanged: {
        if (!available) {
            notReadyFlash.stop();
            clearDraft();
        }
    }
    onCanSubmitChanged: if (canSubmit)
        notReadyFlash.stop()
    onPendingChanged: {
        waitingVisible = false;
        if (!pending) {
            draftState.submittedOnce = false;
            draftState.submittedLength = 0;
            draftState.submittedMaskX = 0;
        }
    }
    onActiveFocusChanged: {
        if (!activeFocus)
            draftState.revealRequested = false;
    }
    Component.onDestruction: editor.active = false

    QtObject {
        id: draftState
        property bool edited: false
        property bool revealRequested: false
        property bool submittedOnce: false
        property int submittedLength: 0
        property real submittedMaskX: 0
    }

    Timer {
        id: notReadyFlash
        interval: root.style.stateDuration
    }
    Timer {
        interval: root.style.pendingDelay
        running: root.pending
        onTriggered: root.waitingVisible = true
    }

    Connections {
        target: root.Window.window
        function onActiveChanged() {
            if (!root.Window.window.active)
                draftState.revealRequested = false;
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: root.style.corner
        color: root.style.credentialField
        border.width: root.style.px(1)
        border.color: root.style.edge
        Rectangle {
            anchors.fill: parent
            anchors.margins: -root.style.px(3)
            radius: parent.radius + root.style.px(3)
            color: "transparent"
            border.width: root.style.focusWidth
            border.color: root.style.focus
            visible: root.keyboardFocus && root.accepting
        }
    }

    Loader {
        id: editor
        active: !root.displayOnly
        anchors.left: parent.left
        anchors.leftMargin: root.style.spaceRelated
        anchors.right: capsIndicator.left
        anchors.rightMargin: root.style.spaceAttached
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        focus: true

        sourceComponent: Component {
            Controls.TextField {
                id: responseInput
                objectName: "credentialInput"
                onTextChanged: draftState.edited = true
                enabled: root.accepting
                focus: true
                activeFocusOnTab: true
                echoMode: root.revealed ? TextInput.Normal : TextInput.Password
                passwordCharacter: root.maskGlyph
                passwordMaskDelay: 0
                inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                selectByMouse: false
                persistentSelection: false
                Controls.ContextMenu.menu: null
                onPressAndHold: event => event.accepted = true
                font.family: root.style.fontFamily
                font.pixelSize: root.style.contentSize
                color: enabled ? root.style.foreground : root.style.disabled
                selectionColor: root.style.palette.button.focus
                selectedTextColor: root.style.foreground
                verticalAlignment: TextInput.AlignVCenter
                padding: 0
                leftPadding: root.promptInset
                background: null
                clip: true
                Accessible.name: root.prompt
                Accessible.passwordEdit: !root.usernameEntry
                Keys.onShortcutOverride: event => {
                    if (root.blocksExport(event))
                        event.accepted = true;
                }
                Keys.onPressed: event => {
                    if (root.blocksExport(event)) {
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        event.accepted = true;
                        if (!event.isAutoRepeat)
                            root.submit();
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: root.revealed
                    acceptedButtons: Qt.LeftButton
                    cursorShape: Qt.IBeamCursor
                    // Keyboard selection is useful for replacing a response.
                    // In Normal echo mode Qt exports it to the primary clipboard
                    // on left-button release, even with selectByMouse disabled.
                    // Own those pointer events while revealed; masked mode keeps
                    // Qt's native handling and its built-in export protection.
                    onPressed: mouse => {
                        responseInput.forceActiveFocus(Qt.MouseFocusReason);
                        // Qt's QML metadata exposes inputMethod only as QObject.
                        // qmllint disable missing-property
                        Qt.inputMethod.commit();
                        // qmllint enable missing-property
                        responseInput.cursorPosition = responseInput.positionAt(mouse.x, mouse.y);
                        responseInput.deselect();
                    }
                    onDoubleClicked: mouse => mouse.accepted = true
                    onPressAndHold: mouse => mouse.accepted = true
                }
                Component.onDestruction: {
                    // The editor's destruction also discards its undo buffer.
                    maximumLength = 0;
                    clear();
                }
            }
        }
    }

    Text {
        anchors.fill: editor
        anchors.leftMargin: root.promptInset
        visible: !root.pending && !root.input?.length && !root.input?.preeditText
        text: root.prompt
        font.family: root.style.fontFamily
        textFormat: Text.PlainText
        font.pixelSize: root.style.contentSize
        color: root.style.secondary
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        Accessible.ignored: true
    }

    Item {
        anchors.fill: editor
        visible: root.pending && !root.echoResponse && draftState.submittedLength > 0
        clip: true
        Accessible.ignored: true
        Controls.TextField {
            width: parent.width
            height: parent.height
            // Restore the original mask origin without retaining the secret.
            x: draftState.submittedMaskX - positionToRectangle(0).x
            text: "x".repeat(Math.min(draftState.submittedLength, 128))
            echoMode: TextInput.Password
            passwordCharacter: root.maskGlyph
            passwordMaskDelay: 0
            autoScroll: false
            enabled: false
            readOnly: true
            font.family: root.style.fontFamily
            font.pixelSize: root.style.contentSize
            color: root.style.disabled
            verticalAlignment: TextInput.AlignVCenter
            padding: 0
            leftPadding: root.promptInset
            background: null
            Accessible.ignored: true
        }
    }

    Item {
        id: capsIndicator
        width: root.style.px(16)
        height: parent.height
        anchors.right: revealButton.left
        anchors.rightMargin: root.style.spaceAttached
        Accessible.role: Accessible.StaticText
        Accessible.name: "Caps Lock is on (simulated)"
        Accessible.ignored: !root.capsLock

        AuthIcon {
            style: root.style
            anchors.centerIn: parent
            visible: root.capsLock
            kind: "caps"
            color: root.available ? root.style.secondary : root.style.disabled
            Accessible.ignored: true
        }
    }

    AuthButton {
        id: revealButton
        anchors.right: submitButton.left
        anchors.verticalCenter: parent.verticalCenter
        width: root.style.px(32)
        height: root.style.px(32)
        style: root.style
        text: ""
        iconName: root.revealed ? "eye-off" : "eye"
        quiet: true
        selected: root.revealed
        enabled: root.accepting && root.canSubmit && !root.echoResponse
        disabledContentColor: root.awaitingSubmit && !root.echoResponse ? contentColor : root.style.disabled
        Accessible.ignored: root.displayOnly
        Accessible.name: root.revealed ? "Conceal response" : "Reveal response"
        onClicked: root.toggleReveal()
    }

    AuthButton {
        id: submitButton
        anchors.right: parent.right
        anchors.rightMargin: root.style.spaceAttached
        anchors.verticalCenter: parent.verticalCenter
        width: root.style.px(32)
        height: root.style.px(32)
        style: root.style
        text: ""
        iconName: root.pending && root.waitingVisible ? "" : "submit"
        quiet: true
        enabled: root.accepting
        contentColor: notReadyFlash.running ? root.style.error : root.style.foreground
        disabledContentColor: root.awaitingSubmit ? contentColor : root.style.disabled
        Accessible.ignored: root.displayOnly
        Accessible.name: root.pending ? "Submitting response" : "Submit response"
        onClicked: root.submit()
        StartupIndicator {
            style: root.style
            variant: "pending"
            anchors.centerIn: parent
            visible: root.pending && root.waitingVisible
        }
    }
}

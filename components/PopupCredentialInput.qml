pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls

Controls.TextField {
    id: root
    property int characterLimit: 32767
    signal commitRequested

    function discardDraft() {
        // clear() alone leaves undo history, even after deleting the last character.
        maximumLength = 0;
        clear();
        maximumLength = Qt.binding(() => root.characterLimit);
    }
    function blocksExport(event) {
        return event.matches(StandardKey.Copy) || event.matches(StandardKey.Cut) || event.key === Qt.Key_Menu || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier));
    }

    maximumLength: characterLimit
    passwordMaskDelay: 0
    inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
    selectByMouse: false
    persistentSelection: false
    Controls.ContextMenu.menu: null
    onPressAndHold: event => event.accepted = true
    Accessible.passwordEdit: true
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
                root.commitRequested();
        }
    }
    MouseArea {
        anchors.fill: parent
        enabled: root.echoMode === TextInput.Normal
        acceptedButtons: Qt.LeftButton
        cursorShape: Qt.IBeamCursor
        // Normal echo exports keyboard selections to PRIMARY on left release.
        // Own the gesture while visible, leaving paste and masked editing native.
        onPressed: mouse => {
            root.forceActiveFocus(Qt.MouseFocusReason);
            // qmllint disable missing-property
            Qt.inputMethod.commit();
            // qmllint enable missing-property
            root.cursorPosition = root.positionAt(mouse.x, mouse.y);
            root.deselect();
        }
        onDoubleClicked: mouse => mouse.accepted = true
        onPressAndHold: mouse => mouse.accepted = true
    }
}

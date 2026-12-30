pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: root

    required property var style
    required property color ink
    property TextInput nativeInput: null
    property int submittedLength: 0
    property real submittedOrigin: 0

    readonly property real pitch: style.passwordDotPitch
    readonly property real dotInset: (pitch - style.passwordDotSize) / 2
    // Depend on native layout changes as well as the edit, including scroll
    // when the caret moves but the password length stays the same.
    readonly property var dots: {
        if (!visible || width <= 0)
            return [];

        const layout = nativeInput?.cursorRectangle;
        const count = nativeInput ? nativeInput.length : submittedLength;
        const composing = nativeInput?.preeditText.length > 0;
        const leadingOverflow = count > 0 && cellX(0, composing) + dotInset < 0;
        const first = nativeInput
            ? Math.max(0, nativeInput.positionAt(0, layout.y) - 1)
            : Math.max(0, Math.floor(-submittedOrigin / pitch));
        const end = Math.min(count, first + Math.ceil(width / pitch) + 2);
        const dots = [];
        for (let index = first; index < end; index++) {
            const left = cellX(index, composing) + dotInset;
            if (left >= 0 && left + style.passwordDotSize <= width)
                dots.push({x: left, opacity: leadingOverflow ? 0.25 + 0.75 * Math.min(1, left / (2 * pitch)) : 1});
        }
        return dots;
    }

    function cellX(index: int, composing: bool): real {
        if (!nativeInput)
            return submittedOrigin + index * pitch;
        // positionToRectangle omits the editor's left padding.
        const afterPreedit = composing && index >= nativeInput.cursorPosition;
        const position = nativeInput.positionToRectangle(afterPreedit ? index + 1 : index);
        return nativeInput.leftPadding + position.x - (afterPreedit ? pitch : 0);
    }

    clip: true
    Accessible.ignored: true

    Repeater {
        model: root.dots
        Rectangle {
            required property var modelData
            x: modelData.x
            opacity: modelData.opacity
            anchors.verticalCenter: parent.verticalCenter
            width: root.style.passwordDotSize
            height: width
            radius: width / 2
            antialiasing: true
            color: root.ink
        }
    }
}

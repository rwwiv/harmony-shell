pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import QtQuick.Layouts
import "components"
import "components/PanelStyle.js" as Style

Controls.Control {
    id: root
    property bool animationsEnabled: true
    property string errorText: ""
    property bool busy: false
    property int selectedIndex: 0
    property string cachedMode: "screenshot"
    property bool pointerActive: false
    property point pointerPosition: Qt.point(-1, -1)
    readonly property int activeCandidate: dropdown.visible ? choices.currentIndex : -1
    property Item popupHost: Controls.Overlay.overlay
    readonly property var candidates: [
        {
            label: "Screenshot",
            mode: "screenshot"
        },
        {
            label: "Screen recording",
            mode: "record"
        },
        {
            label: "Text extraction",
            mode: "text"
        },
        {
            label: "Color",
            mode: "color"
        }
    ]
    readonly property string mode: candidates[selectedIndex].mode
    readonly property bool desktopAudio: desktop.checked
    readonly property bool microphoneAudio: microphone.checked
    readonly property Item dropdownSurface: dropdown.surface
    readonly property alias actionDropdown: dropdown
    signal committed(string mode, bool desktop, bool microphone)
    signal dismissed
    implicitWidth: mode === "record" ? 680 : 360
    implicitHeight: contents.implicitHeight + 32
    padding: 16

    function reset(requestedMode = "") {
        dropdown.close();
        const index = candidates.findIndex(candidate => candidate.mode === (requestedMode || cachedMode));
        selectedIndex = index >= 0 ? index : 0;
        pointerActive = false;
        desktop.checked = false;
        microphone.checked = false;
        okButton.forceActiveFocus(Qt.TabFocusReason);
    }
    function closeDropdown() {
        dropdown.close();
    }
    function usePointer(index) {
        pointerActive = true;
        if (index >= 0)
            choices.currentIndex = index;
    }
    function trackPointer(position) {
        if (pointerPosition.x >= 0 && (position.x !== pointerPosition.x || position.y !== pointerPosition.y)) {
            pointerActive = true;
            if (dropdown.visible) {
                const local = choices.mapFromItem(null, position.x, position.y);
                const index = choices.indexAt(local.x, local.y + choices.contentY);
                if (index >= 0)
                    choices.currentIndex = index;
            }
        }
        pointerPosition = position;
    }
    function commit() {
        pointerActive = false;
        if (!busy && !dropdown.visible)
            committed(mode, mode === "record" && desktopAudio, mode === "record" && microphoneAudio);
    }
    // Forward from buttons before their own Return handling. Popup keys stay
    // with its list: choosing a candidate must never also submit the menu.
    Keys.onReturnPressed: event => {
        event.accepted = true;
        if (!event.isAutoRepeat)
            commit();
    }
    Keys.onEnterPressed: event => {
        event.accepted = true;
        if (!event.isAutoRepeat)
            commit();
    }
    Keys.onEscapePressed: dismissed()
    Keys.onPressed: event => {
        pointerActive = false;
        event.accepted = event.isAutoRepeat && event.key === Qt.Key_Space;
    }
    HoverHandler {
        parent: root.popupHost
        // Enter/map establishes a baseline; only subsequent scene movement
        // takes ownership from the keyboard. Local geometry can move under it.
        onHoveredChanged: {
            if (hovered)
                root.pointerPosition = point.scenePosition;
        }
        onPointChanged: {
            if (hovered)
                root.trackPointer(point.scenePosition);
        }
    }
    background: Item {
        // Preserve the square seam and absent outline at the screen edge.
        clip: true
        Rectangle {
            objectName: "captureFrame"
            width: parent.width
            radius: Style.popupOuterRadius * PopupStyle.cornerScale
            height: parent.height + Math.max(1, radius)
            color: PopupStyle.popupSurface
            border.width: 1
            border.color: PopupStyle.popupEdge
        }
    }
    contentItem: Column {
        id: contents
        spacing: Style.smallSpacing
        RowLayout {
            width: parent.width
            spacing: Style.compactSpacing
            enabled: !root.busy
            CaptureActionRow {
                id: actionButton
                animationsEnabled: root.animationsEnabled
                interaction: root
                objectName: "capture.actions"
                Layout.fillWidth: true
                text: root.candidates[root.selectedIndex].label
                disclosure: true
                expanded: dropdown.visible
                Keys.forwardTo: [root]
                Keys.onDownPressed: {
                    root.pointerActive = false;
                    dropdown.open();
                }
                onClicked: dropdown.visible ? dropdown.close() : dropdown.open()
                trailingComponent: Component {
                    Text {
                        text: dropdown.visible ? "▴" : "▾"
                        color: Style.foreground
                    }
                }
            }
            CaptureActionRow {
                id: desktop
                animationsEnabled: root.animationsEnabled
                interaction: root
                objectName: "capture.desktop"
                visible: root.mode === "record"
                checkable: true
                text: "Desktop audio: " + (checked ? "On" : "Off")
                Accessible.checkable: true
                Accessible.checked: checked
                Keys.forwardTo: [root]
            }
            CaptureActionRow {
                id: microphone
                animationsEnabled: root.animationsEnabled
                interaction: root
                objectName: "capture.microphone"
                visible: root.mode === "record"
                checkable: true
                text: "Microphone: " + (checked ? "On" : "Off")
                Accessible.checkable: true
                Accessible.checked: checked
                Keys.forwardTo: [root]
            }
            CaptureActionRow {
                id: okButton
                animationsEnabled: root.animationsEnabled
                interaction: root
                objectName: "capture.commit"
                text: "OK"
                Keys.forwardTo: [root]
                onClicked: root.commit()
            }
        }
        Text {
            objectName: "capture.error"
            x: Style.innerInset
            width: parent.width - 2 * Style.innerInset
            visible: root.errorText !== ""
            text: root.errorText
            textFormat: Text.PlainText
            color: Style.foreground
            font.pixelSize: Style.secondarySize
            wrapMode: Text.Wrap
        }
    }
    FloatingDropdown {
        id: dropdown
        animationsEnabled: root.animationsEnabled
        trigger: actionButton
        host: root.popupHost
        onOpened: {
            root.pointerActive = false;
            choices.currentIndex = root.selectedIndex;
            choices.forceActiveFocus(Qt.PopupFocusReason);
        }
        contentItem: ListView {
            id: choices
            objectName: "capture.candidates"
            implicitHeight: Math.min(count, Style.popupChoiceVisibleRows) * Style.popupChoiceRowHeight
            clip: true
            model: root.candidates
            boundsBehavior: Flickable.StopAtBounds
            keyNavigationEnabled: true
            keyNavigationWraps: true
            highlightMoveDuration: 0
            onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
            Controls.ScrollBar.vertical: PopupScrollIndicator {
                view: choices
            }
            HoverHandler {
                onHoveredChanged: {
                    if (hovered)
                        root.pointerPosition = point.scenePosition;
                }
                onPointChanged: {
                    if (hovered)
                        root.trackPointer(point.scenePosition);
                }
            }
            function choose(index) {
                root.pointerActive = false;
                root.selectedIndex = index;
                root.cachedMode = root.mode;
                dropdown.close();
            }
            Keys.onPressed: event => {
                root.pointerActive = false;
                event.accepted = false;
            }
            Keys.onReturnPressed: choose(currentIndex)
            Keys.onEnterPressed: choose(currentIndex)
            Keys.onSpacePressed: choose(currentIndex)
            Keys.onEscapePressed: {
                dropdown.close();
                root.dismissed();
            }
            delegate: CaptureActionRow {
                animationsEnabled: root.animationsEnabled
                required property var modelData
                required property int index
                objectName: "capture.candidate." + modelData.mode
                width: choices.width
                height: Style.popupChoiceRowHeight
                text: modelData.label
                grouped: true
                interaction: root
                candidateIndex: index
                focusPolicy: Qt.NoFocus
                onClicked: choices.choose(index)
            }
        }
    }
}

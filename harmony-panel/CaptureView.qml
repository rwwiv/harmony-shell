pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import QtQuick.Controls.Basic as Controls
import "components"
import "components/PanelStyle.js" as Style
import "CaptureGlyphs.js" as Glyphs

Controls.Control {
    id: root
    property bool animationsEnabled: true
    property bool focusFollowsPointer: false
    property real sizeScale: 1
    property string errorText: ""
    property string failure: ""
    property bool busy: false
    property var recording: null
    property int selectedIndex: 0
    property string cachedMode: "screenshot"
    property bool pointerActive: false
    property point pointerPosition: Qt.point(-1, -1)
    property bool desktopAudio: false
    property bool microphoneAudio: false
    property bool optionsHeld: false
    property bool statusReserved: false
    property Item popupHost: root
    readonly property var candidates: [
        {
            label: "Screenshot",
            mode: "screenshot",
            glyph: "corners"
        },
        {
            label: "Record",
            mode: "record",
            glyph: "ring"
        },
        {
            label: "Extract text",
            mode: "text",
            glyph: "text"
        },
        {
            label: "Pick color",
            mode: "color",
            glyph: "pipette"
        }
    ]
    readonly property string mode: candidates[selectedIndex].mode
    readonly property var recordingActive: recording ? recording.active : false
    readonly property bool stopPending: recording ? recording.stopBusy : false
    readonly property bool recordOptions: recordingActive === false && (mode === "record" || optionsHeld)
    readonly property string reading: phrase(selectedIndex)
    readonly property string fragment: errorText || (failure ? failureFragment() : recordingActive === null ? "Recording status unknown" : "")
    readonly property real stripHeight: Style.osdHeight * sizeScale
    readonly property real rowGap: Style.spaceRelated * sizeScale
    readonly property real readingX: (Style.osdCommandInset + 4 * (Style.osdCommandSize + Style.osdCommandInset) - Style.osdCommandInset + Style.innerInset * Style.osdScale) * sizeScale
    readonly property real readingInset: 15.5 * Style.osdScale * sizeScale
    readonly property real widestPhrase: Math.max(...candidates.map((candidate, index) => metricsFor(candidate.label)), metricsFor("Stop recording"), metricsFor("Saving recording"))
    readonly property real mainY: height - stripHeight
    readonly property real mainWidth: readingX + widestPhrase + readingInset
    signal committed(string mode, bool desktop, bool microphone)
    signal stopRequested
    signal dismissed
    implicitWidth: Math.max(mainWidth, recordOptions ? options.width : 0)
    implicitHeight: stripHeight + (statusReserved || fragment ? stripHeight + rowGap : 0) + (recordOptions ? stripHeight + rowGap : 0)
    padding: 0

    function metricsFor(text) {
        return phraseMetrics.font.pixelSize > 0 ? phraseMetrics.advanceWidth(text) : 0;
    }
    function phrase(index) {
        return index === 1 && recordingActive === true ? stopPending ? "Saving recording" : "Stop recording" : candidates[index].label;
    }
    function failureFragment() {
        return mode === "screenshot" ? "Screenshot failed" : mode === "record" ? "Recording didn't start" : mode === "text" ? failure === "noText" ? "No text found" : "Text extraction failed" : "Color pick failed";
    }
    function reset(requestedMode = "", preserveDraft = false) {
        root.forceActiveFocus(Qt.OtherFocusReason);
        const index = candidates.findIndex(candidate => candidate.mode === (requestedMode || cachedMode));
        selectedIndex = index < 0 || index === 1 && recordingActive !== false ? 0 : index;
        pointerActive = false;
        pointerPosition = Qt.point(-1, -1);
        optionsHeld = false;
        statusReserved = false;
        if (!preserveDraft) {
            desktopAudio = false;
            microphoneAudio = false;
        }
        peers.focusMember(selectedIndex, Qt.TabFocusReason);
    }
    function focusCurrent() {
        peers.focusMember(selectedIndex, Qt.TabFocusReason);
    }
    function closeDropdown() {
        optionsHeld = false;
        statusReserved = false;
    }
    function commit() {
        if (busy || mode === "record" && (recordingActive === null || stopPending))
            return;
        if (mode === "record" && recordingActive === true)
            stopRequested();
        else
            committed(mode, mode === "record" && desktopAudio, mode === "record" && microphoneAudio);
    }
    function trackPointer(position) {
        if (pointerPosition.x >= 0 && (position.x !== pointerPosition.x || position.y !== pointerPosition.y)) {
            pointerActive = true;
            const local = commands.mapFromItem(null, position.x, position.y);
            const index = Math.floor(local.x / ((Style.osdCommandSize + Style.osdCommandInset) * sizeScale));
            if (local.y >= 0 && local.y < commands.height && index >= 0 && index < candidates.length) {
                if (mode === "record")
                    optionsHeld = true;
                peers.focusMember(index, Qt.MouseFocusReason);
            }
        }
        pointerPosition = position;
    }
    function pointerTarget(point) {
        const targets = peers.members.concat([0, 1].map(index => (audioOptions.itemAt(index) as AudioOption)?.command));
        for (const command of targets) {
            if (!command || !command.visible || !command.enabled)
                continue;
            const local = command.mapFromGlobal(point.x, point.y);
            if (command.contains(local))
                return command;
        }
        return pointerFocus.defaultTarget(point);
    }
    onFragmentChanged: if (fragment && recordOptions)
        statusReserved = true
    onRecordOptionsChanged: if (!recordOptions)
        statusReserved = false
    Keys.onEscapePressed: dismissed()
    HoverHandler {
        onHoveredChanged: {
            if (hovered)
                root.pointerPosition = point.scenePosition;
            else
                root.optionsHeld = false;
        }
        onPointChanged: if (hovered && !root.focusFollowsPointer)
            root.trackPointer(point.scenePosition)
    }
    PointerFocus {
        id: pointerFocus
        scope: root.popupHost || root
        focusRoot: root
        resolveTarget: point => root.pointerTarget(point)
        enabled: root.focusFollowsPointer && root.visible
        suspended: root.busy
        onMoved: {
            root.pointerActive = true;
            if (root.mode === "record")
                root.optionsHeld = true;
        }
    }
    FontMetrics {
        id: phraseMetrics
        font.pixelSize: Math.max(1, Math.round(Style.contentSize * Style.osdScale * root.sizeScale))
    }
    PopupPending {
        id: stopWait
        pending: root.stopPending
        inFlight: root.stopPending
        animationsEnabled: root.animationsEnabled
    }
    PopupFocusGroup {
        id: peers
        objectName: "capture.group"
        axis: "horizontal"
        wrap: true
        members: Array.from(commandRepeater.children).filter(child => child instanceof Controls.Button)
        onNavigationKey: {
            root.pointerActive = false;
            root.optionsHeld = false;
        }
        Accessible.ignored: true
    }
    background: Item {}
    contentItem: Item {
        Rectangle {
            id: mainStrip
            objectName: "captureFrame"
            x: (root.width - width) / 2
            y: root.mainY
            width: root.mainWidth
            height: root.stripHeight
            radius: height / 2
            color: PopupStyle.osdSurface
            border.width: Style.osdBorderWidth
            border.color: PopupStyle.osdEdge
            Row {
                id: commands
                objectName: "capture.commands"
                Accessible.role: Accessible.Grouping
                Accessible.name: "Capture"
                x: Style.osdCommandInset * root.sizeScale
                y: x
                height: Style.osdCommandSize * root.sizeScale
                spacing: Style.osdCommandInset * root.sizeScale
                Item {
                    id: commandRepeater
                    width: childrenRect.width
                    height: commands.height
                    Repeater {
                        model: root.candidates
                        delegate: Controls.Button {
                            id: command
                            required property var modelData
                            required property int index
                            readonly property bool blocked: index === 1 && root.recordingActive === null
                            readonly property bool live: index === 1 && root.recordingActive === true
                            readonly property string glyph: live ? "disc" : modelData.glyph
                            objectName: "capture.command." + modelData.mode
                            x: index * (width + commands.spacing)
                            width: Style.osdCommandSize * root.sizeScale
                            height: width
                            hoverEnabled: true
                            onActiveFocusChanged: if (activeFocus)
                                root.selectedIndex = index
                            text: root.phrase(index)
                            Accessible.name: blocked ? "Record, unavailable: recording status unknown" : text
                            Keys.onPressed: event => {
                                root.pointerActive = false;
                                if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) {
                                    event.accepted = true;
                                    if (!event.isAutoRepeat) {
                                        root.selectedIndex = index;
                                        root.commit();
                                    }
                                } else {
                                    event.accepted = false;
                                }
                            }
                            Keys.onReleased: event => {
                                event.accepted = [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key);
                            }
                            onClicked: {
                                root.selectedIndex = index;
                                root.commit();
                            }
                            background: Rectangle {
                                radius: width / 2
                                color: root.selectedIndex === command.index ? feedback.mix(PopupStyle.buttonFocus, PopupStyle.buttonFocus, PopupStyle.buttonPressed) : feedback.mix("transparent", Style.osdCmdFill, Style.osdCmdFillHi)
                                PopupFocusRing {
                                    active: command.visualFocus && !root.pointerActive
                                    targetRadius: parent.radius
                                    inset: true
                                }
                            }
                            PointerMotion {
                                id: feedback
                                animationsEnabled: root.animationsEnabled
                                hovered: command.hovered && root.pointerActive
                                pressed: command.down
                            }
                            contentItem: Item {
                                Item {
                                    width: Style.osdCommandGlyphSize * root.sizeScale
                                    height: width
                                    anchors.centerIn: parent
                                    Shape {
                                        objectName: "capture.glyph"
                                        visible: !(command.live && stopWait.marked)
                                        width: 22
                                        height: 22
                                        scale: Style.osdCommandGlyphSize * root.sizeScale / 22 * (command.glyph === "pipette" ? 0.9167 : 1)
                                        transformOrigin: Item.TopLeft
                                        preferredRendererType: Shape.CurveRenderer
                                        ShapePath {
                                            objectName: "capture.glyphPath"
                                            strokeColor: command.blocked ? PopupStyle.disabledText : command.live ? PopupStyle.attention : Style.foreground
                                            strokeWidth: command.live ? 0 : command.glyph === "pipette" ? 1.64 : 1.5
                                            fillColor: command.live ? PopupStyle.attention : "transparent"
                                            capStyle: ShapePath.RoundCap
                                            joinStyle: ShapePath.RoundJoin
                                            PathSvg {
                                                path: Glyphs.paths[command.glyph].join(" ")
                                            }
                                        }
                                    }
                                    PopupWaitingMark {
                                        objectName: "capture.waiting"
                                        anchors.fill: parent
                                        visible: command.live && stopWait.marked
                                        dotSize: 3.3 * root.sizeScale
                                        gap: dotSize
                                        color: Style.foreground
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Text {
                objectName: "capture.reading"
                x: root.readingX
                width: parent.width - x - root.readingInset
                anchors.verticalCenter: parent.verticalCenter
                text: root.reading
                textFormat: Text.PlainText
                font: phraseMetrics.font
                color: Style.foreground
                Accessible.ignored: true
            }
        }
        Rectangle {
            id: status
            objectName: "capture.status"
            visible: root.fragment !== ""
            y: mainStrip.y - height - root.rowGap
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(root.mainWidth, statusText.implicitWidth + (2 * Style.innerInset * Style.osdScale + Style.osdCommandGlyphSize + Style.compactSpacing) * root.sizeScale)
            height: root.stripHeight
            radius: height / 2
            color: PopupStyle.osdSurface
            border.width: Style.osdBorderWidth
            border.color: PopupStyle.osdEdge
            Shape {
                x: Style.innerInset * Style.osdScale * root.sizeScale
                y: (parent.height - Style.osdCommandGlyphSize * root.sizeScale) / 2
                width: 22
                height: 22
                scale: Style.osdCommandGlyphSize * root.sizeScale / 22
                transformOrigin: Item.TopLeft
                preferredRendererType: Shape.CurveRenderer
                Accessible.ignored: true
                ShapePath {
                    strokeColor: statusText.color
                    strokeWidth: 1.5
                    fillColor: "transparent"
                    PathSvg {
                        path: "M11 2 A9 9 0 1 1 10.99 2 M11 6 V12 M11 15 V17"
                    }
                }
            }
            Text {
                id: statusText
                objectName: "capture.error"
                x: (Style.innerInset * Style.osdScale + Style.osdCommandGlyphSize + Style.compactSpacing) * root.sizeScale
                width: parent.width - x - root.readingInset
                anchors.verticalCenter: parent.verticalCenter
                text: root.fragment
                textFormat: Text.PlainText
                font: phraseMetrics.font
                elide: Text.ElideRight
                color: root.errorText || root.failure ? PopupStyle.error : Style.secondary
            }
        }
        Rectangle {
            id: options
            objectName: "capture.options"
            visible: root.recordOptions
            y: mainStrip.y - height - root.rowGap - (root.statusReserved || root.fragment ? root.stripHeight + root.rowGap : 0)
            anchors.horizontalCenter: parent.horizontalCenter
            width: optionsRow.width + (Style.innerInset * Style.osdScale * root.sizeScale) + root.readingInset
            height: root.stripHeight
            radius: height / 2
            color: PopupStyle.osdSurface
            border.width: Style.osdBorderWidth
            border.color: PopupStyle.osdEdge
            Row {
                id: optionsRow
                x: Style.innerInset * Style.osdScale * root.sizeScale
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.spaceGroup * Style.osdScale * root.sizeScale
                Repeater {
                    id: audioOptions
                    model: ["Desktop audio", "Microphone"]
                    delegate: AudioOption {}
                }
            }
        }
    }
    component AudioOption: Row {
        id: option
        readonly property alias command: audioCommand
        required property string modelData
        required property int index
        spacing: Style.spaceRelated * root.sizeScale
        Text {
            text: option.modelData
            font: phraseMetrics.font
            color: Style.foreground
            anchors.verticalCenter: parent.verticalCenter
        }
        Item {
            width: Style.popupSwitchTarget * Style.osdScale * root.sizeScale
            height: root.stripHeight
            PopupSwitch {
                id: audioCommand
                objectName: option.index === 0 ? "capture.desktop" : "capture.microphone"
                scale: Style.osdScale * root.sizeScale
                transformOrigin: Item.TopLeft
                width: Style.popupSwitchTarget
                height: Style.osdHeight / Style.osdScale
                animationsEnabled: root.animationsEnabled
                value: option.index === 0 ? root.desktopAudio : root.microphoneAudio
                Accessible.name: option.modelData
                onClicked: {
                    if (option.index === 0)
                        root.desktopAudio = !root.desktopAudio;
                    else
                        root.microphoneAudio = !root.microphoneAudio;
                }
            }
        }
    }
}

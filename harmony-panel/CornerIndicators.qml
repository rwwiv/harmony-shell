pragma ComponentBehavior: Bound
import QtQuick
import "components" as Shared

Item {
    id: root
    property bool animationsEnabled: true
    property var controller: null
    property var dndEnabled: null
    property var inhibited: null
    property bool anyPopupOpen: false
    signal captureRequested
    // The host retains its original module reservation independently of paint.
    property real reservationInset: 12
    property real hitLeft: 0
    property real rightHitWidth: 0
    property real barHeight: 38
    readonly property bool recordingVisible: controller !== null && controller.indicatorVisible === true
    readonly property int count: Number(recordingVisible) + Number(dndEnabled === true) + Number(inhibited === true)
    readonly property var activeIndicators: [
        {
            name: "panelRecordingIndicator",
            color: Shared.PopupStyle.attention,
            ring: root.controller !== null && root.controller.active === null,
            active: recordingVisible,
            label: ""
        },
        {
            name: "panelDndIndicator",
            color: "#B28FE8",
            active: dndEnabled === true,
            label: "Do not disturb enabled"
        },
        {
            name: "panelAwakeIndicator",
            color: "#95BE6A",
            active: inhibited === true,
            label: "Keep awake enabled"
        }
    ].filter(indicator => indicator.active)
    // Keep the original right-anchored center; only the inner paint shrinks.
    width: 14
    height: count ? 14 : 0
    function dotPosition(total, index) {
        if (total === 1)
            return Qt.point(4.5, 4.5);
        if (total === 2)
            return Qt.point(4.5, 1 + index * 7);
        if (total === 3)
            return index === 0 ? Qt.point(4.5, 1) : Qt.point(1 + (index - 1) * 7, 8);
        return Qt.point(1 + (index % 2) * 7, 1 + Math.floor(index / 2) * 7);
    }
    RecordingButton {
        id: recording
        animationsEnabled: root.animationsEnabled
        objectName: "panelRecording"
        controller: root.controller
        // Unknown paint and words never grant permission to stop.
        errorText: ""
        hint: root.controller && root.controller.active === null ? "Opens Capture" : root.controller && root.controller.errorText ? root.controller.errorText : "Screen recording active. Stop recording"
        onCaptureRequested: root.captureRequested()
        visible: root.recordingVisible
        x: root.hitLeft
        y: (root.height - root.barHeight) / 2
        width: Math.max(0, root.width + root.rightHitWidth - x)
        height: root.barHeight
        contentComponent: Item {
            readonly property rect layoutBounds: Qt.rect(0, 0, 0, 0)
        }
        anyPopupOpen: root.anyPopupOpen
    }
    Repeater {
        model: root.activeIndicators
        delegate: Item {
            id: indicator
            required property var modelData
            required property int index
            readonly property point position: root.dotPosition(root.count, index)
            x: position.x
            y: position.y
            width: 5
            height: 5
            Shared.BarForegroundShadow {
                objectName: indicator.modelData.name + "Shadow"
                source: dot
            }
            Rectangle {
                id: dot
                objectName: indicator.modelData.name
                anchors.fill: parent
                radius: 2.5
                color: indicator.modelData.ring === true ? "transparent" : indicator.modelData.color
                border.width: indicator.modelData.ring === true ? 1.5 : 0
                border.color: indicator.modelData.color
                Accessible.role: Accessible.Indicator
                Accessible.name: indicator.modelData.label
                Accessible.ignored: indicator.modelData.name === "panelRecordingIndicator"
            }
        }
    }
}

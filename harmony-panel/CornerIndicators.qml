pragma ComponentBehavior: Bound
import QtQuick
import "components" as Shared

Item {
    id: root
    property bool animationsEnabled: true
    property var controller: null
    property var inhibited: null
    property bool anyPopupOpen: false
    // Extend the local 28px target leftward, away from the clock text.
    readonly property real hitPadding: 14
    readonly property real targetWidth: width + hitPadding
    property real barHeight: 38
    readonly property bool recordingVisible: controller !== null && controller.indicatorVisible === true
    readonly property int count: activeIndicators.length
    readonly property var activeIndicators: [
        {
            name: "panelRecordingIndicator",
            color: Shared.PopupStyle.attention,
            ring: root.controller !== null && root.controller.active === null,
            active: recordingVisible,
            label: ""
        },
        {
            name: "panelAwakeIndicator",
            color: Shared.PopupStyle.light ? "#4F6C31" : "#95BE6A",
            active: inhibited === true,
            label: "Keep awake enabled"
        }
    ].filter(indicator => indicator.active)
    // State changes alter only the inner paint, never the host's center anchor.
    width: 14
    height: count ? 14 : 0
    RecordingButton {
        id: recording
        animationsEnabled: root.animationsEnabled
        objectName: "panelRecording"
        controller: root.controller
        // Unknown paint and words never grant permission to stop.
        errorText: ""
        hint: root.controller && root.controller.active === null ? "Recording status unavailable" : root.controller && root.controller.errorText ? root.controller.errorText : "Screen recording active. Stop recording"
        visible: root.recordingVisible
        x: -root.hitPadding
        y: (root.height - root.barHeight) / 2
        width: root.targetWidth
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
            x: 8
            y: root.count === 1 ? 4.5 : 1 + index * 7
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

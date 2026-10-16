pragma ComponentBehavior: Bound
import QtQuick
import "components/PanelStyle.js" as Style

ModuleButton {
    id: root
    property var controller: null
    property real indicatorSize: 10
    property color indicatorColor: Style.recordingIndicator
    property color indicatorHoverColor: Style.recordingIndicatorHover
    readonly property bool canStop: controller !== null && controller.active === true
    signal captureRequested
    hint: "Screen recording active. Stop recording"
    errorText: controller ? controller.errorText : ""
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: controller !== null && controller.active === null ? "Recording status unknown" : "Stop screen recording"
    Accessible.description: controller !== null && controller.active === null ? "Opens Capture" : errorText || hint
    Accessible.onPressAction: root.stop()
    onPopupRequested: stop()
    function stop() {
        if (canStop)
            controller.stop();
        else if (controller !== null && controller.active === null)
            captureRequested();
    }
    Rectangle {
        anchors.fill: parent
        visible: root.activeFocus
        color: "transparent"
        border.color: root.foregroundColor
    }
    contentComponent: Rectangle {
        readonly property rect layoutBounds: Qt.rect(0, 0, width, height)
        width: root.indicatorSize
        height: width
        radius: width / 2
        color: root.pointerMotion.mix(root.indicatorColor, root.indicatorHoverColor, root.indicatorHoverColor)
    }
}

pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import "components" as Shared
import "Workspaces.js" as Workspaces
import "components/PanelStyle.js" as Style

AbstractButton {
    id: root
    property int workspaceId: 0
    property bool current: false
    property bool empty: false
    property bool urgent: false
    property bool animationsEnabled: true
    property string animationMode: Style.workspaceAnimation
    property int animationDuration: Style.workspaceAnimationDuration
    property Item slideHighlight: null
    readonly property bool sliding: animationMode === "slide"
    readonly property bool fading: animationsEnabled && animationMode === "fade"
    property bool ready: false
    readonly property string label: Workspaces.label(workspaceId)
    readonly property bool shadowEnabled: !current
    readonly property color foregroundColor: current && !sliding ? "#4a4a4a" : hovered ? "#ffffff" : empty ? Qt.rgba(224 / 255, 224 / 255, 224 / 255, 0.4) : "#e0e0e0"
    readonly property color fillColor: current && !sliding ? activeFill : "transparent"
    readonly property color activeFill: hovered ? "#f2f2f2" : empty ? Qt.rgba(224 / 255, 224 / 255, 224 / 255, 0.7) : "#e0e0e0"
    function settle() {
        fillAnimation.stop();
        textAnimation.stop();
        workspaceBackground.color = fillColor;
        workspaceText.color = foregroundColor;
    }
    onFadingChanged: if (ready)
        settle()
    onAnimationModeChanged: if (ready)
        settle()
    onFillColorChanged: {
        fillAnimation.stop();
        if (ready && fading) {
            fillAnimation.to = fillColor;
            fillAnimation.start();
        } else
            workspaceBackground.color = fillColor;
    }
    onForegroundColorChanged: {
        textAnimation.stop();
        if (ready && fading) {
            textAnimation.to = foregroundColor;
            textAnimation.start();
        } else
            workspaceText.color = foregroundColor;
    }
    implicitWidth: Math.ceil(Math.max(normalMetrics.width, boldMetrics.width, 8)) + 16
    implicitHeight: 28
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    Accessible.role: Accessible.Button
    Accessible.name: "Workspace " + workspaceId + (current ? ", current" : "") + (urgent ? ", needs attention" : "")
    Accessible.onPressAction: clicked()
    Keys.onReturnPressed: clicked()
    Component.onCompleted: {
        settle();
        ready = true;
    }
    ColorAnimation {
        id: fillAnimation
        target: workspaceBackground
        property: "color"
        duration: root.animationDuration
    }
    ColorAnimation {
        id: textAnimation
        target: workspaceText
        property: "color"
        duration: root.animationDuration
    }
    TextMetrics {
        id: normalMetrics
        text: root.label
        font.family: "Dank Mono"
        font.pixelSize: 15
    }
    TextMetrics {
        id: boldMetrics
        text: root.label
        font.family: "Dank Mono"
        font.pixelSize: 15
        font.bold: true
    }
    background: Rectangle {
        id: workspaceBackground
        color: "transparent"
        border.width: root.visualFocus || root.urgent ? 1 : 0
        border.color: root.urgent ? "#e4c49e" : root.current ? "#4a4a4a" : root.foregroundColor
    }
    contentItem: Item {
        id: content
        clip: root.sliding
        Shared.BarForegroundShadow {
            objectName: "workspaceShadow"
            source: workspaceText
            visible: root.shadowEnabled
        }
        Text {
            id: workspaceText
            objectName: "workspaceLabel"
            anchors.centerIn: parent
            width: Math.ceil(Math.max(normalMetrics.width, boldMetrics.width, 8))
            horizontalAlignment: Text.AlignHCenter
            text: root.label
            font.family: "Dank Mono"
            font.pixelSize: 15
            font.bold: root.current
            color: "#e0e0e0"
        }
        // Only ink beneath the moving fill is inverted; labels never travel with it.
        Item {
            id: inverseClip
            visible: root.sliding && !!root.slideHighlight && root.slideHighlight.visible
            x: root.slideHighlight ? root.slideHighlight.x - root.x - content.x : 0
            width: root.slideHighlight ? root.slideHighlight.width : 0
            height: parent.height
            clip: true
            Text {
                x: workspaceText.x - inverseClip.x
                y: workspaceText.y
                width: workspaceText.width
                horizontalAlignment: Text.AlignHCenter
                text: root.label
                font: workspaceText.font
                color: "#4a4a4a"
            }
        }
    }
}

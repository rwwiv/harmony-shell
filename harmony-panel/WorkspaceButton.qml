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
    readonly property color foregroundColor: current && !sliding ? Shared.PopupStyle.barActiveForeground : hovered ? Shared.PopupStyle.barHoverForeground : empty ? Shared.PopupStyle.barTint(0.4) : Shared.PopupStyle.barForeground
    readonly property color fillColor: current && !sliding ? activeFill : "transparent"
    readonly property color activeFill: hovered ? Shared.PopupStyle.barActiveFillHover : empty ? Shared.PopupStyle.barTint(0.7) : Shared.PopupStyle.barActiveFill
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
    font.family: Shared.PopupStyle.monospaceFontFamily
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
        font.family: root.font.family
        font.pixelSize: 15
    }
    TextMetrics {
        id: boldMetrics
        text: root.label
        font.family: root.font.family
        font.pixelSize: 15
        font.bold: true
    }
    background: Rectangle {
        id: workspaceBackground
        anchors.centerIn: parent
        width: Style.barWorkspaceHighlightWidth
        height: Style.barHighlightSize
        color: "transparent"
        border.width: root.visualFocus ? 1 : 0
        border.color: root.current ? Shared.PopupStyle.barActiveForeground : root.foregroundColor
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
            // RHI ink bounds for 一..〇 sit low in the fallback CJK line box.
            // Lift the whole family, retaining one baseline and pixel-snapped ink.
            anchors.verticalCenterOffset: -1
            width: Math.ceil(Math.max(normalMetrics.width, boldMetrics.width, 8))
            horizontalAlignment: Text.AlignHCenter
            text: root.label
            font.family: root.font.family
            font.pixelSize: 15
            font.bold: root.current
            color: Shared.PopupStyle.barForeground
        }
        // Only ink beneath the moving fill is inverted; labels never travel with it.
        Item {
            id: inverseClip
            objectName: "workspaceInverseClip"
            visible: root.sliding && !!root.slideHighlight && root.slideHighlight.visible
            x: root.slideHighlight ? root.slideHighlight.x + Math.round(root.slideHighlight.width / 2) - Math.round(Style.barWorkspaceHighlightWidth / 2) - root.x - content.x : 0
            y: root.slideHighlight ? Math.round(root.slideHighlight.height / 2) - Math.round(Style.barHighlightSize / 2) - content.y : 0
            width: root.slideHighlight ? Style.barWorkspaceHighlightWidth : 0
            height: Style.barHighlightSize
            clip: true
            Text {
                x: workspaceText.x - inverseClip.x
                y: workspaceText.y - inverseClip.y
                width: workspaceText.width
                horizontalAlignment: Text.AlignHCenter
                text: root.label
                font: workspaceText.font
                color: Shared.PopupStyle.barActiveForeground
            }
        }
    }
    // Keep the bar's 5px badge above both ink passes. Inverse ink
    // separates it from the moving selection fill in either palette.
    Rectangle {
        anchors.top: workspaceBackground.top
        anchors.right: workspaceBackground.right
        anchors.margins: 1
        width: 7
        height: width
        radius: width / 2
        color: Shared.PopupStyle.attention
        border.width: 1
        border.color: Shared.PopupStyle.barActiveForeground
        visible: root.urgent
        Accessible.ignored: true
    }
}

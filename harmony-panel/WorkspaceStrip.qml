pragma ComponentBehavior: Bound
import QtQuick
import "Workspaces.js" as Workspaces
import "components/PanelStyle.js" as Style

Item {
    id: root
    property var workspaces: []
    property var monitors: []
    property string screenName: ""
    property real availableWidth: Infinity
    property bool animationsEnabled: true
    property string animationMode: Style.workspaceAnimation
    property int animationDuration: Style.workspaceAnimationDuration
    readonly property string effectiveAnimationMode: animationsEnabled && animationDuration > 0 && (animationMode === "fade" || animationMode === "slide") ? animationMode : "none"
    property bool ready: false
    readonly property WorkspaceButton activeButton: {
        const active = monitor && monitor.activeWorkspace;
        for (let i = 0; i < buttons.count; ++i) {
            const button = buttons.itemAt(i) as WorkspaceButton;
            if (button && active && button.workspaceId === active.id)
                return button;
        }
        return null;
    }
    function retarget(settle) {
        const wasVisible = highlight.visible;
        move.stop();
        resize.stop();
        highlight.visible = effectiveAnimationMode === "slide" && !!activeButton?.fits;
        if (!activeButton)
            return;
        if (settle || !ready || !wasVisible || effectiveAnimationMode !== "slide") {
            highlight.x = activeButton.x;
            highlight.width = activeButton.width;
        } else {
            move.to = activeButton.x;
            resize.to = activeButton.width;
            move.start();
            resize.start();
        }
    }
    function updateHighlight() {
        retarget(false);
    }
    onActiveButtonChanged: if (ready)
        retargetTimer.restart()
    // Owned timer cancels deferred layout work when a monitor's strip is destroyed.
    Timer {
        id: retargetTimer
        interval: 0
        onTriggered: root.updateHighlight()
    }
    onEffectiveAnimationModeChanged: retarget(true)
    function forceLayout() {
        row.forceLayout();
    }
    Component.onCompleted: {
        forceLayout();
        retarget(true);
        ready = true;
    }
    readonly property string popupAlignment: "left"
    readonly property var monitor: Workspaces.monitorFor(monitors, screenName)
    readonly property var visibleWorkspaces: Workspaces.onMonitor(workspaces, monitor)
    signal activationRequested(var workspace)
    implicitWidth: Math.min(row.width, availableWidth)
    implicitHeight: row.height
    clip: row.width > availableWidth
    Item {
        id: highlight
        objectName: "workspaceHighlight"
        visible: false
        height: root.height
        Rectangle {
            objectName: "workspaceHighlightPaint"
            anchors.centerIn: parent
            width: Style.barWorkspaceHighlightWidth
            height: Style.barHighlightSize
            color: root.activeButton ? root.activeButton.activeFill : "transparent"
        }
    }
    NumberAnimation {
        id: move
        target: highlight
        property: "x"
        duration: root.animationDuration
        easing.type: Easing.OutCubic
    }
    NumberAnimation {
        id: resize
        target: highlight
        property: "width"
        duration: root.animationDuration
        easing.type: Easing.OutCubic
    }
    Row {
        id: row
        objectName: "workspaceButtons"
        spacing: 0
        onPositioningComplete: root.updateHighlight()
        Repeater {
            id: buttons
            model: root.visibleWorkspaces
            delegate: WorkspaceButton {
                required property var modelData
                readonly property bool fits: x + width <= root.availableWidth
                onFitsChanged: if (current && root.ready) root.updateHighlight()
                opacity: fits ? 1 : 0
                enabled: fits
                objectName: "workspace-" + workspaceId
                workspaceId: modelData.id
                current: !!root.monitor && !!root.monitor.activeWorkspace && root.monitor.activeWorkspace.id === workspaceId
                empty: !!modelData.toplevels && modelData.toplevels.values.length === 0
                urgent: modelData.urgent === true
                animationsEnabled: root.animationsEnabled
                animationMode: root.effectiveAnimationMode
                animationDuration: root.animationDuration
                slideHighlight: highlight
                onClicked: root.activationRequested(modelData)
            }
        }
    }
}

pragma ComponentBehavior: Bound
import QtQuick
import "components/PanelStyle.js" as Style

Item {
    id: root
    property var workspaces: []
    property var currentWorkspaceId: null
    property real availableWidth: Infinity
    property bool animationsEnabled: true
    property string animationMode: Style.workspaceAnimation
    property int animationDuration: Style.workspaceAnimationDuration
    readonly property string effectiveAnimationMode: animationsEnabled && animationDuration > 0 && (animationMode === "fade" || animationMode === "slide") ? animationMode : "none"
    property bool ready: false
    onWorkspacesChanged: if (ready)
        syncButtons()
    readonly property WorkspaceButton activeButton: {
        for (let i = 0; i < buttons.count; ++i) {
            const button = buttons.itemAt(i) as WorkspaceButton;
            if (button && button.workspaceId === currentWorkspaceId)
                return button;
        }
        return null;
    }
    function retarget(settle) {
        const wasVisible = highlight.visible;
        move.stop();
        resize.stop();
        highlight.visible = effectiveAnimationMode === "slide" && activeButton?.enabled === true;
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
    function syncButtons() {
        // Updates to emptiness or urgency must not recreate buttons or reset
        // the highlight animation. Identify each row by its workspace ID.
        for (let index = 0; index < workspaces.length; index++) {
            const workspace = workspaces[index];
            let existing = index;
            while (existing < workspaceRows.count && workspaceRows.get(existing).workspaceKey !== workspace.id)
                existing++;
            const roles = {workspaceKey: workspace.id, workspaceEmpty: workspace.empty, workspaceUrgent: workspace.urgent};
            if (existing === workspaceRows.count) {
                workspaceRows.insert(index, roles);
            } else {
                if (existing !== index)
                    workspaceRows.move(existing, index, 1);
                workspaceRows.set(index, roles);
            }
        }
        if (workspaceRows.count > workspaces.length)
            workspaceRows.remove(workspaces.length, workspaceRows.count - workspaces.length);
    }
    Component.onCompleted: {
        syncButtons();
        forceLayout();
        retarget(true);
        ready = true;
    }
    readonly property string popupAlignment: "left"
    signal activationRequested(int workspaceId)
    implicitWidth: Math.min(row.width, availableWidth)
    implicitHeight: row.height
    clip: row.width > availableWidth
    ListModel {
        id: workspaceRows
    }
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
            model: workspaceRows
            delegate: WorkspaceButton {
                required property int workspaceKey
                required property bool workspaceEmpty
                required property bool workspaceUrgent
                readonly property bool fits: x + width <= root.availableWidth
                onFitsChanged: if (current && root.ready) root.updateHighlight()
                opacity: fits ? 1 : 0
                enabled: fits
                objectName: "workspace-" + workspaceId
                workspaceId: workspaceKey
                current: root.currentWorkspaceId === workspaceId
                empty: workspaceEmpty
                urgent: workspaceUrgent
                animationsEnabled: root.animationsEnabled
                animationMode: root.effectiveAnimationMode
                animationDuration: root.animationDuration
                slideHighlight: highlight
                onClicked: root.activationRequested(workspaceKey)
            }
        }
    }
}

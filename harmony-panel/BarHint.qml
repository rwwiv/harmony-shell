pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "components"
import "components/PanelStyle.js" as Style
import "PopupPlacement.js" as Placement

// Unlike an in-popup tooltip, the hint sits outside the bar's native bounds.
// qmllint disable uncreatable-type unqualified unresolved-type
PanelWindow {
    id: root
    required property var bar
    required property int barHeight
    required property int reservedHeight
    required property var control
    required property int delay
    readonly property point cursor: control?.hintPoint ?? Qt.point(0, 0)
    property bool ready: false
    property real center: 0

    function restart() {
        ready = false;
        dwell.stop();
        if (control && delay > 0)
            dwell.restart();
    }
    onControlChanged: restart()
    onCursorChanged: restart()
    onDelayChanged: restart()
    Timer {
        id: dwell
        interval: root.delay
        onTriggered: {
            const target = root.control;
            if (!target || !target.visible || !target.enabled || !target.hintHovered)
                return;
            root.center = target.mapToItem(root.bar.contentItem, target.iconCenterX, 0).x;
            root.ready = true;
        }
    }

    visible: ready && !!control && !!label.text && bar.visible
    implicitWidth: Math.min(280, Math.max(1, bar.width - 2 * Style.spaceRelated), Math.ceil(label.implicitWidth) + 2 * Style.spaceRelated)
    implicitHeight: Math.ceil(label.implicitHeight) + 2 * Style.spaceAttached
    anchors.top: true
    anchors.left: true
    // Quickshell omits the native margin members from its exported metadata.
    // qmllint disable missing-property
    margins.top: Placement.unreservedOffset(barHeight, reservedHeight) + Style.tooltipGap
    margins.left: Math.max(Style.spaceRelated, Math.min(bar.width - implicitWidth - Style.spaceRelated, Math.round(center - implicitWidth / 2)))
    // qmllint enable missing-property
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0
    focusable: false
    WlrLayershell.namespace: "harmony-panel-hint"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}
    color: "transparent"
    // qmllint enable uncreatable-type unqualified unresolved-type

    PopupSurface {
        anchors.fill: parent
        shadowEnabled: false
        color: PopupStyle.smallPopupSurface
        radius: Style.popupInnerRadius * PopupStyle.cornerScale
        Text {
            id: label
            font.family: PopupStyle.fontFamily
            anchors.centerIn: parent
            width: Math.max(1, root.implicitWidth - 2 * Style.spaceRelated)
            text: (root.control?.barHint ?? "").replace(/\s+/g, " ").trim()
            textFormat: Text.PlainText
            font.pixelSize: Style.quietSize
            color: PopupStyle.foreground
            elide: Text.ElideRight
        }
    }
}

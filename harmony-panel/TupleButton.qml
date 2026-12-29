pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes

ModuleButton {
    id: root
    required property TupleState controller
    property var adwaita: null

    visible: controller.active
    inverted: !!controller.call?.call_id
    accessibleName: controller.sharingScreen === true ? qsTr("Tuple, sharing your screen")
        : controller.shareIndicator ? qsTr("Tuple, screen sharing status unknown")
        : inverted ? qsTr("Tuple, in a call") : qsTr("Tuple")
    hint: controller.sharingScreen === true ? qsTr("Tuple · Sharing your screen")
        : controller.shareIndicator ? qsTr("Tuple · Screen sharing status unknown")
        : controller.call?.muted === true ? qsTr("Tuple · Mic muted")
        : inverted ? qsTr("Tuple · In a call") : qsTr("Tuple")

    contentComponent: BarAttentionDot {
        implicitWidth: 20
        implicitHeight: 20
        readonly property rect layoutBounds: Qt.rect(2, 2, 16, 16)
        readonly property rect opticalBounds: Qt.rect(3, 3, 14, 14)
        inkBox: opticalBounds
        active: root.controller.shareIndicator
        uncertain: root.controller.sharingScreen === null
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            // Two overlapping work surfaces.
            ShapePath {
                fillColor: "transparent"
                strokeColor: root.foregroundColor
                strokeWidth: 1.3
                joinStyle: ShapePath.RoundJoin
                capStyle: ShapePath.RoundCap
                PathSvg { path: "M 6,6 V 3.65 H 16.35 V 13 H 14 M 3.65,7 H 13 V 16.35 H 3.65 Z" }
            }
        }
    }

    menuComponent: TupleMenu {
        controller: root.controller
        adwaita: root.adwaita
        animationsEnabled: root.animationsEnabled
    }
}

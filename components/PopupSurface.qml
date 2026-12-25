pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import "PanelStyle.js" as Style
import "Squircle.js" as Squircle

// Paint-only surface. Hosts reserve clearance; input masks use this rectangle.
Rectangle {
    id: root
    property string variant: "popup"
    property var adwaita: null
    property bool nestedMenu: false
    property bool shadowEnabled: true
    // Native toplevels can delegate their outer geometry to the compositor.
    // The caller then supplies a rectangular material fill, not a second edge.
    property bool compositorDecorated: false
    // Joined to the bar along its top edge: no edge line there, and no shadow
    // rising into the bar.
    property bool attachedTop: false
    readonly property bool edged: !compositorDecorated && variant !== "osd"
    color: nestedMenu ? adwaita?.menuSurface ?? PopupStyle.nestedMenuSurface
        : adwaita?.surface ?? (variant === "osd" ? "transparent" : PopupStyle.popupSurface)
    radius: compositorDecorated || variant === "osd" ? 0 : adwaita?.frameRadius ?? (Style.popupOuterRadius * PopupStyle.cornerScale)
    border.width: edged && !attachedTop ? 1 : 0
    border.color: nestedMenu ? adwaita?.menuOutline ?? PopupStyle.nestedMenuEdge
        : adwaita?.outline ?? PopupStyle.surfaceEdge
    Repeater {
        // Left, right and bottom edges while attached (the border draws all four otherwise).
        model: root.edged && root.attachedTop ? 3 : 0
        Rectangle {
            required property int index
            x: index === 1 ? root.width - 1 : 0
            y: index === 2 ? root.height - 1 : 0
            width: index === 2 ? root.width : 1
            height: index === 2 ? 1 : root.height
            color: root.border.color
        }
    }

    Loader {
        objectName: "surfaceShadowLoader"
        active: root.shadowEnabled && !root.compositorDecorated && root.variant !== "osd"
        anchors.fill: parent
        anchors.topMargin: root.attachedTop ? Style.popupShadowPadding : 0
        z: -1
        sourceComponent: RectangularShadow {
            objectName: "popupShadow"
            radius: root.radius
            blur: Style.popupShadowPadding
            spread: 0
            offset.x: 0
            offset.y: 0
            color: root.adwaita ? (root.nestedMenu ? root.adwaita.menuShadow : root.adwaita.shadow) : PopupStyle.popupShadow
        }
    }
    Loader {
        active: !root.compositorDecorated && root.variant === "osd"
        anchors.fill: parent
        z: -1
        sourceComponent: Shape {
            objectName: "osdFrameShape"
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                objectName: "osdFramePath"
                fillColor: PopupStyle.osdSurface
                strokeColor: PopupStyle.osdEdge
                strokeWidth: 1
                PathSvg {
                    path: Squircle.path(0.5, 0.5, root.width - 1, root.height - 1, Style.trayPopoverRadius - 0.5)
                }
            }
        }
    }
}

pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import "components"
import "components/PanelStyle.js" as Style
import "components/Squircle.js" as Squircle

Item {
    id: root
    property bool hovered: false
    property bool pressed: false
    property bool menuOpen: false
    property bool visualFocus: false
    property bool animationsEnabled: true
    readonly property bool lifted: !pressed && !menuOpen
    readonly property color tint: PopupStyle.translucent(PopupStyle.osdCmdFill, Style.trayTileHoverTint * motion.hoverAmount * (1 - motion.pressAmount) + PopupStyle.osdCmdFill.a * motion.pressAmount)
    readonly property color rim: motion.mix(PopupStyle.osdCmdFill, PopupStyle.osdCmdFillHi, PopupStyle.osdCmdFillHi)
    readonly property color faceTop: Qt.tint(PopupStyle.osdSolid, tint)
    readonly property color faceBottom: Qt.tint(Qt.darker(PopupStyle.osdSolid, Style.trayTileShade), tint)
    readonly property color bandTop: Qt.tint(Qt.tint(faceTop, PopupStyle.osdEdge), rim)
    readonly property color faceMid: Qt.rgba((faceTop.r + faceBottom.r) / 2, (faceTop.g + faceBottom.g) / 2, (faceTop.b + faceBottom.b) / 2, 1)
    readonly property string facePath: Squircle.path(0, 0, width, height, width / 2)
    readonly property string bandPath: facePath + " " + Squircle.path(1, 1, width - 2, height - 2, width / 2 - 1)
    readonly property string ringPath: Squircle.path(-2, -2, width + 4, height + 4, width / 2 + 2)
    implicitWidth: Style.trayTileSize
    implicitHeight: Style.trayTileSize

    PointerMotion {
        id: motion
        animationsEnabled: root.animationsEnabled
        hovered: root.hovered || root.menuOpen
        pressed: root.pressed
    }
    BarForegroundShadow {
        id: contactShadow
        objectName: "trayTileShadow"
        source: tileShape
        opacity: root.lifted && PopupStyle.barShadowEnabled ? 0.4 : 0
        Behavior on opacity {
            enabled: root.animationsEnabled
            onEnabledChanged: if (!enabled) {
                shadowFade.complete();
                contactShadow.opacity = Qt.binding(() => root.lifted ? 0.4 : 0);
            }
            NumberAnimation {
                id: shadowFade
                duration: root.pressed ? Style.pressMotionDuration : Style.hoverMotionDuration
                easing.type: Easing.OutCubic
            }
        }
    }
    // The shadow samples only this face and band, never the effect or the art.
    Shape {
        id: tileShape
        objectName: "trayTileShape"
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            objectName: "trayTileFace"
            strokeColor: "transparent"
            fillGradient: LinearGradient {
                y1: 0
                y2: root.height
                GradientStop {
                    position: 0
                    color: root.faceTop
                }
                GradientStop {
                    position: 1
                    color: root.faceBottom
                }
            }
            PathSvg {
                path: root.facePath
            }
        }
        ShapePath {
            objectName: "trayTileBand"
            strokeColor: "transparent"
            fillRule: ShapePath.OddEvenFill
            fillGradient: LinearGradient {
                y1: 0
                y2: root.height
                GradientStop {
                    position: 0
                    color: root.bandTop
                }
                GradientStop {
                    position: 0.5
                    color: Qt.tint(root.faceMid, PopupStyle.osdEdge)
                }
                GradientStop {
                    position: 1
                    color: Qt.tint(root.faceBottom, PopupStyle.osdEdge)
                }
            }
            PathSvg {
                path: root.bandPath
            }
        }
    }
    Shape {
        objectName: "trayTileRing"
        anchors.fill: parent
        visible: root.visualFocus
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            objectName: "trayTileRingPath"
            strokeColor: PopupStyle.focusRingColor
            strokeWidth: Style.focusRingWidth
            fillColor: "transparent"
            PathSvg {
                path: root.ringPath
            }
        }
    }
}

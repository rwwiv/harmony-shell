pragma ComponentBehavior: Bound

import QtQuick
import "assets/icons" as Icons
import QtQuick.Shapes
import QtQuick.Effects
import "Vpn.js" as Vpn

Item {
    id: root
    property var vpnState: Vpn.view(null)
    property string iconProfile: "ripple"
    property color color: "#e0e0e0"
    // Compatibility setting; status artwork always changes immediately.
    property bool animationsEnabled: true
    readonly property bool unknown: !vpnState.connected && !!vpnState.partial
    readonly property bool off: !vpnState.connected && !vpnState.partial
    // Tailscale's own systray artwork: a 3x3 grid whose "T" lights when connected.
    readonly property bool dots: !Icons.IconStyle.heavy && Icons.IconStyle.tailscaleDots
    readonly property bool exitOffline: dots && !!vpnState.exitOffline
    readonly property bool exitArrow: dots && !!vpnState.exitNode && !exitOffline
    readonly property bool exitCutout: exitArrow || exitOffline
    implicitWidth: 20
    implicitHeight: 18
    // Shield, round-capped off slash, and bounded native glyph union.
    readonly property rect layoutBounds: dots && !unknown ? Qt.rect(3, 2, 14, 14) : Qt.rect((width - 16) / 2, (height - 16) / 2, 16, 16)
    readonly property rect opticalBounds: dots && !unknown ? Qt.rect(3, 2, 14, 14) : Qt.rect((width - 14) / 2, (height - 16) / 2, 14, 16)
    readonly property rect headerOpticalBounds: dots && !unknown ? Qt.rect(3, 2, 14, 14) : Icons.IconStyle.heavy ? Qt.rect(1.5, 1, 16.5, 16.5) : iconProfile === "ripple" ? Qt.rect(3.25, 2, 13.5, 14) : Qt.rect(0, 0, 0, 0)

    GlyphIcon {
        verticalInkCentered: true
        anchors.centerIn: parent
        width: 16
        height: 16
        visible: !Icons.IconStyle.heavy && !root.dots && root.iconProfile !== "ripple"
        // Use the same shield in both known states, with an explicit off slash.
        text: root.unknown || root.iconProfile === "ripple" ? "?" : root.iconProfile === "waybar" ? Vpn.glyph({
            connected: true
        }) : Vpn.glyph(root.vpnState)
        color: root.color
    }
    CustomIcon {
        anchors.centerIn: parent
        width: 18
        height: 18
        visible: !Icons.IconStyle.heavy && (root.iconProfile === "ripple" || root.dots) && root.unknown
        kind: "unknown"
        color: root.color
    }
    Shape {
        x: Math.round((root.width - width) / 2)
        y: Math.round((root.height - height) / 2)
        width: 20
        height: 18
        visible: !Icons.IconStyle.heavy && !root.dots && root.iconProfile === "ripple" && !root.unknown
        preferredRendererType: Shape.CurveRenderer
        layer.enabled: root.off
        layer.textureSize: Qt.size(80, 72)
        layer.effect: MultiEffect {
            autoPaddingEnabled: false
            maskEnabled: true
            maskInverted: true
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
            maskSource: slashHalo
        }
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: root.color
            fillRule: ShapePath.OddEvenFill
            PathSvg {
                // A 2px rim with a transparent interior, no connected checkmark.
                path: "M 10,2 L 16,4 V 8 C 16,11.5 13.5,14 10,16 C 6.5,14 4,11.5 4,8 V 4 Z M 10,4 L 6,5.5 V 8 C 6,10.5 7.5,12.5 10,14 C 12.5,12.5 14,10.5 14,8 V 5.5 Z"
            }
        }
    }
    Shape {
        id: slashHalo
        anchors.centerIn: parent
        width: 20
        height: 18
        visible: false
        layer.enabled: root.off && !root.dots && root.iconProfile === "ripple"
        layer.textureSize: Qt.size(80, 72)
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: "white"
            strokeWidth: 3.5
            capStyle: ShapePath.RoundCap
            fillColor: "transparent"
            PathSvg {
                path: "M 4,3 L 16,15"
            }
        }
    }
    Shape {
        objectName: "vpnOffSlash"
        x: Math.round((root.width - width) / 2)
        y: Math.round((root.height - height) / 2)
        width: 20
        height: 18
        visible: !Icons.IconStyle.heavy && !root.dots && root.off && (root.iconProfile === "waybar" || root.iconProfile === "ripple")
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: root.color
            strokeWidth: root.iconProfile === "ripple" ? 1.5 : 1.25
            capStyle: ShapePath.RoundCap
            fillColor: "transparent"
            PathSvg {
                path: root.iconProfile === "ripple" ? "M 4,3 L 16,15" : "M 3.5,2.5 L 16.5,15.5"
            }
        }
    }
    // Grid geometry from tailscale/client/systray/logo.go: dot diameter 2u, gap 1u,
    // 8u span; u = 1.75 gives 14px of ink, matching neighboring icon height.
    function dotPath(lit) {
        const u = 1.75, x0 = 3, y0 = 2;
        // Connected lights the "T"; connecting holds the first frame of Tailscale's
        // loading sequence, without its animation.
        const pattern = root.vpnState.connected ? [0, 0, 0, 1, 1, 1, 0, 1, 0] : root.vpnState.connecting ? [0, 1, 1, 1, 0, 1, 0, 0, 1] : [0, 0, 0, 0, 0, 0, 0, 0, 0];
        let path = "";
        for (let i = 0; i < 9; i++) {
            if (!!pattern[i] !== lit)
                continue;
            const cx = x0 + (1 + 3 * (i % 3)) * u, cy = y0 + (1 + 3 * Math.floor(i / 3)) * u;
            path += "M " + (cx - u) + "," + cy + " A " + u + "," + u + " 0 1 1 " + (cx + u) + "," + cy + " A " + u + "," + u + " 0 1 1 " + (cx - u) + "," + cy + " Z ";
        }
        return path;
    }
    // Exit node: Tailscale's arrow across the lower right, cut out of the dots.
    readonly property string exitArrowPath: "M 9.125,14.25 L 17.875,14.25 M 15.25,11.625 L 17.875,14.25 L 15.25,16.875"
    // Exit node offline: the lower-right 2x2 dots give way to an x (systray draws it red).
    readonly property string exitOfflinePath: "M 10,9 L 16.125,15.125 M 10,15.125 L 16.125,9"
    Shape {
        objectName: "vpnDots"
        x: Math.round((root.width - width) / 2)
        y: Math.round((root.height - height) / 2)
        width: 20
        height: 18
        visible: root.dots && !root.unknown
        preferredRendererType: Shape.CurveRenderer
        layer.enabled: root.exitCutout
        layer.textureSize: Qt.size(80, 72)
        layer.effect: MultiEffect {
            autoPaddingEnabled: false
            maskEnabled: true
            maskInverted: true
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
            maskSource: exitArrowHalo
        }
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: Icons.IconStyle.dim(root.color)
            PathSvg {
                path: root.dotPath(false)
            }
        }
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: root.color
            PathSvg {
                path: root.dotPath(true)
            }
        }
    }
    Shape {
        id: exitArrowHalo
        anchors.centerIn: parent
        width: 20
        height: 18
        visible: false
        layer.enabled: root.exitCutout
        layer.textureSize: Qt.size(80, 72)
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: root.exitArrow ? "white" : "transparent"
            strokeWidth: 5.25
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            fillColor: root.exitOffline ? "white" : "transparent"
            PathSvg {
                path: root.exitArrow ? root.exitArrowPath : "M 8.25,7.25 H 18.75 V 17.75 H 8.25 Z"
            }
        }
    }
    Shape {
        objectName: "vpnExitArrow"
        x: Math.round((root.width - width) / 2)
        y: Math.round((root.height - height) / 2)
        width: 20
        height: 18
        visible: root.exitCutout && !root.unknown
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: root.color
            strokeWidth: 1.75
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            fillColor: "transparent"
            PathSvg {
                path: root.exitArrow ? root.exitArrowPath : root.exitOfflinePath
            }
        }
    }
    HeavyIcon {
        anchors.centerIn: parent
        visible: Icons.IconStyle.heavy
        kind: root.unknown ? "unknown" : root.off ? "tailscale-off" : "tailscale-connected"
        color: root.color
    }
}

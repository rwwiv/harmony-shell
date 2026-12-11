import QtQuick
import QtQuick.Shapes

Item {
    id: root

    // Optional for source-only specimens that render at the authored size.
    property var style: null
    property string kind: "down"
    property color color: "#D1D4D1"
    readonly property var paths: ({
            "eye": "M1 8 Q8 0 15 8 Q8 16 1 8 Z M10.25 8 A2.25 2.25 0 1 1 5.75 8 A2.25 2.25 0 1 1 10.25 8",
            "eye-off": "M1 8 Q8 0 15 8 Q8 16 1 8 Z M2 2 L14 14",
            "submit": "M2 8 H14 M9 3 L14 8 L9 13",
            "caps": "M3 8 L8 2 L13 8 H10 V11 H6 V8 Z M5 14 H11",
            "power": "M8 1 V8 M4 3 A6 6 0 1 0 12 3",
            "restart": "M2 7 A6 6 0 1 1 3 12 M2 2 V7 H7",
            "shutdown": "M8 1 V8 M4 3 A6 6 0 1 0 12 3",
            "sleep": "M13.5 10 A6 6 0 0 1 6 2 A6 6 0 1 0 13.5 10 Z",
            "down": "M4 6 L8 10 L12 6",
            "up": "M4 10 L8 6 L12 10",
            "check": "M3 8 L6.5 11.5 L13 5",
            "keyboard": "M1 3 H15 V13 H1 Z M4 6 H4.1 M8 6 H8.1 M12 6 H12.1 M4 10 H12",
            "user": "M10.5 4.5 A2.5 2.5 0 1 1 5.5 4.5 A2.5 2.5 0 1 1 10.5 4.5 M2.5 14 V12 A5.5 5.5 0 0 1 13.5 12 V14 Z",
            "back": "M10 3 L5 8 L10 13",
            "close": "M4 4 L12 12 M12 4 L4 12",
            "expand": "M1 6 V1 H6 M10 1 H15 V6 M15 10 V15 H10 M6 15 H1 V10"
        })

    implicitWidth: style ? style.px(16) : 16
    implicitHeight: implicitWidth
    Accessible.ignored: true

    // Keep the path and stroke in their 16-unit vector space; the render size
    // scales both together without transforming the surrounding hit target.
    Shape {
        width: 16
        height: 16
        // Preserve the glyph's center when its native viewport is fractional.
        x: (root.width - width) / 2
        y: (root.height - height) / 2
        scale: Math.min(root.width, root.height) / 16
        // Analytic curve antialiasing stays smooth at fractional UI sizes.
        // Qt falls back to its raster renderer for software-only greeters.
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: root.color
            strokeWidth: 1.25
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            PathSvg {
                path: root.paths[root.kind] || ""
            }
        }
    }
}

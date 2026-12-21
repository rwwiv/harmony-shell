import QtQuick
import QtQuick.Shapes

Item {
    id: root
    property string kind: "microphone"
    property bool muted: false
    property color color: "#e0e0e0"
    property real strokeWidth: kind === "microphone" || kind === "unknown" ? 1.25 : 1.5
    readonly property bool isBell: kind === "bell" || kind === "bell-off"
    readonly property real box: isBell ? 24 : kind === "unknown" ? 18 : 16
    readonly property rect bellArtBounds: Qt.rect(4, 2.5, 16, 19.1)
    readonly property real artScale: Math.min(width, height) / box
    readonly property rect bellInkBounds: Qt.rect(width / 2 + (bellArtBounds.x - box / 2) * artScale,
        height / 2 + (bellArtBounds.y - box / 2) * artScale,
        bellArtBounds.width * artScale, bellArtBounds.height * artScale)
    // Session glyphs follow the bar artwork: flat ends and mitred corners.
    readonly property bool sharp: kind === "lock" || kind === "sleep" || kind === "logout" || kind === "restart" || kind === "shutdown"
    implicitWidth: 16
    implicitHeight: 16
    Accessible.ignored: true

    readonly property var sessionPaths: ({
            lock: "M5 7.25 V4.75 A3 3 0 0 1 11 4.75 V7.25 M3.5 7.25 H12.5 V14.25 H3.5 Z",
            // Pause: two outlined bars, sharp corners.
            sleep: "M3.5 1.75 H6.5 V14.25 H3.5 Z M9.5 1.75 H12.5 V14.25 H9.5 Z",
            logout: "M7 2 H2 V14 H7 M5 8 H14 M11 5 L14 8 L11 11",
            restart: "M2 7 A6 6 0 0 1 13 4 M2 2 V7 H7 M14 9 A6 6 0 0 1 3 12 M14 14 V9 H9",
            // Session tile power: the shared power mark grown to fill the box like its
            // peers at the same stroke weight. The ring overshoots the flat bottoms of
            // Lock and Log out slightly so its curved tip reads as reaching them.
            shutdown: "M 8,1.25 V 8.25 M 3.6,3.5 A 6.731,6.731 0 1 0 12.4,3.5"
        })

    Shape {
        objectName: "customIconShape"
        anchors.centerIn: parent
        anchors.verticalCenterOffset: root.kind === "microphone" ? 1 : 0
        width: root.box
        height: root.box
        scale: root.artScale
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: root.isBell ? root.color : "transparent"
            PathSvg {
                // The muted silhouette has a clear gap around its slash.
                path: root.kind === "bell-off"
                    ? "M6.9 4.7C8 3.3 9.8 2.5 12 2.5c3.8 0 6.2 2.6 6.2 6.1v2.5c0 1.6.7 2.9 1.8 4.3.5.6.1 1.6-.8 1.6Z M5.85 8.05c-.03.18-.05.36-.05.55v2.5c0 1.6-.7 2.9-1.8 4.3-.5.6-.1 1.6.8 1.6h10Z M9.4 19h5.2a2.6 2.6 0 0 1-5.2 0Z"
                    : root.kind === "bell"
                    ? "M12 2.5c-3.8 0-6.2 2.6-6.2 6.1v2.5c0 1.6-.7 2.9-1.8 4.3-.5.6-.1 1.6.8 1.6h14.4c.9 0 1.3-1 .8-1.6-1.1-1.4-1.8-2.7-1.8-4.3V8.6c0-3.5-2.4-6.1-6.2-6.1Z M9.4 19h5.2a2.6 2.6 0 0 1-5.2 0Z"
                    : ""
            }
        }
        ShapePath {
            strokeColor: root.kind === "bell-off" ? root.color : "transparent"
            strokeWidth: 1.55
            capStyle: ShapePath.RoundCap
            fillColor: "transparent"
            PathSvg { path: "M3.5 3.5L20.6 20.6" }
        }
        ShapePath {
            strokeColor: "transparent"
            strokeWidth: 0
            fillColor: root.kind === "microphone" ? root.color : "transparent"
            PathSvg {
                // Split the filled capsule around the slash instead of painting
                // a background-colored stripe over it.
                path: root.muted ? "M 5.5,2.5 A 2.5,2 0 0 1 10.5,2.5 V 8 A 2.5,2 0 0 1 10.258,8.858 L 5.5,4.1 Z M 5.5,6.5 V 8 A 2.5,2 0 0 0 8,10 A 2.5,2 0 0 0 8.874,9.874 Z" : "M 5.5,8 V 2.5 A 2.5,2 0 0 1 10.5,2.5 V 8 A 2.5,2 0 0 1 5.5,8 Z"
            }
        }
        ShapePath {
            objectName: "customIconStroke"
            strokeColor: root.color
            strokeWidth: root.strokeWidth
            capStyle: root.sharp ? ShapePath.FlatCap : ShapePath.RoundCap
            joinStyle: root.sharp ? ShapePath.MiterJoin : ShapePath.RoundJoin
            miterLimit: 8
            fillColor: "transparent"
            PathSvg {
                path: root.sessionPaths[root.kind] || (root.kind === "microphone" ? "M 4,8.5 A 4,3.5 0 0 0 12,8.5 M 8,12 V 14 M 6,14 H 10" : root.kind === "up" ? "M 3.5,10 L 8,5.5 L 12.5,10" : root.kind === "down" ? "M 3.5,6 L 8,10.5 L 12.5,6" : root.kind === "left" ? "M 10,3.5 L 5.5,8 L 10,12.5" : root.kind === "right" ? "M 6,3.5 L 10.5,8 L 6,12.5" : root.kind === "check" ? "M 3,8 L 6.5,11.5 L 13,5" : root.kind === "layers" ? "M 8.581,1.126 A 1.4,1.4 0 0 0 7.419,1.126 L 1.42,3.856 A 0.7,0.7 0 0 0 1.42,5.137 L 7.426,7.874 A 1.4,1.4 0 0 0 8.588,7.874 L 14.594,5.144 A 0.7,0.7 0 0 0 14.594,3.863 Z M 1,8 A 0.7,0.7 0 0 0 1.406,8.637 L 7.426,11.374 A 1.4,1.4 0 0 0 8.581,11.374 L 14.587,8.644 A 0.7,0.7 0 0 0 15,8 M 1,11.5 A 0.7,0.7 0 0 0 1.406,12.137 L 7.426,14.874 A 1.4,1.4 0 0 0 8.581,14.874 L 14.587,12.144 A 0.7,0.7 0 0 0 15,11.5" : root.kind === "ring" ? "M 8,1.75 A 6.25,6.25 0 1 1 7.99,1.75" : root.kind === "search" ? "M 1.7,7.3 A 5.6,5.6 0 1 1 12.9,7.3 A 5.6,5.6 0 1 1 1.7,7.3 Z M 14.3,14.3 L 11.262,11.262" : root.kind === "power" ? "M8 1 V8 M4 3 A6 6 0 1 0 12 3" : root.kind === "unknown" ? "M 6.5,5 C 6.5,1.5 12,1.5 12,5 C 12,7 9,7 9,10 M 9,13.5 L 9,14" : "")
            }
        }
        ShapePath {
            strokeColor: root.kind === "microphone" && root.muted ? root.color : "transparent"
            strokeWidth: root.strokeWidth
            capStyle: ShapePath.RoundCap
            fillColor: "transparent"
            startX: 2
            startY: 2
            PathLine {
                x: 14
                y: 14
            }
        }
    }
}

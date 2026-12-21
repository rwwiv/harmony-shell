pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland

Scope {
    id: root
    property bool enabled: false
    property bool animate: true
    property string imagePath: ""
    Variants {
        model: root.enabled ? Quickshell.screens : []

        // qmllint disable uncreatable-type
        PanelWindow {
            id: surface
            required property var modelData
            readonly property string requestedPath: root.imagePath
            readonly property bool animate: root.animate
            property Image front: null
            property string requestedSource: ""
            property bool firstFramePending: false
            property double openedAt: 0
            property double requestedAt: 0
            property double readyAt: 0
            property bool fadingFirst: false

            screen: modelData
            color: "transparent"
            // Map an empty background while decoding, so the first image
            // doesn't have to wait for layer-shell configuration.
            visible: requestedPath !== ""
            exclusionMode: ExclusionMode.Ignore
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            WlrLayershell.namespace: "harmony-wallpaper"
            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {}

            function loadImage() {
                const url = requestedPath ? "file://" + encodeURIComponent(requestedPath).replace(/%2F/g, "/") : "";
                if (!url || url === requestedSource)
                    return;
                requestedSource = url;
                requestedAt = Date.now();
                const back = front === first ? second : first;
                firstFramePending = false;
                fadingFirst = false;
                fade.stop();
                if (front)
                    front.opacity = 1;
                back.opacity = 0;
                back.z = 0;
                back.source = "";
                const outputEdge = Math.ceil(Math.max(modelData.width, modelData.height) * modelData.devicePixelRatio);
                back.decodeEdge = outputEdge > 0 ? Math.min(4096, outputEdge) : 4096;
                console.info("harmony wallpaper: image requested output=" + modelData.name
                    + " wait_ms=" + (requestedAt - openedAt) + " decode_edge=" + back.decodeEdge);
                back.request = url;
                back.source = url;
            }

            function imageReady(image: WallpaperImage) {
                if (image === front || image.request !== requestedSource)
                    return;
                if (image.status === Image.Error) {
                    console.warn("harmony wallpaper: image load failed", modelData.name, requestedPath);
                    requestedSource = "";
                } else if (image.status === Image.Ready) {
                    const previous = front;
                    readyAt = Date.now();
                    console.info("harmony wallpaper: image ready output=" + modelData.name + " first=" + (previous === null)
                        + " load_ms=" + (readyAt - requestedAt));
                    image.z = 2;
                    if (previous)
                        previous.z = 1;
                    front = image;
                    if (!previous) {
                        // A tiny nonzero opacity lets the scene graph upload
                        // the image in the frame that arms the first fade.
                        image.opacity = animate ? 0.01 : 1;
                        firstFramePending = true;
                        contentItem.Window.window?.update();
                    } else if (animate) {
                        fade.duration = 1000;
                        fade.start();
                    } else {
                        image.opacity = 1;
                    }
                }
            }

            onRequestedPathChanged: Qt.callLater(loadImage)
            onAnimateChanged: {
                if (!animate && (firstFramePending || fade.running)) {
                    fadingFirst = false;
                    fade.stop();
                    if (front)
                        front.opacity = 1;
                }
            }
            Component.onCompleted: {
                openedAt = Date.now();
                loadImage();
            }

            Connections {
                target: surface.contentItem.Window.window

                function onFrameSwapped() {
                    if (!surface.firstFramePending || !surface.visible)
                        return;
                    surface.firstFramePending = false;
                    console.info("harmony wallpaper: first frame output=" + surface.modelData.name
                        + " submit_ms=" + (Date.now() - surface.readyAt) + " fade=" + surface.animate);
                    if (surface.animate) {
                        surface.fadingFirst = true;
                        fade.duration = 320;
                        fade.start();
                    }
                }
            }

            component WallpaperImage: Image {
                id: frame
                required property var host
                property string request: ""
                property int decodeEdge: 4096
                anchors.fill: parent
                asynchronous: true
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(decodeEdge, decodeEdge)
                opacity: 0
                onStatusChanged: host.imageReady(frame)
            }

            WallpaperImage {
                id: first
                host: surface
            }
            WallpaperImage {
                id: second
                host: surface
            }

            NumberAnimation {
                id: fade
                target: surface.front
                property: "opacity"
                from: 0
                to: 1
                easing.type: Easing.BezierSpline
                easing.bezierCurve: [0.4, 0, 0.2, 1, 1, 1]
                onFinished: {
                    if (surface.fadingFirst)
                        console.info("harmony wallpaper: first fade finished output=" + surface.modelData.name);
                    surface.fadingFirst = false;
                }
            }
        }
    }
}

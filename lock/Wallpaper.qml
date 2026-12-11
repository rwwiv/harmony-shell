pragma ComponentBehavior: Bound
import QtQuick

// Only the image is rendered to these offscreen textures. No compositor capture.
Item {
    id: root

    property real ditherStrength: 1.25
    readonly property bool ready: image.status === Image.Ready && noiseTile.status === Image.Ready && !renderingFailed
    property bool renderingFailed: false
    property url source
    property color tint: "#100e0d"
    property real veilOpacity: 0.65
    // A fixed maximum long edge bounds memory/work independently of output DPR.
    readonly property real workScale: Math.min(1, 512 / Math.max(1, width, height))
    readonly property size workSize: Qt.size(Math.max(1, Math.ceil(width * workScale)), Math.max(1, Math.ceil(height * workScale)))

    function shaderFailed(stage, detail) {
        if (renderingFailed)
            return;
        renderingFailed = true;
        console.error("harmony-lock operation=wallpaper result=shader-failed stage=" + stage + " fallback=neutral detail=" + detail);
    }

    onSourceChanged: renderingFailed = false

    Rectangle {
        anchors.fill: parent
        color: root.tint
    }
    Image {
        id: image

        asynchronous: true
        cache: false
        fillMode: Image.PreserveAspectCrop
        height: root.workSize.height
        // Do not insert an 8-bit mip chain before the floating-point blur.
        // The Gaussian kernel averages the downsampled image itself.
        mipmap: false
        source: root.source
        // Stable decode bounds avoid re-reading a changed symlink on resize.
        sourceSize: Qt.size(2560, 2560)
        visible: false
        width: root.workSize.width

        onStatusChanged: if (status === Image.Error)
            console.warn("harmony-lock operation=wallpaper result=unavailable fallback=neutral")
    }
    ShaderEffectSource {
        id: imageTexture

        format: ShaderEffectSource.RGBA16F
        smooth: true
        sourceItem: root.ready ? image : null
        textureSize: root.workSize
        visible: false
    }
    ShaderEffect {
        id: horizontalBlur

        property var source: imageTexture
        property vector2d texelStep: Qt.vector2d(1 / root.workSize.width, 0)

        fragmentShader: Qt.resolvedUrl("shaders/gaussian.frag.qsb")
        height: root.workSize.height
        visible: false
        width: root.workSize.width

        onStatusChanged: if (status === ShaderEffect.Error)
            root.shaderFailed("horizontal", log)
    }
    ShaderEffectSource {
        id: horizontalTexture

        format: ShaderEffectSource.RGBA16F
        smooth: true
        sourceItem: root.ready ? horizontalBlur : null
        textureSize: root.workSize
        visible: false
    }
    ShaderEffect {
        id: verticalBlur

        property var source: horizontalTexture
        property vector2d texelStep: Qt.vector2d(0, 1 / root.workSize.height)

        fragmentShader: Qt.resolvedUrl("shaders/gaussian.frag.qsb")
        height: root.workSize.height
        visible: false
        width: root.workSize.width

        onStatusChanged: if (status === ShaderEffect.Error)
            root.shaderFailed("vertical", log)
    }
    ShaderEffectSource {
        id: blurredTexture

        format: ShaderEffectSource.RGBA16F
        smooth: true
        sourceItem: root.ready ? verticalBlur : null
        textureSize: root.workSize
        visible: false
    }
    ShaderEffect {
        property real ditherStrength: root.ditherStrength
        property var noiseSource: noiseTexture
        property var source: blurredTexture
        property color veilColor: root.tint
        property real veilOpacity: root.veilOpacity

        anchors.fill: parent
        // Darken and dither together, before the window's final quantization.
        // A separate opaque overlay after this pass would attenuate the dither.
        fragmentShader: Qt.resolvedUrl("shaders/finish.frag.qsb")
        visible: root.ready

        onStatusChanged: if (status === ShaderEffect.Error)
            root.shaderFailed("finish", log)
    }
    Image {
        id: noiseTile

        height: 64
        mipmap: false
        smooth: false
        source: Qt.resolvedUrl("shaders/blue-noise.png")
        visible: false
        width: 128

        onStatusChanged: if (status === Image.Error)
            root.shaderFailed("noise-texture", "cannot load static noise atlas")
    }
    ShaderEffectSource {
        id: noiseTexture

        format: ShaderEffectSource.RGBA8
        smooth: false
        sourceItem: noiseTile.status === Image.Ready ? noiseTile : null
        textureSize: Qt.size(128, 64)
        visible: false
        wrapMode: ShaderEffectSource.Repeat
    }
}

pragma ComponentBehavior: Bound
import QtQuick

// Only the image is rendered to these offscreen textures. No compositor capture.
Item {
    id: root

    property real ditherStrength: 1.25
    property bool reportTiming: false
    property bool showFallback: true
    readonly property bool ready: image.status === Image.Ready && noiseTile.status === Image.Ready && !renderingFailed
    readonly property string imageStatus: image.status === Image.Ready ? "ready"
        : image.status === Image.Loading ? "loading" : image.status === Image.Error ? "error" : "empty"
    property bool renderingFailed: false
    property url source
    property color tint: "#100e0d"
    property real veilOpacity: 0.65
    // A fixed maximum long edge bounds memory/work independently of output DPR.
    readonly property real workScale: Math.min(1, 512 / Math.max(1, width, height))
    readonly property size workSize: Qt.size(Math.max(1, Math.ceil(width * workScale)), Math.max(1, Math.ceil(height * workScale)))

    property double loadStartedAt: 0
    property double imageReadyAt: 0
    property bool framePending: false

    function levelSize(level: int): size {
        const divisor = 1 << level;
        return Qt.size(Math.max(1, Math.ceil(workSize.width / divisor)), Math.max(1, Math.ceil(workSize.height / divisor)));
    }

    function shaderFailed(stage, detail) {
        if (renderingFailed)
            return;
        renderingFailed = true;
        console.error("harmony-lock operation=wallpaper result=shader-failed stage=" + stage + " fallback=neutral detail=" + detail);
    }

    onSourceChanged: {
        renderingFailed = false;
        loadStartedAt = reportTiming && source.toString().length > 0 ? Date.now() : 0;
        imageReadyAt = 0;
        framePending = false;
    }

    Connections {
        target: root.reportTiming ? root.Window.window : null

        function onAfterAnimating() {
            // Arm on the GUI thread before Qt synchronizes this frame.
            if (root.imageReadyAt > 0 && finish.visible)
                root.framePending = true;
        }
        function onFrameSwapped() {
            if (!root.framePending || !finish.visible)
                return;
            const now = Date.now();
            console.info("harmony-lock operation=wallpaper-preview image_ready_ms=" + (root.imageReadyAt - root.loadStartedAt)
                + " ready_to_swap_ms=" + (now - root.imageReadyAt) + " total_ms=" + (now - root.loadStartedAt));
            root.framePending = false;
            root.imageReadyAt = 0;
        }
    }

    Rectangle {
        anchors.fill: parent
        color: root.tint
        visible: root.showFallback
    }
    WallpaperImage {
        id: image

        height: root.workSize.height
        source: root.source
        width: root.workSize.width

        onStatusChanged: {
            if (status === Image.Error)
                console.warn("harmony-lock operation=wallpaper result=unavailable fallback=neutral");
            else if (status === Image.Ready && root.loadStartedAt > 0)
                root.imageReadyAt = Date.now();
        }
    }
    ShaderEffectSource {
        id: imageTexture

        format: ShaderEffectSource.RGBA16F
        smooth: true
        sourceItem: root.ready ? image : null
        textureSize: root.workSize
        visible: false
    }
    component KawasePass: ShaderEffectSource {
        id: pass

        required property ShaderEffectSource inputTexture
        required property int level
        required property bool upsample
        required property bool active
        signal shaderFailed(string stage, string detail)

        format: ShaderEffectSource.RGBA16F
        smooth: true
        sourceItem: active ? filter : null
        visible: false
        ShaderEffect {
            id: filter

            property var source: pass.inputTexture
            property vector2d texelStep: Qt.vector2d(1 / pass.inputTexture.textureSize.width, 1 / pass.inputTexture.textureSize.height)

            fragmentShader: pass.upsample ? Qt.resolvedUrl("shaders/kawase-up.frag.qsb") : Qt.resolvedUrl("shaders/kawase-down.frag.qsb")
            width: pass.textureSize.width
            height: pass.textureSize.height
            visible: false

            onStatusChanged: if (status === ShaderEffect.Error)
                pass.shaderFailed((pass.upsample ? "up-" : "down-") + pass.level, log)
        }
    }
    KawasePass {
        id: down1
        active: root.ready
        inputTexture: imageTexture
        level: 1
        textureSize: root.levelSize(level)
        upsample: false
        onShaderFailed: (stage, detail) => root.shaderFailed(stage, detail)
    }
    KawasePass {
        id: down2
        active: root.ready
        inputTexture: down1
        level: 2
        textureSize: root.levelSize(level)
        upsample: false
        onShaderFailed: (stage, detail) => root.shaderFailed(stage, detail)
    }
    KawasePass {
        id: down3
        active: root.ready
        inputTexture: down2
        level: 3
        textureSize: root.levelSize(level)
        upsample: false
        onShaderFailed: (stage, detail) => root.shaderFailed(stage, detail)
    }
    KawasePass {
        id: down4
        active: root.ready
        inputTexture: down3
        level: 4
        textureSize: root.levelSize(level)
        upsample: false
        onShaderFailed: (stage, detail) => root.shaderFailed(stage, detail)
    }
    KawasePass {
        id: up3
        active: root.ready
        inputTexture: down4
        level: 3
        textureSize: root.levelSize(level)
        upsample: true
        onShaderFailed: (stage, detail) => root.shaderFailed(stage, detail)
    }
    KawasePass {
        id: up2
        active: root.ready
        inputTexture: up3
        level: 2
        textureSize: root.levelSize(level)
        upsample: true
        onShaderFailed: (stage, detail) => root.shaderFailed(stage, detail)
    }
    KawasePass {
        id: up1
        active: root.ready
        inputTexture: up2
        level: 1
        textureSize: root.levelSize(level)
        upsample: true
        onShaderFailed: (stage, detail) => root.shaderFailed(stage, detail)
    }
    ShaderEffect {
        id: finish

        property real ditherStrength: root.ditherStrength
        property var noiseSource: noiseTexture
        property var source: up1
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

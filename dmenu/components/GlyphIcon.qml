import QtQuick

Item {
    id: root
    property string text: ""
    property string referenceText: text
    property bool anchorToReferenceOrigin: false
    property real referenceOriginOffset: 0
    property bool verticalInkCentered: false
    property bool verticalReferenceBaseline: false
    property int renderType: Text.NativeRendering
    property color color: "#e0e0e0"
    property string fontFamily: "JetBrainsMono Nerd Font"
    property real fontSize: Math.min(width, height)
    property var fontAxes: ({})
    property int hintingPreference: fontFamily === "Material Symbols Rounded" ? Font.PreferNoHinting : Font.PreferFullHinting
    readonly property int renderedSize: Math.max(1, Math.round(fontSize))
    readonly property rect verticalInkRect: verticalReferenceBaseline ? referenceMetrics.tightBoundingRect : metrics.tightBoundingRect
    readonly property real paintedCenterX: glyph.x + metrics.tightBoundingRect.x + metrics.tightBoundingRect.width / 2
    readonly property real paintedLeft: glyph.x + metrics.tightBoundingRect.x
    readonly property real baselineY: glyph.y + glyph.baselineOffset
    readonly property string resolvedFontFamily: fontInfo.family
    implicitWidth: 16
    implicitHeight: 16
    Accessible.ignored: true

    FontInfo {
        id: fontInfo
        font: glyph.font
    }

    TextMetrics {
        id: metrics
        renderType: root.renderType
        font.family: root.fontFamily
        font.pixelSize: root.renderedSize
        font.hintingPreference: root.hintingPreference
        font.variableAxes: root.fontAxes
        text: root.text
    }

    TextMetrics {
        id: referenceMetrics
        renderType: root.renderType
        font.family: root.fontFamily
        font.pixelSize: root.renderedSize
        font.hintingPreference: root.hintingPreference
        font.variableAxes: root.fontAxes
        text: root.referenceText
    }

    Text {
        id: glyph
        objectName: "glyphText"
        anchors.centerIn: parent
        anchors.alignWhenCentered: !root.anchorToReferenceOrigin
        // Center the reference ink, anchoring this glyph's painted left edge
        // to it. A fixed reference prevents volume waves from moving the body.
        // Artwork with known body bearings can instead offset a fixed origin.
        // Opt in for bar artwork; menu glyphs retain their shared line-box baseline.
        anchors.horizontalCenterOffset: implicitWidth / 2 - ((root.anchorToReferenceOrigin ? referenceMetrics.tightBoundingRect.x : metrics.tightBoundingRect.x) + referenceMetrics.tightBoundingRect.width / 2) + root.referenceOriginOffset
        // Whole-pixel translation preserves the approved raster silhouette.
        anchors.verticalCenterOffset: root.verticalInkCentered ? Math.round(implicitHeight / 2 - baselineOffset - (root.verticalInkRect.y + root.verticalInkRect.height / 2)) : 0
        text: root.text
        textFormat: Text.PlainText
        visible: root.fontFamily.length > 0
        color: root.color
        font.family: root.fontFamily
        font.pixelSize: root.renderedSize
        font.hintingPreference: root.hintingPreference
        font.variableAxes: root.fontAxes
        renderType: root.renderType
    }
}

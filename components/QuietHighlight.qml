pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import "PanelStyle.js" as Style

// Paint only: the owning control retains its content, geometry and input target.
Rectangle {
    id: root
    property bool quietFeedback: false
    property real blurClearance: 0
    property bool blurEnabled: Style.popupQuietBlurEnabled
    property real blurStrength: Style.popupQuietBlurStrength
    property int blurMaximum: Style.popupQuietBlurMax
    // Automatic padding must fit the existing inset, including compact rows.
    readonly property int effectiveBlurMax: Math.max(0, Math.min(blurMaximum, Math.floor(blurClearance)))
    // Transparent quiet states allocate no offscreen texture.
    layer.enabled: quietFeedback && blurEnabled && blurStrength > 0 && effectiveBlurMax > 0 && color.a > 0
    layer.effect: MultiEffect {
        blurEnabled: true
        blur: Math.max(0, Math.min(1, root.blurStrength))
        blurMax: root.effectiveBlurMax
        autoPaddingEnabled: true
    }
}

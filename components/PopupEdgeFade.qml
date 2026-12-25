pragma ComponentBehavior: Bound
import QtQuick
import "PanelStyle.js" as Style

// Keep this nonvisual: Flickable would reparent an Item into its content.
QtObject {
    id: root
    required property Flickable view
    // A padded ancestor can own the texture without changing scroll geometry.
    property Item effectTarget: view
    property real fadeSize: Style.scrollEdgeFadeSize
    property bool enabled: true
    property bool topEnabled: true
    // Curve-rendered glyphs can escape a software scissor. A bounded layer
    // clips their paint without running the fade shader on that backend.
    property bool boundSoftwareLayer: false
    readonly property real start: view.originY - view.topMargin
    readonly property real end: Math.max(start, view.originY + view.contentHeight - view.height + view.bottomMargin)
    readonly property bool overflowing: view.height > 0 && end - start > 0.5
    readonly property bool fadeTop: topEnabled && overflowing && view.contentY > start + 0.5
    readonly property bool fadeBottom: overflowing && view.contentY < end - 0.5
    readonly property bool active: enabled && overflowing && view.GraphicsInfo.api !== GraphicsInfo.Software
    readonly property bool softwareLayer: boundSoftwareLayer && enabled && overflowing && view.GraphicsInfo.api === GraphicsInfo.Software
    readonly property real revealInset: active ? fadeSize : 0
    property Binding layerEnabled: Binding {
        target: root.effectTarget.layer
        property: "enabled"
        value: root.active || root.softwareLayer
        // Overflow can change while an ancestor notifies geometry listeners.
        // Deleting its layer there leaves Qt iterating a stale texture listener.
        delayed: true
    }
    property Binding layerEffect: Binding {
        target: root.effectTarget.layer
        property: "effect"
        value: root.softwareLayer ? null : root.fadeEffect
    }
    property Component fadeEffect: Component {
        ListEdgeFade {
            objectName: "popupEdgeFadeEffect"
            fadeSize: root.fadeSize
            fadeTop: root.fadeTop
            fadeBottom: root.fadeBottom
        }
    }
}

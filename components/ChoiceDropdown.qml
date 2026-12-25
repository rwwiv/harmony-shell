import QtQuick
import "PanelStyle.js" as Style

// Presentation only. The caller supplies a PopupChoiceList and owns activation.
FloatingDropdown {
    id: root
    entranceFadeEnabled: false
    property real cornerScale: PopupStyle.cornerScale
    property Item list
    readonly property real reveal: animationsEnabled ? revealAmount : 1
    property real revealAmount: 1
    inputSurface: interactionRegion
    horizontalPadding: adwaita ? 6 : 0
    verticalPadding: Style.compactSpacing
    // A press on the selector belongs to its toggle, not outside dismissal.
    Item {
        id: interactionRegion
        parent: root.host
        readonly property real listLeft: root.triggerPosition.x + root.requestedX
        readonly property real listTop: root.triggerPosition.y + root.requestedY + (root.flipped ? root.height * (1 - root.reveal) : 0)
        x: Math.min(root.triggerPosition.x, listLeft)
        y: Math.min(root.triggerPosition.y, listTop)
        width: Math.max(root.triggerPosition.x + root.trigger.width, listLeft + root.width) - x
        height: Math.max(root.triggerPosition.y + root.trigger.height, listTop + root.height * root.reveal) - y
    }
    onAboutToShow: {
        expansion.stop();
        revealAmount = animationsEnabled ? 0 : 1;
        if (animationsEnabled)
            expansion.start();
    }
    onAboutToHide: {
        expansion.stop();
        revealAmount = 1;
    }
    onAnimationsEnabledChanged: if (!animationsEnabled)
        expansion.complete()
    NumberAnimation {
        id: expansion
        target: root
        property: "revealAmount"
        to: 1
        duration: Style.popupMotionDuration
        easing.type: Easing.OutCubic
    }
    background: Item {
        PopupSurface {
            id: frame
            adwaita: root.adwaita
            nestedMenu: true
            width: parent.width
            height: parent.height * root.reveal
            y: root.flipped ? parent.height - height : 0
            radius: adwaita?.frameRadius ?? (Style.popupOuterRadius * root.cornerScale)
        }
    }
    contentItem: Item {
        id: content
        implicitHeight: root.list ? root.list.implicitHeight : 0
        Item {
            id: viewport
            width: parent.width
            height: Math.min(parent.height, Math.max(0, root.height * root.reveal - root.topPadding - root.bottomPadding))
            y: root.flipped ? parent.height - height : 0
            clip: true
        }
    }
    Binding {
        target: root.list
        property: "parent"
        value: viewport
    }
    Binding {
        target: root.list
        property: "width"
        value: content.width
    }
    Binding {
        target: root.list
        property: "height"
        value: content.height
    }
    Binding {
        target: root.list
        property: "y"
        value: root.flipped ? viewport.height - content.height : 0
    }
}

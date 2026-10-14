import QtQuick
import "components" as Shared
import "components/ColorMix.js" as Colors
import "components/PanelStyle.js" as Style

Rectangle {
    id: root
    property Component contentComponent
    property Component menuComponent
    property string hint: ""
    // Set this for the shared name/action contract. Legacy wrappers that replace
    // Accessible.name directly, or expose a checkable action, retain their own
    // Accessible.onPressAction.
    property string accessibleName: hint
    property string errorText: ""
    property string iconProfile: "ripple"
    property bool anyPopupOpen: false
    property bool popupActive: false
    property bool pressedWhileOpen: false
    property bool closeRequested: false
    property bool inverted: false
    property bool shadowEnabled: true
    property real centerPitch: 0
    // Paint placement and pointer ownership do not resize the layout envelope.
    property rect contentRect: Qt.rect(0, 0, width, height)
    property real pointerRightInset: 0
    property bool animationsEnabled: true
    property bool motionReady: false
    Component.onCompleted: motionReady = true
    property real stateAmount: inverted ? 1 : 0
    Behavior on stateAmount {
        enabled: root.motionReady && root.animationsEnabled && root.enabled && !root.errorText
        onEnabledChanged: if (!enabled) {
            stateFade.complete();
            root.stateAmount = Qt.binding(() => root.inverted ? 1 : 0);
        }
        NumberAnimation {
            id: stateFade
            duration: Style.stateMotionDuration
            easing.type: Easing.OutCubic
        }
    }
    readonly property color inactiveForeground: modulePointerMotion.mix("#e0e0e0", "#ffffff", "#ffffff")
    readonly property alias pointerMotion: modulePointerMotion
    Shared.PointerMotion {
        id: modulePointerMotion
        animationsEnabled: root.animationsEnabled
        interactive: root.enabled && !root.errorText
        hovered: root.hovered
    }
    readonly property color activeForeground: "#4a4a4a"
    readonly property color foregroundColor: Colors.mix(inactiveForeground, activeForeground, stateAmount)
    readonly property bool hovered: mouse.containsMouse
    readonly property Item loadedContent: content.loadedContent as Item
    readonly property rect layoutBounds: content.layoutBounds
    readonly property rect opticalBounds: content.opticalBounds
    readonly property real iconCenterX: content.iconCenterX
    readonly property real errorContentRight: errorIndicator.x + errorInk.tightBoundingRect.x + errorInk.tightBoundingRect.width
    signal popupRequested
    signal secondaryRequested
    signal actionRequested(var command)

    implicitWidth: content.implicitWidth
    implicitHeight: 28
    color: "transparent"
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: accessibleName
    Accessible.description: errorText || hint
    Accessible.onPressAction: if (!Accessible.checkable && Accessible.name === accessibleName)
        activate()
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space)
            activateKey(event);
        else
            event.accepted = false;
    }
    border.width: activeFocus ? 1 : 0
    border.color: foregroundColor

    function activate() {
        if (!enabled || !visible)
            return;
        closeRequested = popupActive;
        popupRequested();
        closeRequested = false;
    }
    function activateKey(event) {
        event.accepted = true;
        if (!event.isAutoRepeat)
            activate();
    }

    Rectangle {
        id: inverseBackground
        objectName: "inverseBackground"
        anchors.centerIn: parent
        width: Math.min(root.width, root.height)
        height: width
        color: modulePointerMotion.mix("#e0e0e0", "#f2f2f2", "#f2f2f2")
        opacity: root.stateAmount
    }

    Shared.BarIconSlot {
        id: content
        x: root.contentRect.x
        y: root.contentRect.y
        width: root.contentRect.width
        height: root.contentRect.height
        contentComponent: root.contentComponent
        centerPitch: root.centerPitch
        shadowEnabled: root.shadowEnabled && !root.inverted
        visible: !root.errorText
    }
    Shared.BarForegroundShadow {
        source: errorIndicator
        visible: root.shadowEnabled && !root.inverted && errorIndicator.visible
    }
    Text {
        id: errorIndicator
        anchors.centerIn: content
        visible: !!root.errorText
        text: "!"
        font.family: "Dank Mono"
        font.pixelSize: 16
        color: root.foregroundColor
    }
    TextMetrics {
        id: errorInk
        font: errorIndicator.font
        text: errorIndicator.text
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        anchors.rightMargin: Math.max(0, Math.min(root.width, root.pointerRightInset))
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: event => {
            root.pressedWhileOpen = event.button === Qt.LeftButton && root.popupActive;
        }
        onCanceled: {
            root.pressedWhileOpen = false;
        }
        onClicked: event => {
            root.closeRequested = event.button === Qt.LeftButton && root.pressedWhileOpen;
            root.pressedWhileOpen = false;
            if (event.button === Qt.RightButton)
                root.secondaryRequested();
            else
                root.popupRequested();
            root.closeRequested = false;
        }
    }
}

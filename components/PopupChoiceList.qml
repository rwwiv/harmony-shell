import QtQuick
import QtQuick.Controls.Basic as Controls
import "PanelStyle.js" as Style

// Models and keyboard handling belong to the consumer (including native ComboBox).
ListView {
    id: root
    property bool keyboardMode: false
    // A delegateModel may be detached while closed; retain its owner's count.
    property int choiceCount: count
    implicitHeight: Math.min(choiceCount, Style.popupChoiceVisibleRows) * Style.popupChoiceRowHeight
    clip: true
    PopupEdgeFade {
        view: root
    }
    boundsBehavior: Flickable.StopAtBounds
    highlightMoveDuration: 0
    HoverHandler {
        property point lastPosition: Qt.point(-1, -1)
        onPointChanged: {
            // Layout hit-testing is not pointer movement after a keyboard event.
            if (point.scenePosition.x !== lastPosition.x || point.scenePosition.y !== lastPosition.y)
                root.keyboardMode = false;
            lastPosition = point.scenePosition;
        }
    }
    Controls.ScrollBar.vertical: PopupScrollIndicator {
        view: root
    }
}

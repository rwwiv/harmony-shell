import QtQuick
import QtQuick.Controls.Basic as Controls
import "PanelStyle.js" as Style

// Models and keyboard handling belong to the consumer (including native ComboBox).
// A select draws no edge ramp (rule 16): past three rows the viewport is three and a
// half, so half of the next row peeks; otherwise it is exactly its rows.
ListView {
    id: root
    property bool keyboardMode: false
    // A delegateModel may be detached while closed; retain its owner's count.
    property int choiceCount: count
    implicitHeight: Math.min(choiceCount, Style.popupChoiceVisibleRows) * Style.popupChoiceRowHeight
    clip: true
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

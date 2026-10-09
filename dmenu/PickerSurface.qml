import QtQuick
import QtQuick.Effects

Item {
    id: root
    required property var request
    property var applications: []
    property var fileResults: []
    property string fileResultQuery: ""
    property string fileSearchStatus: "idle"
    property string selectedMode: "auto"
    property bool searchFirst: false
    property var calculationResults: []
    property string calculationQuery: ""
    property string calculationStatus: "idle"
    required property real availableWidth
    required property real availableHeight
    property bool shadowEnabled: true
    property bool animationsEnabled: true
    property bool scrollTrace: false
    readonly property int shadowPadding: shadowEnabled ? 24 : 0
    readonly property alias card: picker
    signal chosen(string text)
    signal appChosen(string desktopId)
    signal fileChosen(string path)
    signal calculationChosen(string value)
    signal cancelled

    implicitWidth: Math.min(request.width + shadowPadding * 2, availableWidth - 32)
    implicitHeight: picker.implicitHeight + shadowPadding * 2

    // Keep opacity below qs-dmenu's Hyprland ignore_alpha=0.5 threshold:
    // the shadow darkens the backdrop but must not blur it into a halo.
    RectangularShadow {
        objectName: "panelShadow"
        anchors.fill: picker
        visible: root.shadowEnabled
        radius: picker.radius
        blur: 24
        spread: 0
        offset.x: 0
        offset.y: 0
        color: Qt.rgba(0, 0, 0, 0.10)
    }

    Picker {
        id: picker
        x: root.shadowPadding
        y: root.shadowPadding
        width: root.width - root.shadowPadding * 2
        height: root.height - root.shadowPadding * 2
        request: root.request
        animationsEnabled: root.animationsEnabled
        scrollTrace: root.scrollTrace
        applications: root.applications
        fileResults: root.fileResults
        fileResultQuery: root.fileResultQuery
        fileSearchStatus: root.fileSearchStatus
        selectedMode: root.selectedMode
        searchFirst: root.searchFirst
        calculationResults: root.calculationResults
        calculationQuery: root.calculationQuery
        calculationStatus: root.calculationStatus
        listHeightLimit: Math.max(0, Math.min(request.maxHeight, root.availableHeight - 32 - root.shadowPadding * 2 - fixedHeight))
        onChosen: text => root.chosen(text)
        onAppChosen: desktopId => root.appChosen(desktopId)
        onFileChosen: path => root.fileChosen(path)
        onCalculationChosen: value => root.calculationChosen(value)
        onCancelled: root.cancelled()
    }
}

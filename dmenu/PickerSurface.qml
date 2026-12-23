pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import "components" as Shared

Item {
    id: root
    required property var request
    property bool joined: false
    property bool boldQuery: true
    property var applications: []
    property alias applicationsObserved: picker.applicationsObserved
    property var fileResults: []
    property string fileResultQuery: ""
    property string fileSearchStatus: "idle"
    property alias fileSearchPending: picker.fileSearchPending
    property string selectedMode: "auto"
    property bool searchFirst: false
    property var calculationResults: []
    property string calculationQuery: ""
    property string calculationStatus: "idle"
    property var clipboardResults: []
    property var clipboardPreviews: ({})
    property string clipboardQuery: ""
    property string clipboardStatus: "idle"
    property var emojiRows: []
    property string emojiStatus: "idle"
    property var emojiChoices: ({})
    property string emojiPreferenceError: ""
    required property real availableWidth
    required property real availableHeight
    property bool shadowEnabled: true
    // Desktop light preference, from the runtime root.
    property bool lightScheme: false
    property bool animationsEnabled: true
    property bool slideSelection: false
    property bool scrollTrace: false
    readonly property int shadowPadding: shadowEnabled ? 24 : 0
    readonly property alias card: picker
    signal chosen(string text)
    signal appChosen(string desktopId)
    signal fileChosen(string path)
    signal calculationChosen(string value)
    signal clipboardChosen(string entryId)
    signal emojiChosen(string value)
    signal emojiVariantChosen(string base, string value)
    signal globalModeRequested
    signal cancelled

    // Joined is narrower without changing what --width means for other pickers.
    implicitWidth: Math.min((picker.joined ? Math.round(request.width * 480 / 528) : request.width) + shadowPadding * 2,
                            availableWidth - 32)
    implicitHeight: picker.implicitHeight + shadowPadding * 2

    Item {
        anchors.fill: picker
        visible: root.shadowEnabled
        // Stay below Hyprland's blur-alpha cutoff.
        RectangularShadow {
            anchors.fill: parent
            visible: !root.lightScheme
            radius: picker.radius
            blur: 24
            color: Qt.rgba(0, 0, 0, 0.10)
        }
        Shared.FloatShadow {
            anchors.fill: parent
            visible: root.lightScheme
            radius: picker.radius
        }
    }

    Picker {
        id: picker
        x: root.shadowPadding
        y: root.shadowPadding
        width: root.width - root.shadowPadding * 2
        height: root.height - root.shadowPadding * 2
        request: root.request
        joined: root.joined && appsMode
        boldQuery: root.boldQuery
        lightScheme: root.lightScheme
        animationsEnabled: root.animationsEnabled
        slideSelection: root.slideSelection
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
        clipboardResults: root.clipboardResults
        clipboardPreviews: root.clipboardPreviews
        clipboardQuery: root.clipboardQuery
        clipboardStatus: root.clipboardStatus
        emojiRows: root.emojiRows
        emojiStatus: root.emojiStatus
        emojiChoices: root.emojiChoices
        emojiPreferenceError: root.emojiPreferenceError
        listHeightLimit: Math.max(0, Math.min(request.maxHeight, root.availableHeight - 32 - root.shadowPadding * 2 - fixedHeight))
        onChosen: text => root.chosen(text)
        onAppChosen: desktopId => root.appChosen(desktopId)
        onFileChosen: path => root.fileChosen(path)
        onCalculationChosen: value => root.calculationChosen(value)
        onClipboardChosen: entryId => root.clipboardChosen(entryId)
        onEmojiChosen: value => root.emojiChosen(value)
        onEmojiVariantChosen: (base, value) => root.emojiVariantChosen(base, value)
        onGlobalModeRequested: root.globalModeRequested()
        onCancelled: root.cancelled()
    }
}

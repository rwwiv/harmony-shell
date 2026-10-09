pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "components"
import "components/PanelStyle.js" as Style
import "Dictation.js" as Dictation
import "AudioIcons.js" as AudioIcons

Column {
    id: root
    property var controller: null
    property bool expanded: false
    property bool animationsEnabled: true
    property string iconProfile: "ripple"
    property string iconFontFamily: AudioIcons.fontFamily(iconProfile)
    property real cornerScale: PopupStyle.cornerScale
    property Item popupHost: Controls.Overlay.overlay
    readonly property var snapshot: controller ? controller.snapshot : Dictation.empty()
    readonly property bool available: controller && controller.settingsAvailable
    readonly property Item dropdownSurface: {
        for (let i = 0; i < fields.count; ++i) {
            const row = root.fieldAt(i);
            if (row && row.selector.dropdownSurface)
                return row.selector.dropdownSurface;
        }
        return null;
    }
    visible: available
    spacing: Style.smallSpacing
    function fieldAt(index): var {
        return fields.itemAt(index);
    }
    function closeDropdown(except) {
        for (let i = 0; i < fields.count; ++i) {
            const row = root.fieldAt(i);
            if (row && row.selector !== except)
                row.selector.popup.close();
        }
    }
    function reset() {
        closeDropdown();
        expanded = false;
    }
    onAvailableChanged: if (!available)
        reset()
    onExpandedChanged: if (!expanded)
        closeDropdown()
    property string observedEngine: snapshot.engine
    onObservedEngineChanged: closeDropdown()
    PopupActionRow {
        id: disclosure
        objectName: "dictationDisclosure"
        text: "Dictation"
        compact: true
        disclosure: true
        expanded: root.expanded
        animationsEnabled: root.animationsEnabled
        cornerRadius: Style.popupInnerRadius * root.cornerScale
        onClicked: root.expanded = !root.expanded
        trailingComponent: UtilityIcon {
            objectName: "dictationChevron"
            profile: root.iconProfile
            fontFamily: root.iconFontFamily
            kind: root.expanded ? "up" : "down"
            color: disclosure.textColor
        }
    }
    ExpandingSection {
        width: parent.width
        expanded: root.expanded
        animationsEnabled: root.animationsEnabled
        focusTarget: disclosure
        spacing: 0
        Repeater {
            id: fields
            model: ["Model", "Language", "Input", "Output"]
            delegate: Item {
                id: field
                required property int index
                required property string modelData
                readonly property string key: Dictation.fields(root.snapshot.engine)[index]
                readonly property string configured: root.snapshot.configured[key] || ""
                readonly property string pending: root.snapshot.pending[key] || ""
                readonly property string selected: pending || configured
                readonly property real groupInset: index === 2 ? Style.spacing : 0
                property alias selector: choice
                width: root.width
                height: choice.implicitHeight + groupInset
                Controls.Label {
                    objectName: "dictationLabel" + field.index
                    x: Style.innerInset
                    y: field.groupInset + (choice.height - height) / 2
                    width: Math.min(92, (field.width - 2 * Style.innerInset) * 0.35)
                    text: field.modelData
                    font.pixelSize: Style.secondarySize
                    color: Style.secondary
                }
                PopupChoice {
                    id: choice
                    objectName: "dictationChoice" + field.index
                    x: Style.innerInset + Math.min(92, (field.width - 2 * Style.innerInset) * 0.35) + Style.compactSpacing
                    y: field.groupInset
                    width: parent.width - x
                    flat: true
                    horizontalAlignment: Text.AlignRight
                    model: root.snapshot.choices[field.key] || []
                    currentIndex: model.indexOf(field.selected)
                    visible: field.key.length > 0
                    displayText: (field.selected || "Unknown") + (field.pending ? " · Pending" : "")
                    popupHost: root.popupHost
                    cornerScale: root.cornerScale
                    animationsEnabled: root.animationsEnabled
                    enabled: root.available && model.length > 0
                    Accessible.name: "Dictation " + field.modelData
                    Accessible.description: (field.pending ? "Pending: " + field.pending + ". " : "") + "Configured: " + (field.configured || "Unknown") + ". " + (root.snapshot.applied[field.key] === field.configured ? "Running value confirmed." : "Running value unverified.")
                    onActivated: index => root.controller.select(field.key, model[index])
                    indicator: UtilityIcon {
                        x: choice.width - width - Style.innerInset
                        anchors.verticalCenter: parent.verticalCenter
                        profile: root.iconProfile
                        fontFamily: root.iconFontFamily
                        kind: choice.popup.visible ? "up" : "down"
                        color: choice.textColor
                    }
                }
                Controls.Label {
                    objectName: "dictationFixedLanguage" + field.index
                    x: choice.x
                    y: field.groupInset
                    width: choice.width - Style.innerInset
                    height: choice.height
                    visible: field.key.length === 0
                    text: Dictation.languageLabel(root.snapshot)
                    font.pixelSize: Style.secondarySize
                    color: Style.foreground
                    horizontalAlignment: Text.AlignRight
                    verticalAlignment: Text.AlignVCenter
                    Accessible.name: "Dictation language: " + text
                }
                Connections {
                    target: choice.popup
                    function onOpened() {
                        root.closeDropdown(choice);
                    }
                }
            }
        }
        SelectableLabel {
            objectName: "dictationFeedback"
            x: Style.innerInset
            width: root.width - 2 * Style.innerInset
            visible: text.length > 0
            text: root.snapshot.error ? Dictation.errorLabel(root.snapshot.error) : root.snapshot.phase === "queued" ? "Waiting for dictation and meeting to be idle." : root.snapshot.phase === "applying" || root.snapshot.phase === "confirming" ? "Applying settings" : ""
            font.pixelSize: Style.secondarySize
            color: Style.foreground
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
        }
    }
}

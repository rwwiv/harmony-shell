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
    readonly property bool workerAvailable: controller && controller.available
    property bool present: false
    property string fieldEngine: ""
    readonly property string observedEngine: snapshot.engine
    readonly property string failure: controller ? controller.settingsFeedback : ""
    readonly property string waitLine: snapshot.waitingFor === "dictation" ? "Waiting for dictation to finish." : snapshot.waitingFor === "meeting" ? "Waiting for the meeting to end." : snapshot.waitingFor === "service" ? "Waiting for the dictation service." : ""
    readonly property bool peersBlocked: workerAvailable && Dictation.fields(fieldEngine).some(key => controller.blockedReason(key).length > 0)
    readonly property Item dropdownSurface: {
        for (let i = 0; i < fields.count; ++i) {
            const row = root.fieldAt(i);
            if (row && row.selector.dropdownSurface)
                return row.selector.dropdownSurface;
        }
        return null;
    }
    visible: present
    spacing: 0
    function fieldAt(index): var {
        return fields.itemAt(index);
    }
    function closeDropdown(except) {
        for (let i = 0; i < fields.count; ++i) {
            const row = root.fieldAt(i);
            if (row && row.selector !== except)
                row.selector.dropdown.close();
        }
    }
    function reset() {
        closeDropdown();
        expanded = false;
        present = available;
        if (available)
            fieldEngine = snapshot.engine;
    }
    function handleEscape() {
        if (!expanded || !body.activeFocus || dropdownSurface)
            return false;
        expanded = false;
        disclosure.forceActiveFocus(Qt.TabFocusReason);
        return true;
    }
    onWorkerAvailableChanged: {
        if (!workerAvailable) {
            const hadFocus = body.activeFocus;
            closeDropdown();
            if (hadFocus)
                disclosure.forceActiveFocus(Qt.TabFocusReason);
        }
    }
    onAvailableChanged: if (available)
        fieldEngine = snapshot.engine
    onObservedEngineChanged: if (available)
        fieldEngine = snapshot.engine
    onExpandedChanged: if (!expanded)
        closeDropdown()
    onFieldEngineChanged: closeDropdown()
    Component.onCompleted: reset()
    PopupPending {
        id: blockedDelay
        pending: root.peersBlocked
        animationsEnabled: root.animationsEnabled
    }
    PopupDisclosure {
        id: disclosure
        objectName: "dictationDisclosure"
        width: parent.width
        text: "Dictation"
        iconProfile: root.iconProfile
        iconFontFamily: root.iconFontFamily
        expanded: root.expanded
        animationsEnabled: root.animationsEnabled
        cornerScale: root.cornerScale
        onClicked: root.expanded = !root.expanded
    }
    ExpandingSection {
        id: body
        objectName: "dictationBody"
        width: parent.width
        expanded: root.expanded
        animationsEnabled: root.animationsEnabled
        focusTarget: disclosure
        spacing: 0
        Keys.onEscapePressed: event => event.accepted = root.handleEscape()
        Repeater {
            id: fields
            model: ["Model", "Language", "Input", "Output"]
            delegate: Item {
                id: field
                required property int index
                required property string modelData
                readonly property string key: Dictation.fields(root.fieldEngine)[index]
                readonly property string selected: root.available && key ? root.controller.shownValue(key) : ""
                readonly property var values: root.snapshot.choices[key] || []
                readonly property real groupInset: index === 0 ? Style.popupDisclosureSpacing : index === 2 ? Style.popupGroupSpacing : Style.spaceRelated
                property alias selector: choice
                width: root.width
                visible: root.workerAvailable
                height: choice.implicitHeight + groupInset
                PopupSelector {
                    id: choice
                    objectName: "dictationChoice" + field.index
                    y: field.groupInset
                    width: parent.width
                    label: field.modelData
                    labelItem.objectName: "dictationLabel" + field.index
                    model: field.values.map(value => ({
                                label: Dictation.valueLabel(field.key, value)
                            }))
                    currentIndex: field.values.indexOf(field.selected)
                    displayText: !root.available ? "Unknown" : field.key ? Dictation.valueLabel(field.key, field.selected) : Dictation.languageLabel(root.snapshot, root.controller.held)
                    commit: "request"
                    ready: root.available
                    reading: !field.key || (root.available && field.values.every(value => value === root.snapshot.configured[field.key]))
                    pending: root.available && !!field.key && root.controller.pendingFor(field.key)
                    inFlight: pending && (!(root.snapshot.inFlight || []).length || root.snapshot.inFlight.includes(field.key))
                    blocked: root.workerAvailable && root.controller.blockedReason(field.key).length > 0
                    blockedReason: blocked ? root.controller.blockedReason(field.key) : ""
                    pendingDescription: pending ? "Pending: " + Dictation.valueLabel(field.key, root.snapshot.pending[field.key]) : ""
                    accessibleName: "Dictation " + field.modelData + ": " + displayText
                    popupHost: root.popupHost
                    iconProfile: root.iconProfile
                    iconFontFamily: root.iconFontFamily
                    cornerScale: root.cornerScale
                    animationsEnabled: root.animationsEnabled
                    onChosen: index => root.controller.select(field.key, field.values[index])
                }
                Connections {
                    target: choice.dropdown
                    function onOpened() {
                        root.closeDropdown(choice);
                    }
                    function onClosed() {
                        if (!root.workerAvailable)
                            Qt.callLater(() => disclosure.forceActiveFocus(Qt.TabFocusReason));
                    }
                }
            }
        }
    }
    SelectableLabel {
        objectName: "dictationFeedback"
        width: root.width
        topPadding: Style.spaceAttached
        visible: text.length > 0
        text: !root.workerAvailable ? "Dictation unavailable." : root.failure ? (root.available ? root.failure : root.failure.split(" Choose again")[0]) : root.waitLine || (blockedDelay.marked ? "Restarting dictation…" : "")
        font.pixelSize: Style.quietSize
        color: root.workerAvailable && root.failure ? PopupStyle.error : PopupStyle.secondary
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
    }
}

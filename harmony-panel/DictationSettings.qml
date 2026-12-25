pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "components"
import "components/PanelStyle.js" as Style
import "Dictation.js" as Dictation

Column {
    id: root
    property var adwaita: null
    property var controller: null
    property bool expanded: false
    property bool animationsEnabled: true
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
        // Optional discovery must not insert a new target into an open menu.
        present = available;
        fieldEngine = available ? snapshot.engine : "";
    }
    function handleEscape() {
        if (!expanded || !body.activeFocus || dropdownSurface)
            return false;
        expanded = false;
        disclosure.focusControl.forceActiveFocus(Qt.TabFocusReason);
        return true;
    }
    onWorkerAvailableChanged: {
        if (!workerAvailable) {
            const hadFocus = body.activeFocus;
            closeDropdown();
            if (hadFocus)
                disclosure.focusControl.forceActiveFocus(Qt.TabFocusReason);
        }
    }
    onAvailableChanged: {
        if (available)
            fieldEngine = snapshot.engine;
        else
            closeDropdown();
    }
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
    PopupDisclosureRow {
        adwaita: root.adwaita
        id: disclosure
        objectName: "dictationDisclosure"
        width: parent.width
        text: "Dictation"
        expanded: root.expanded
        animationsEnabled: root.animationsEnabled
        onClicked: root.expanded = !root.expanded
    }
    ExpandingSection {
        id: body
        objectName: "dictationBody"
        x: Style.spaceAttached
        width: parent.width - x - Style.popupTrailingActionWidth / 2
        expanded: root.expanded
        animationsEnabled: root.animationsEnabled
        focusTarget: disclosure.focusControl
        spacing: 0
        Keys.onEscapePressed: event => event.accepted = root.handleEscape()
        Repeater {
            id: fields
            model: ["Model", "Language", "Input", "Output"]
            delegate: Item {
                id: settingsField
                required property int index
                required property string modelData
                readonly property string key: Dictation.fields(root.fieldEngine)[index]
                readonly property string selected: root.available && key ? root.controller.shownValue(key) : ""
                readonly property var values: root.available ? Dictation.selectorValues(root.snapshot, key) : []
                readonly property real groupInset: index === 2 ? Style.popupGroupSpacing : Style.spaceRelated
                property alias selector: choice
                width: body.width
                visible: root.workerAvailable
                height: choice.implicitHeight + groupInset
                PopupSelector {
                    adwaita: root.adwaita
                    id: choice
                    objectName: "dictationChoice" + settingsField.index
                    y: settingsField.groupInset
                    width: parent.width
                    label: settingsField.modelData
                    labelItem.objectName: "dictationLabel" + settingsField.index
                    model: settingsField.values.map(value => ({
                                value: value,
                                label: Dictation.valueLabel(settingsField.key, value)
                            }))
                    identityRole: "value"
                    currentIndex: settingsField.values.indexOf(settingsField.selected)
                    displayText: !root.available ? "Unknown" : settingsField.key ? Dictation.valueLabel(settingsField.key, settingsField.selected) : Dictation.languageLabel(root.snapshot, root.controller.held)
                    commit: "request"
                    ready: root.available
                    reading: !settingsField.key || (!pending && root.available && settingsField.values.every(value => value === root.snapshot.configured[settingsField.key]))
                    pending: root.available && !!settingsField.key && root.controller.pendingFor(settingsField.key)
                    refusesWhilePending: (root.snapshot.inFlight || []).includes(settingsField.key)
                    inFlight: pending && (!(root.snapshot.inFlight || []).length || root.snapshot.inFlight.includes(settingsField.key))
                    blocked: root.workerAvailable && root.controller.blockedReason(settingsField.key).length > 0
                    blockedReason: blocked ? root.controller.blockedReason(settingsField.key) : ""
                    pendingDescription: pending ? "Pending: " + Dictation.valueLabel(settingsField.key, root.snapshot.pending[settingsField.key]) : ""
                    accessibleName: "Dictation " + settingsField.modelData + ": " + displayText
                    popupHost: root.popupHost
                    cornerScale: root.cornerScale
                    animationsEnabled: root.animationsEnabled
                    onChosen: index => root.controller.select(settingsField.key, settingsField.values[index])
                }
                Connections {
                    target: choice.dropdown
                    function onOpened() {
                        root.closeDropdown(choice);
                    }
                    function onClosed() {
                        if (!root.workerAvailable)
                            Qt.callLater(() => disclosure.focusControl.forceActiveFocus(Qt.TabFocusReason));
                    }
                }
            }
        }
        Item {
            width: parent.width
            height: Style.spaceRelated
            visible: root.workerAvailable
        }
    }
    SelectableLabel {
        objectName: "dictationFeedback"
        width: root.width
        topPadding: Style.spaceAttached
        visible: text.length > 0
        text: !root.workerAvailable ? "Dictation unavailable." : root.failure ? (root.available ? root.failure : root.failure.split(" Choose again")[0]) : root.waitLine || (blockedDelay.marked ? "Restarting dictation…" : "")
        font.pixelSize: Style.quietSize
        color: root.workerAvailable && root.failure ? root.adwaita?.error ?? PopupStyle.error : root.adwaita?.secondary ?? PopupStyle.secondary
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
    }
}
